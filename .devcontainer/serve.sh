#!/bin/sh
set -eu

cd /workspaces/aeris
while [ ! -f storage/.devcontainer-ready ] || [ ! -f vendor/autoload.php ] || [ ! -f .devcontainer/.env ]; do
    sleep 1
done

php artisan schedule:work &
scheduler_pid=$!
php artisan serve --host=127.0.0.1 --port=8000 --tries=1 --no-reload &
portal_pid=$!
sh .devcontainer/queue.sh >> storage/logs/queue.log 2>&1 &
queue_pid=$!
sh .devcontainer/queue.sh database --queue=worker-bundles --timeout=900 --tries=1 >> storage/logs/queue-bundles.log 2>&1 &
bundle_pid=$!

cleanup() {
    trap - EXIT INT TERM
    kill "$portal_pid" "$scheduler_pid" "$queue_pid" "$bundle_pid" 2>/dev/null || true
    wait "$portal_pid" 2>/dev/null || true
    wait "$scheduler_pid" 2>/dev/null || true
    wait "$queue_pid" 2>/dev/null || true
    wait "$bundle_pid" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 0' INT TERM

while kill -0 "$portal_pid" 2>/dev/null && kill -0 "$scheduler_pid" 2>/dev/null; do
    sleep 1
done
echo "The portal or scheduler stopped unexpectedly. Restart the devcontainer and check its logs." >&2
exit 1
