#!/bin/sh
set -eu
umask 077

: "${APP_KEY:?APP_KEY is required. Generate it once and preserve it with your backups.}"
storage=${AERIS_STORAGE_PATH:-/data/storage}
mkdir -p "$storage/framework/cache/data" "$storage/framework/sessions" \
    "$storage/framework/views" "$storage/logs" "$storage/app/private"

exec /usr/local/bin/docker-php-serversideup-entrypoint "$@"
