#!/bin/sh
set -eu

cd /workspaces/aeris
while [ ! -f storage/.devcontainer-ready ] || [ ! -f vendor/autoload.php ] || [ ! -f .devcontainer/.env ]; do
    sleep 1
done

exec php artisan serve --host=127.0.0.1 --port=8000 --tries=1 --no-reload
