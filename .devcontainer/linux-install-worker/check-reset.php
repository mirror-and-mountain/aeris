<?php

use Illuminate\Contracts\Console\Kernel;
use MM\Aeris\Workers\Models\WorkerConnection;

try {
    require __DIR__.'/../../vendor/autoload.php';
    $app = require __DIR__.'/../../bootstrap/app.php';
    $app->make(Kernel::class)->bootstrap();
    if (! $app->environment('devcontainer')) {
        throw new DomainException('Installation-test reset is restricted to the devcontainer.');
    }
    if (WorkerConnection::query()->pluck('url')->contains(
        static fn (string $url): bool => strtolower(rtrim((string) parse_url($url, PHP_URL_HOST), '.')) === 'linux-install-worker'
    )) {
        throw new DomainException('Remove the unused linux-install-worker connection in the portal before resetting this host. Migrate or delete its environments first.');
    }
    echo "No installation-test connection remains in this portal.\n";
} catch (DomainException $exception) {
    fwrite(STDERR, $exception->getMessage()."\n");
    exit(1);
} catch (Throwable $exception) {
    error_log((string) $exception);
    fwrite(STDERR, "Could not verify installation-test worker usage; reset refused.\n");
    exit(1);
}
