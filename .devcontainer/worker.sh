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
file_editor_port=
file_budget_cpu=
file_budget_memory=
file_ssh_bind=
file_ssh_host=
file_ssh_mode=
file_ssh_start=
file_ssh_end=
while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
        AERIS_WORKER_PATH=*) file_worker=${line#AERIS_WORKER_PATH=} ;;
        AERIS_DEV_WORKER_PORT=*) file_port=${line#AERIS_DEV_WORKER_PORT=} ;;
        AERIS_DEV_EDITOR_PORT=*) file_editor_port=${line#AERIS_DEV_EDITOR_PORT=} ;;
        AERIS_DEV_WORKER_BUDGET_CPU_MILLIS=*) file_budget_cpu=${line#AERIS_DEV_WORKER_BUDGET_CPU_MILLIS=} ;;
        AERIS_DEV_WORKER_BUDGET_MEMORY_MB=*) file_budget_memory=${line#AERIS_DEV_WORKER_BUDGET_MEMORY_MB=} ;;
        AERIS_SSH_BIND_ADDRESS=*) file_ssh_bind=${line#AERIS_SSH_BIND_ADDRESS=} ;;
        AERIS_SSH_PUBLIC_HOST=*) file_ssh_host=${line#AERIS_SSH_PUBLIC_HOST=} ;;
        AERIS_SSH_FIREWALL_MODE=*) file_ssh_mode=${line#AERIS_SSH_FIREWALL_MODE=} ;;
        AERIS_SSH_PORT_START=*) file_ssh_start=${line#AERIS_SSH_PORT_START=} ;;
        AERIS_SSH_PORT_END=*) file_ssh_end=${line#AERIS_SSH_PORT_END=} ;;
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
editor_port=${AERIS_DEV_EDITOR_PORT:-${file_editor_port:-18083}}
case "$editor_port" in
    ''|*[!0-9]*) echo "AERIS_DEV_EDITOR_PORT must be a port number." >&2; exit 2 ;;
esac
if [ "$editor_port" -lt 1024 ] || [ "$editor_port" -gt 65535 ] || [ "$editor_port" -eq "$port" ]; then
    echo "AERIS_DEV_EDITOR_PORT must be between 1024 and 65535 and different from the worker port." >&2
    exit 2
fi
command -v go >/dev/null || { echo "Go is required on the host." >&2; exit 1; }
command -v docker >/dev/null || { echo "Docker is required on the host." >&2; exit 1; }
if command -v lsof >/dev/null 2>&1; then
    if pids=$(lsof -nP -iTCP:"$port" -sTCP:LISTEN -t); then
        echo "Port $port is already in use by process(es): $pids." >&2
        echo "If this is the existing development worker, stop it in its original terminal before restarting. No process or data was changed." >&2
        exit 1
    fi
fi
sh "$portal/.devcontainer/prepare-worker.sh" "$worker" "$state"
mkdir -p "$state/data"

export AERIS_DATA_DIR="$state/data"
export AERIS_TEMPLATES_DIR="$worker/deploy"
export AERIS_CONTAINER_ENGINE=docker
export AERIS_HOST_CPU_MILLIS="${AERIS_DEV_WORKER_BUDGET_CPU_MILLIS:-${file_budget_cpu:-${AERIS_HOST_CPU_MILLIS:-5000}}}"
export AERIS_HOST_MEMORY_MB="${AERIS_DEV_WORKER_BUDGET_MEMORY_MB:-${file_budget_memory:-${AERIS_HOST_MEMORY_MB:-5632}}}"
export AERIS_SIZE_PRESETS="${AERIS_SIZE_PRESETS:-recommended}"
export AERIS_API_TOKEN_FILE="$state/credentials/worker/token"
export AERIS_TLS_CERT="$state/credentials/worker/worker.crt"
export AERIS_TLS_KEY="$state/credentials/worker/worker.key"
export AERIS_TLS_CLIENT_CA="$state/credentials/worker/ca.crt"
export AERIS_EDITOR_LISTEN="${AERIS_EDITOR_LISTEN:-127.0.0.1:$editor_port}"
export AERIS_EDITOR_PUBLIC_URL="${AERIS_EDITOR_PUBLIC_URL:-http://localhost:$editor_port}"
export AERIS_SSH_BIND_ADDRESS="${AERIS_SSH_BIND_ADDRESS:-${file_ssh_bind:-127.0.0.1}}"
export AERIS_SSH_PUBLIC_HOST="${AERIS_SSH_PUBLIC_HOST:-${file_ssh_host:-127.0.0.1}}"
# Loopback SSH is reachable from this Mac only; ssh.<site> records resolve to it.
case "$AERIS_SSH_BIND_ADDRESS" in
    127.0.0.1|::1) export AERIS_SSH_LOCAL_ONLY=1 ;;
    *) export AERIS_SSH_LOCAL_ONLY=0 ;;
esac
export AERIS_SSH_FIREWALL_MODE="${AERIS_SSH_FIREWALL_MODE:-${file_ssh_mode:-manual}}"
export AERIS_SSH_PORT_START="${AERIS_SSH_PORT_START:-${file_ssh_start:-49152}}"
export AERIS_SSH_PORT_END="${AERIS_SSH_PORT_END:-${file_ssh_end:-65535}}"
unset AERIS_API_TOKEN AERIS_INSTALL_DIR
cd "$worker"
echo "Starting the development worker on port $port; press Ctrl-C to stop it."
exec go run ./cmd/aeris serve --listen "0.0.0.0:$port"
