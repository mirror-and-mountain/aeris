#!/bin/sh
# Keep a queue consumer running, restarting it after queue:restart, crashes or code changes.
set -u

cd /workspaces/aeris
running=1
trap 'running=0; kill "$worker_pid" 2>/dev/null || true' INT TERM
while [ "$running" -eq 1 ]; do
    php artisan queue:work "$@" &
    worker_pid=$!
    wait "$worker_pid" || true
    [ "$running" -eq 1 ] && sleep 1
done
