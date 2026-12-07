<?php

use Illuminate\Contracts\Console\Kernel;
use Illuminate\Support\Facades\DB;
use MM\Aeris\Workers\Models\WorkerConnection;

try {
    require __DIR__.'/../vendor/autoload.php';
    $app = require __DIR__.'/../bootstrap/app.php';
    $app->make(Kernel::class)->bootstrap();

    if (! $app->environment('devcontainer')) {
        throw new DomainException('Development worker registration is restricted to the devcontainer.');
    }

    $port = getenv('AERIS_DEV_WORKER_PORT');
    if (! is_string($port) || ! ctype_digit($port) || (int) $port < 1024 || (int) $port > 65535) {
        throw new DomainException('AERIS_DEV_WORKER_PORT must be between 1024 and 65535.');
    }
    $credentials = __DIR__.'/local/credentials/portal/';
    $read = static function (string $file) use ($credentials): string {
        $value = file_get_contents($credentials.$file);
        if ($value === false || trim($value) === '') {
            throw new DomainException("Development worker credential $file is missing or empty.");
        }

        return $value;
    };
    $token = trim($read('token'));
    if (strlen($token) < 32 || preg_match('/\s/', $token)) {
        throw new DomainException('Development worker token is invalid.');
    }
    $identity = ['ca_cert' => $read('ca.crt'), 'client_cert' => $read('portal.crt'), 'client_key' => $read('portal.key')];
    $url = 'https://host.docker.internal:'.(int) $port;
    $name = 'Local Development Worker';

    DB::transaction(function () use ($name, $url, $token, $identity): void {
        if (WorkerConnection::where('url', $url)->where('name', '!=', $name)->exists()) {
            throw new DomainException('The development worker URL is already registered under another name; inspect that connection before continuing.');
        }
        $matches = WorkerConnection::where('name', $name)->lockForUpdate()->get();
        if ($matches->count() > 1) {
            throw new DomainException('More than one Local Development Worker exists; resolve the duplicate connections manually.');
        }
        $worker = $matches->first();
        if ($worker !== null) {
            if ($worker->url !== $url || ! hash_equals($worker->token, $token) || $worker->tls_identity !== $identity) {
                throw new DomainException('The existing Local Development Worker has different credentials or URL. It was not changed; inspect the connection and local credentials.');
            }

            return;
        }
        WorkerConnection::create(['name' => $name, 'url' => $url, 'token' => $token, 'tls_identity' => $identity]);
    });

    echo "Local Development Worker is registered at $url.\n";
} catch (DomainException $exception) {
    fwrite(STDERR, $exception->getMessage()."\n");
    exit(1);
} catch (Throwable $exception) {
    error_log((string) $exception);
    fwrite(STDERR, "Development worker registration failed; inspect the error above.\n");
    exit(1);
}
