#!/bin/sh
set -eu

cpu=${AERIS_HOST_CPU_MILLIS:-3000}
memory=${AERIS_HOST_MEMORY_MB:-5120}
case "$cpu:$memory" in *[!0-9:]*|:*|*:) echo "Development CPU/memory budgets must be positive integers." >&2; exit 1 ;; esac
test "$cpu" -gt 0 && test "$memory" -gt 0 || {
    echo "Development CPU/memory budgets must be positive integers." >&2
    exit 1
}
mkdir -p /etc/systemd/system.conf.d
printf '[Manager]\nDefaultEnvironment=AERIS_HOST_CPU_MILLIS=%s AERIS_HOST_MEMORY_MB=%s AERIS_SIZE_PRESETS=recommended AERIS_EXPERIMENTAL_PUBLIC_SITE_URLS=true AERIS_EDITOR_LISTEN=off\n' \
    "$cpu" "$memory" > /etc/systemd/system.conf.d/aeris-development.conf
if [ ! -w /sys/fs/cgroup ]; then
    mount -o remount,rw /sys/fs/cgroup
fi
test -w /sys/fs/cgroup || {
    echo "The installation-test host needs a writable private cgroup namespace for systemd." >&2
    exit 1
}
exec /sbin/init
