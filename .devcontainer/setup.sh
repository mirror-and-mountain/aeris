#!/bin/sh
set -eu

cd /workspaces/aeris
if [ -f .env.devcontainer ]; then
    echo "Migrate the existing .env.devcontainer settings, including APP_KEY, into .devcontainer/.env, then remove the old file before setup." >&2
    exit 1
fi
test -f /workspaces/aeris-foundations/composer.json || {
    echo "Set AERIS_FOUNDATIONS_PATH in .devcontainer/.env to the aeris-foundations checkout." >&2
    exit 1
}
test -f /workspaces/aeris-worker/go.mod || {
    echo "Set AERIS_WORKER_PATH in .devcontainer/.env to the aeris-worker checkout." >&2
    exit 1
}

sudo chown "$(id -u):$(id -g)" vendor storage bootstrap/cache public/vendor
rm -f storage/.devcontainer-ready
mkdir -p storage/framework/cache/data storage/framework/sessions storage/framework/views \
    storage/logs storage/app/private bootstrap/cache

touch storage/devcontainer.sqlite

php -r '
    $manifest = json_decode(file_get_contents("composer.json"), true, flags: JSON_THROW_ON_ERROR);
    $version = $manifest["require"]["mirror-and-mountain/aeris-foundations"] ?? null;
    if (! is_string($version) || ! preg_match("/\Av?\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?\z/", $version)) {
        throw new RuntimeException("Pin aeris-foundations to an exact release version before devcontainer setup.");
    }
    $manifest["repositories"] = array_merge([[
        "type" => "path",
        "url" => "../aeris-foundations",
        "options" => ["symlink" => true, "versions" => ["mirror-and-mountain/aeris-foundations" => $version]],
    ]], $manifest["repositories"] ?? []);
    file_put_contents("composer.devcontainer.json", json_encode($manifest, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR).PHP_EOL);
'

if [ -f composer.devcontainer.lock ]; then
    COMPOSER=composer.devcontainer.json composer update mirror-and-mountain/aeris-foundations --with-dependencies --no-interaction --prefer-dist
else
    COMPOSER=composer.devcontainer.json composer install --no-interaction --prefer-dist
fi
    if ! grep -q '^APP_KEY=' .devcontainer/.env; then
        echo "Add an APP_KEY setting to .devcontainer/.env before setup." >&2
        exit 1
    fi
if grep -q '^APP_KEY=$' .devcontainer/.env; then
    php artisan key:generate --env=devcontainer --force
fi
php artisan migrate --force
php artisan vendor:publish --tag=aeris-assets --force
sh .devcontainer/prepare-worker.sh /workspaces/aeris-worker /workspaces/aeris/.devcontainer/local
php .devcontainer/register-worker.php
touch storage/.devcontainer-ready

echo "Aeris is ready. Create a portal account with: php artisan aeris:portal-user"
echo "Required: run php artisan queue:work in a devcontainer terminal and leave it running for site tasks and backups."
echo "For worker bundles, run php artisan queue:work database --queue=worker-bundles --timeout=900 --tries=1 in another terminal."
