<?php

use Illuminate\Contracts\Console\Kernel;
use MM\Aeris\Integrations\Cloudflare\Models\CloudflareDeployment;
use MM\Aeris\Integrations\Cloudflare\Models\CloudflareHostname;
use MM\Aeris\Integrations\Cloudflare\Models\CloudflareRoute;
use MM\Aeris\Integrations\Cloudflare\Models\CloudflareTunnel;
use MM\Aeris\Workers\Models\WorkerConnection;

try {
    require __DIR__.'/../vendor/autoload.php';
    $app = require __DIR__.'/../bootstrap/app.php';
    $app->make(Kernel::class)->bootstrap();

    if (! $app->environment('devcontainer')
        || config('database.default') !== 'sqlite'
        || config('database.connections.sqlite.database') !== '/workspaces/aeris/storage/devcontainer.sqlite') {
        throw new DomainException('Reset requires the devcontainer SQLite database.');
    }
    foreach (WorkerConnection::query()->pluck('url') as $url) {
        $host = strtolower(rtrim((string) parse_url($url, PHP_URL_HOST), '.'));
        $port = parse_url($url, PHP_URL_PORT);
        $native = $host === 'host.docker.internal' && $port === (int) getenv('AERIS_DEV_WORKER_PORT');
        if (! $native && ! in_array($host, ['linux-worker', 'linux-install-worker'], true)) {
            throw new DomainException('Remove external worker connections before resetting the portal.');
        }
    }
    if (CloudflareTunnel::query()->exists() || CloudflareDeployment::query()->exists()
        || CloudflareRoute::query()->exists() || CloudflareHostname::query()->exists()) {
        throw new DomainException('Remove portal-managed Cloudflare resources before resetting the portal.');
    }
    echo "Portal database and external-resource checks passed.\n";
} catch (DomainException $exception) {
    fwrite(STDERR, $exception->getMessage()."\n");
    exit(1);
} catch (Throwable $exception) {
    error_log((string) $exception);
    fwrite(STDERR, "Could not verify portal reset safety; reset refused.\n");
    exit(1);
}
