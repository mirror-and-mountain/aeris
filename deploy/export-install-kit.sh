#!/bin/sh
set -eu

destination=${1:?Usage: sh deploy/export-install-kit.sh /path/to/aeris-docker}
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
test -d "$destination"
for file in compose.yaml compose.local.yaml compose.hosting.yaml .env.example; do
    cp "$root/$file" "$destination/$file"
done
sed 's|./deploy/worker-credentials:|./worker-credentials:|' "$root/compose.yaml" > "$destination/compose.yaml"
