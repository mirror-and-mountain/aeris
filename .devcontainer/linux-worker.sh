#!/bin/sh
set -eu
umask 077

portal=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
profile="$portal/.devcontainer/linux-worker"
state="$portal/.devcontainer/local/linux-worker"
env_file="$portal/.devcontainer/.env"
test -f "$env_file" || { echo "Create $env_file from .env.example first." >&2; exit 1; }
file_worker=
while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in AERIS_WORKER_PATH=*) file_worker=${line#AERIS_WORKER_PATH=} ;; esac
done < "$env_file"
worker=${AERIS_WORKER_PATH:-$file_worker}
case "$worker" in
    /*) ;;
    *) echo "Set an absolute AERIS_WORKER_PATH in $env_file." >&2; exit 1 ;;
esac
case "$worker" in
    *'$'*|*'"'*|*"'"*|*'#'*) echo "AERIS_WORKER_PATH must be an unquoted literal path." >&2; exit 1 ;;
esac
worker=$(CDPATH= cd -- "$worker" && pwd -P)
test -f "$worker/go.mod" || { echo "Worker checkout not found: $worker" >&2; exit 1; }
command -v docker >/dev/null
command -v shasum >/dev/null
hash=$(printf '%s' "$portal" | shasum -a 256 | cut -c 1-12)
project="aeris-linux-dev-$hash"
network="${project}_default"
export AERIS_WORKER_PATH="$worker" AERIS_LINUX_CREDENTIALS="$state/credentials/worker"
compose() { docker compose --project-name "$project" -f "$profile/compose.yaml" "$@"; }

. "$portal/.devcontainer/worker-profile.sh"

case "${1:-}" in
    forward)
        test "$#" -eq 2 || { echo "Usage: $0 forward SITE_PORT" >&2; exit 2; }
        forward_site linux-worker "$2"
        ;;
    up)
        test "$#" -eq 1 || exit 2
        id=$(find_portal)
        mkdir -p "$state"
        if [ ! -e "$state/credentials" ]; then
            sh "$worker/deploy/create-worker-credentials.sh" "$state/credentials" linux-worker
        fi
        for file in worker/worker.crt worker/worker.key worker/ca.crt worker/token portal/portal.crt portal/portal.key portal/ca.crt portal/token; do
            test -s "$state/credentials/$file" || { echo "Incomplete credentials: $file. Inspect $state/credentials." >&2; exit 1; }
        done
        cmp -s "$state/credentials/worker/token" "$state/credentials/portal/token" &&
        cmp -s "$state/credentials/worker/ca.crt" "$state/credentials/portal/ca.crt" || {
            echo "Worker and portal credentials do not match." >&2; exit 1;
        }
        compose up -d --build
        if ! docker network inspect -f '{{range $id, $container := .Containers}}{{println $id}}{{end}}' "$network" | grep -Fxq "$id"; then
            connect_portal "$id"
        fi
        attempt=0
        until docker exec "$id" php /workspaces/aeris/.devcontainer/linux-worker/check.php >/dev/null 2>&1; do
            if [ -z "$(compose ps -q --status running linux-worker)" ]; then
                echo "Linux worker stopped. Inspect docker logs for $project-linux-worker-1." >&2
                exit 1
            fi
            attempt=$((attempt + 1))
            if [ "$attempt" -ge 60 ]; then
                echo "Linux worker did not pass authenticated readiness. Inspect docker logs for $project-linux-worker-1." >&2
                exit 1
            fi
            sleep 1
        done
        echo "Linux worker passed authenticated readiness. Run '$0 register' to add its separate portal connection."
        ;;
    register)
        test "$#" -eq 1 || exit 2
        id=$(find_portal)
        docker exec "$id" php /workspaces/aeris/.devcontainer/linux-worker/register.php
        ;;
    identity)
        action=${2:-}
        case "$action" in
            renew)
                test "$#" -eq 4 || { echo "Usage: $0 identity renew ABSOLUTE_BUNDLE_PATH SHA256" >&2; exit 2; }
                bundle=$3
                digest=$4
                case "$bundle" in /*) ;; *) echo "Use an absolute bundle path." >&2; exit 2 ;; esac
                case "$bundle" in *,*) echo "Bundle paths containing commas are unsupported." >&2; exit 2 ;; esac
                test -f "$bundle" || { echo "Bundle does not exist." >&2; exit 1; }
                case "$digest" in *[!0-9a-fA-F]*|'') echo "Invalid SHA-256 digest." >&2; exit 2 ;; esac
                test "${#digest}" -eq 64 || { echo "Invalid SHA-256 digest." >&2; exit 2; }
                ;;
            rollback|finalize)
                test "$#" -eq 2 || exit 2
                ;;
            *) echo "Usage: $0 identity {renew ABSOLUTE_BUNDLE_PATH SHA256|rollback|finalize}" >&2; exit 2 ;;
        esac
        if [ -n "$(compose ps -q --status running linux-worker)" ]; then
            echo "Stop the profile with '$0 down' before changing worker identity." >&2
            exit 1
        fi
        docker volume inspect "${project}_worker-data" >/dev/null
        image="${project}-linux-worker"
        docker image inspect "$image" >/dev/null
        if [ "$action" = renew ]; then
            docker run --rm -i --network none --mount "type=volume,source=${project}_worker-data,target=/var/lib/aeris" \
                --mount "type=bind,source=$bundle,target=/run/identity-bundle.json,readonly" \
                --entrypoint aeris "$image" renew-identity --credentials-dir /var/lib/aeris/credentials \
                --data-dir /var/lib/aeris/worker --listen 0.0.0.0:8081 --bundle /run/identity-bundle.json --sha256 "$digest"
        else
            docker run --rm -i --network none --mount "type=volume,source=${project}_worker-data,target=/var/lib/aeris" \
                --entrypoint aeris "$image" renew-identity --credentials-dir /var/lib/aeris/credentials \
                --data-dir /var/lib/aeris/worker --listen 0.0.0.0:8081 "--$action"
        fi
        ;;
    down)
        test "$#" -eq 1 || exit 2
        disconnect_portal
        compose down
        ;;
    reset)
        if [ "$#" -ne 2 ] || [ "$2" != "--yes" ]; then
            echo "Reset destroys this profile's nested Docker and worker data. Use: $0 reset --yes" >&2
            exit 2
        fi
        disconnect_portal
        compose down --volumes
        echo "Profile data removed; credentials and portal connection retained."
        ;;
    *)
        echo "Usage: $0 {up|register|forward SITE_PORT|down|reset --yes|identity ...}" >&2
        exit 2
        ;;
esac
