#!/bin/sh
set -eu
umask 077

if [ "$#" -ne 2 ]; then
    echo "Usage: sh prepare-worker.sh WORKER_CHECKOUT STATE_DIRECTORY" >&2
    exit 2
fi
worker=$1
state=$2
test -f "$worker/deploy/create-worker-credentials.sh" || {
    echo "Worker credential helper not found in $worker." >&2
    exit 1
}
mkdir -p "$state"
if [ ! -e "$state/credentials" ]; then
    sh "$worker/deploy/create-worker-credentials.sh" "$state/credentials" host.docker.internal
fi
for file in worker/worker.crt worker/worker.key worker/ca.crt worker/token portal/portal.crt portal/portal.key portal/ca.crt portal/token; do
    test -s "$state/credentials/$file" || {
        echo "Development worker credentials are incomplete: $file. Preserve and inspect $state/credentials." >&2
        exit 1
    }
done
if ! cmp -s "$state/credentials/worker/token" "$state/credentials/portal/token" ||
   ! cmp -s "$state/credentials/worker/ca.crt" "$state/credentials/portal/ca.crt"; then
    echo "Development worker and portal credentials do not match. Preserve and inspect $state/credentials." >&2
    exit 1
fi
