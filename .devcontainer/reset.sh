#!/bin/sh
set -eu
umask 077

if [ "$#" -ne 1 ] || { [ "$1" != "--yes" ] && [ "$1" != "--force" ]; }; then
    echo "Reset permanently removes this devcontainer's portal storage, native worker sites and both Linux worker profiles." >&2
    echo "Use: sh .devcontainer/reset.sh --yes | --force" >&2
    exit 2
fi

if [ "$1" = "--force" ]; then
    echo "Force reset removes retained local Cloudflare connector state; verify its remote tunnel and any orphaned connector are already removed."
    set -- --force
else
    set --
fi

portal=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
state="$portal/.devcontainer/local"
env_file="$portal/.devcontainer/.env"
test -f "$env_file" || { echo "Create $env_file first." >&2; exit 1; }
test ! -L "$state" || { echo "The local state directory must not be a symlink." >&2; exit 1; }
test ! -L "$state/data" || { echo "The native worker data directory must not be a symlink." >&2; exit 1; }
file_worker=
while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in AERIS_WORKER_PATH=*) file_worker=${line#AERIS_WORKER_PATH=} ;; esac
done < "$env_file"
worker=${AERIS_WORKER_PATH:-$file_worker}
case "$worker" in /*) ;; *) echo "Set an absolute AERIS_WORKER_PATH in $env_file." >&2; exit 1 ;; esac
case "$worker" in *'$'*|*'"'*|*"'"*|*'#'*) echo "AERIS_WORKER_PATH must be an unquoted literal path." >&2; exit 1 ;; esac
worker=$(CDPATH= cd -- "$worker" && pwd -P)
test -f "$worker/go.mod" && test -f "$worker/cmd/aeris-dev-reset/main.go" || {
    echo "The worker checkout does not support development reset." >&2; exit 1;
}
command -v go >/dev/null
command -v docker >/dev/null
command -v shasum >/dev/null
. "$portal/.devcontainer/worker-profile.sh"
id=$(find_portal)
storage=$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/workspaces/aeris/storage"}}{{if eq .Type "volume"}}{{.Name}}{{end}}{{end}}{{end}}' "$id")
case "$storage" in
    *aeris-storage-*) ;;
    *) echo "Cannot identify this devcontainer's storage volume; reset refused." >&2; exit 1 ;;
esac
for container in $(docker ps -aq --no-trunc --filter "volume=$storage"); do
    if [ "$container" != "$id" ]; then
        echo "Portal storage is used by another container; reset refused." >&2
        exit 1
    fi
done
docker exec "$id" php /workspaces/aeris/.devcontainer/check-full-reset.php
if [ -e "$state/data" ]; then
    (cd "$worker" && go run ./cmd/aeris-dev-reset --data-dir "$state/data" --compose-dir "$worker/deploy/wordpress" --check "$@")
fi

echo "Stopping this portal devcontainer."
docker stop "$id" >/dev/null

if [ -e "$state/data" ]; then
    (cd "$worker" && go run ./cmd/aeris-dev-reset --data-dir "$state/data" --compose-dir "$worker/deploy/wordpress" "$@")
fi

hash=$(printf '%s' "$portal" | shasum -a 256 | cut -c 1-12)
export AERIS_WORKER_PATH="$worker" AERIS_LINUX_CREDENTIALS="$state/linux-worker/credentials/worker"
state="$portal/.devcontainer/local/linux-worker"
network="aeris-linux-dev-${hash}_default"
disconnect_portal
docker compose --project-name "aeris-linux-dev-$hash" -f "$portal/.devcontainer/linux-worker/compose.yaml" down --volumes
state="$portal/.devcontainer/local/linux-install-worker"
network="aeris-linux-install-${hash}_default"
disconnect_portal
docker compose --project-name "aeris-linux-install-$hash" -f "$portal/.devcontainer/linux-install-worker/compose.yaml" down --volumes
docker rm "$id" >/dev/null
docker volume rm "$storage" >/dev/null

state="$portal/.devcontainer/local"
for path in "$state/credentials" "$state/linux-worker" "$state/linux-install-worker"; do
    if [ -e "$path" ] || [ -L "$path" ]; then
        rm -rf "$path"
    fi
done
echo "Reset complete. Reopen this checkout in a devcontainer and start the native worker again."
