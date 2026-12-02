#!/bin/sh
set -eu
umask 077

portal=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
env_file="$portal/.devcontainer/.env"
test -f "$env_file" || {
    echo "Create $env_file from .env.example before starting the worker." >&2
    exit 1
}
file_worker=
file_port=
while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
        AERIS_WORKER_PATH=*) file_worker=${line#AERIS_WORKER_PATH=} ;;
        AERIS_DEV_WORKER_PORT=*) file_port=${line#AERIS_DEV_WORKER_PORT=} ;;
    esac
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
state="$portal/.devcontainer/local"
port=${AERIS_DEV_WORKER_PORT:-${file_port:-18082}}
case "$port" in
    ''|*[!0-9]*) echo "AERIS_DEV_WORKER_PORT must be a port number." >&2; exit 2 ;;
esac
if [ "$port" -lt 1024 ] || [ "$port" -gt 65535 ]; then
    echo "AERIS_DEV_WORKER_PORT must be between 1024 and 65535." >&2
    exit 2
fi
command -v go >/dev/null || { echo "Go is required on the host." >&2; exit 1; }
command -v docker >/dev/null || { echo "Docker is required on the host." >&2; exit 1; }
sh "$portal/.devcontainer/prepare-worker.sh" "$worker" "$state"
mkdir -p "$state/data"

export AERIS_DATA_DIR="$state/data"
export AERIS_COMPOSE_DIR="$worker/deploy/wordpress"
export AERIS_CONTAINER_ENGINE=docker
export AERIS_API_TOKEN_FILE="$state/credentials/worker/token"
export AERIS_TLS_CERT="$state/credentials/worker/worker.crt"
export AERIS_TLS_KEY="$state/credentials/worker/worker.key"
export AERIS_TLS_CLIENT_CA="$state/credentials/worker/ca.crt"
unset AERIS_API_TOKEN AERIS_INSTALL_DIR
cd "$worker"
echo "Starting the development worker on port $port; press Ctrl-C to stop it."
exec go run ./cmd/aeris serve --listen "0.0.0.0:$port"
