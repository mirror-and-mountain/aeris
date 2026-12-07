<?php

use Illuminate\Contracts\Console\Kernel;
use Illuminate\Support\Facades\DB;
use MM\Aeris\Workers\Models\WorkerConnection;

try {
    require __DIR__.'/../../vendor/autoload.php';
    $app = require __DIR__.'/../../bootstrap/app.php';
    $app->make(Kernel::class)->bootstrap();
    if (! $app->environment('devcontainer')) {
        throw new DomainException('Linux development worker registration is restricted to the devcontainer.');
    }

    $directory = __DIR__.'/../local/linux-worker/credentials/portal/';
    $read = static function (string $file) use ($directory): string {
        $value = @file_get_contents($directory.$file);
        if ($value === false || trim($value) === '') {
            throw new DomainException("Linux development worker credential $file is missing or empty.");
        }

        return $value;
    };
    $token = trim($read('token'));
    if (strlen($token) < 32 || preg_match('/\s/', $token)) {
        throw new DomainException('Linux development worker token is invalid.');
    }
    $identity = ['ca_cert' => $read('ca.crt'), 'client_cert' => $read('portal.crt'), 'client_key' => $read('portal.key')];
    $url = 'https://linux-worker:8081';
    $name = 'Linux Development Worker';

    DB::transaction(function () use ($name, $url, $token, $identity): void {
        if (WorkerConnection::where('url', $url)->where('name', '!=', $name)->exists()) {
            throw new DomainException('The Linux development worker URL is already registered under another name.');
        }
        $matches = WorkerConnection::where('name', $name)->lockForUpdate()->get();
        if ($matches->count() > 1) {
            throw new DomainException('More than one Linux Development Worker exists; resolve the duplicates manually.');
        }
        $worker = $matches->first();
        if ($worker !== null) {
            if ($worker->url !== $url || ! hash_equals($worker->token, $token) || $worker->tls_identity !== $identity) {
                throw new DomainException('The Linux Development Worker has different credentials or URL. It was not changed.');
            }

            return;
        }
        WorkerConnection::create(['name' => $name, 'url' => $url, 'token' => $token, 'tls_identity' => $identity]);
    });
    echo "Linux Development Worker registered at $url.\n";
} catch (DomainException $exception) {
    fwrite(STDERR, $exception->getMessage()."\n");
    exit(1);
} catch (Throwable $exception) {
    error_log((string) $exception);
    fwrite(STDERR, "Linux development worker registration failed; inspect the error above.\n");
    exit(1);
}
