#!/bin/sh
set -eu

unset DOCKER_HOST DOCKER_CONTEXT AERIS_INSTALL_DIR
umask 077
chmod 700 /var/lib/aeris
mkdir -p /var/lib/aeris/worker /var/lib/aeris/home
chmod 700 /var/lib/aeris/worker /var/lib/aeris/home
if [ ! -e /var/lib/aeris/credentials ]; then
    mkdir /var/lib/aeris/credentials
    cp /run/aeris-seed/worker.crt /run/aeris-seed/worker.key /run/aeris-seed/ca.crt /run/aeris-seed/token /var/lib/aeris/credentials/
fi
for file in worker.crt worker.key ca.crt token; do
    test -s "/var/lib/aeris/credentials/$file" || {
        echo "Worker credentials are incomplete; inspect the worker data volume." >&2
        exit 1
    }
done
chown 33:33 /var/lib/aeris /var/lib/aeris/worker /var/lib/aeris/home
chown -R 33:33 /var/lib/aeris/credentials
if [ -f /var/lib/aeris/worker/.worker.lock ]; then
    chown 33:33 /var/lib/aeris/worker/.worker.lock
fi
(umask 022; TINI_SUBREAPER=1 exec dockerd-entrypoint.sh dockerd --host=unix:///var/run/docker.sock) &
daemon=$!
worker=
cleanup() {
    trap - TERM INT EXIT
    if [ -n "$worker" ]; then
        kill "$worker" 2>/dev/null || true
        wait "$worker" 2>/dev/null || true
    fi
    kill "$daemon" 2>/dev/null || true
    wait "$daemon" 2>/dev/null || true
}
trap cleanup TERM INT EXIT

attempt=0
until docker info >/dev/null 2>&1; do
    if ! kill -0 "$daemon" 2>/dev/null || [ "$attempt" -ge 60 ]; then
        echo "Nested Docker daemon failed to start." >&2
        exit 1
    fi
    attempt=$((attempt + 1))
    sleep 1
done

chown root:33 /var/run/docker.sock
chmod 660 /var/run/docker.sock
su-exec 33:33 env HOME=/var/lib/aeris/home aeris serve --listen 0.0.0.0:8081 &
worker=$!
while kill -0 "$daemon" 2>/dev/null && kill -0 "$worker" 2>/dev/null; do
    sleep 2
done
echo "Nested Docker daemon or worker exited; stopping the profile." >&2
exit 1
