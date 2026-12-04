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
        echo "Run php artisan queue:work in a devcontainer terminal for site tasks and backups."
        echo "The scheduler starts automatically with the portal for background status checks."
        exit 0
    fi
    attempt=$((attempt + 1))
    sleep 1
done
echo "Aeris did not respond on port 8000. Check the devcontainer setup output and container logs." >&2
exit 1
