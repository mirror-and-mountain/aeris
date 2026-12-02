#!/bin/sh
set -eu

cd /workspaces/aeris
test -f /workspaces/aeris-foundations/composer.json || {
    echo "Clone aeris-foundations alongside aeris before opening the devcontainer." >&2
    exit 1
}

sudo chown "$(id -u):$(id -g)" vendor storage bootstrap/cache public/vendor
rm -f storage/.devcontainer-ready
mkdir -p storage/framework/cache/data storage/framework/sessions storage/framework/views \
    storage/logs storage/app/private bootstrap/cache

if [ ! -f .env.devcontainer ]; then
    cp .devcontainer/.env.example .env.devcontainer
fi
touch storage/devcontainer.sqlite

php -r '
    $manifest = json_decode(file_get_contents("composer.json"), true, flags: JSON_THROW_ON_ERROR);
    $manifest["repositories"] = array_merge([[
        "type" => "path",
        "url" => "../aeris-foundations",
        "options" => ["symlink" => true, "versions" => ["mirror-and-mountain/aeris-foundations" => "1.0.0"]],
    ]], $manifest["repositories"] ?? []);
    file_put_contents("composer.devcontainer.json", json_encode($manifest, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR).PHP_EOL);
'

COMPOSER=composer.devcontainer.json composer install --no-interaction --prefer-dist
if grep -q '^APP_KEY=$' .env.devcontainer; then
    php artisan key:generate --env=devcontainer --force
fi
php artisan migrate --force
php artisan vendor:publish --tag=aeris-assets --force
touch storage/.devcontainer-ready

echo "Aeris is ready. Create a portal account with: php artisan aeris:portal-user"
