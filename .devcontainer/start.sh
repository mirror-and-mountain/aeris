#!/bin/sh
set -eu

cd /workspaces/aeris
if [ -f storage/.devcontainer-ready ]; then
    php .devcontainer/register-worker.php
fi

attempt=0
while [ "$attempt" -lt 30 ]; do
    if curl --fail --silent http://127.0.0.1:8000/up >/dev/null; then
        echo "Aeris is available on forwarded port 8000."
        echo "The scheduler and queue workers start automatically with the portal."
        echo "Queue output is in storage/logs/queue.log and storage/logs/queue-bundles.log."
        exit 0
    fi
    attempt=$((attempt + 1))
    sleep 1
done
echo "Aeris did not respond on port 8000. Check the devcontainer setup output and container logs." >&2
exit 1
