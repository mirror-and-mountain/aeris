#!/bin/sh
set -eu
umask 077

portal=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
profile="$portal/.devcontainer/linux-install-worker"
state="$portal/.devcontainer/local/linux-install-worker"
command -v docker >/dev/null
command -v shasum >/dev/null
hash=$(printf '%s' "$portal" | shasum -a 256 | cut -c 1-12)
project="aeris-linux-install-$hash"
network="${project}_default"
compose() { docker compose --project-name "$project" -f "$profile/compose.yaml" "$@"; }
. "$portal/.devcontainer/worker-profile.sh"

case "${1:-}" in
    forward)
        test "$#" -eq 2 || { echo "Usage: $0 forward SITE_PORT" >&2; exit 2; }
        forward_site linux-install-worker "$2"
        ;;
    up)
        test "$#" -eq 1 || exit 2
        id=$(find_portal)
        mkdir -p "$state"
        if [ -n "$(compose ps -aq linux-install-worker)" ]; then
            compose start
        else
            compose up -d --build
        fi
        if ! docker network inspect -f '{{range $id, $container := .Containers}}{{println $id}}{{end}}' "$network" | grep -Fxq "$id"; then
            connect_portal "$id"
        fi
        attempt=0
        until compose exec -T linux-install-worker sh -c 'systemctl is-active --quiet docker && docker info >/dev/null && cloudflared --version >/dev/null && go version >/dev/null' >/dev/null 2>&1; do
            if [ -z "$(compose ps -q --status running linux-install-worker)" ]; then
                echo "Installation-test host stopped; inspect its Docker logs." >&2
                exit 1
            fi
            attempt=$((attempt + 1))
            if [ "$attempt" -ge 60 ]; then
                echo "systemd, Docker, cloudflared or Go did not become ready; inspect this profile's logs and journal." >&2
                exit 1
            fi
            sleep 1
        done
        echo "Installation-test host ready: https://linux-install-worker:8081 (portal network only)."
        compose exec -T linux-install-worker sh -c 'printf "Architecture: "; dpkg --print-architecture; cloudflared --version; go version; if command -v aeris >/dev/null; then echo "Aeris is already installed; existing host filesystem retained."; else echo "Aeris is NOT installed. Build and install a portal bundle to continue."; fi'
        ;;
    shell)
        test "$#" -eq 1 || exit 2
        compose exec --workdir /root linux-install-worker bash
        ;;
    copy)
        test "$#" -eq 2 || { echo "Usage: $0 copy ABSOLUTE_BUNDLE_PATH" >&2; exit 2; }
        case "$2" in /*) ;; *) echo "Use an absolute bundle archive path." >&2; exit 2 ;; esac
        test -f "$2" || { echo "Bundle archive does not exist: $2" >&2; exit 1; }
        if ! gzip -t "$2"; then
            echo "Bundle archive is incomplete or corrupt. Do not install it; remove the unused worker connection and build a replacement." >&2
            exit 1
        fi
        source_hash=$(shasum -a 256 < "$2" | cut -d ' ' -f 1)
        if ! compose exec -T linux-install-worker test ! -e /root/worker-bundle.tar.gz; then
            echo "Inspect and remove the previous /root/worker-bundle.tar.gz inside the host before copying another bundle." >&2
            exit 1
        fi
        container=$(compose ps -q --status running linux-install-worker)
        test -n "$container" || { echo "Start this installation-test host first." >&2; exit 1; }
        docker cp "$2" "$container:/root/worker-bundle.tar.gz"
        compose exec -T linux-install-worker chmod 600 /root/worker-bundle.tar.gz
        copied_hash=$(compose exec -T linux-install-worker sh -c 'sha256sum < /root/worker-bundle.tar.gz' | cut -d ' ' -f 1)
        if [ "$source_hash" != "$copied_hash" ]; then
            echo "Copied bundle does not match the source. Do not install it; inspect and remove the copied archive before retrying." >&2
            exit 1
        fi
        echo "Private bundle copied to /root/worker-bundle.tar.gz. Use '$0 shell' to extract and install it."
        ;;
    status)
        test "$#" -eq 1 || exit 2
        compose ps -a
        compose exec -T linux-install-worker sh -c 'systemctl is-active docker; cloudflared --version; if command -v aeris >/dev/null; then systemctl is-active aeris-worker; else echo "Aeris is not installed."; fi'
        ;;
    down)
        test "$#" -eq 1 || exit 2
        compose stop
        disconnect_portal
        ;;
    reset)
        if [ "$#" -ne 2 ] || [ "$2" != "--yes" ]; then
            echo "Reset destroys this installation-test host, nested Docker data and all installed worker state. Use: $0 reset --yes" >&2
            exit 2
        fi
        id=$(find_portal)
        docker exec "$id" php /workspaces/aeris/.devcontainer/linux-install-worker/check-reset.php
        disconnect_portal
        compose down --volumes
        echo "Installation-test host removed. Run '$0 up' for a fresh host without Aeris."
        ;;
    *)
        echo "Usage: $0 {up|shell|copy ABSOLUTE_BUNDLE_PATH|forward SITE_PORT|status|down|reset --yes}" >&2
        exit 2
        ;;
esac
