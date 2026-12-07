<?php

use Illuminate\Contracts\Console\Kernel;
use MM\Aeris\Workers\Models\WorkerConnection;
use MM\Aeris\Workers\Services\AerisWorker;

try {
    require __DIR__.'/../../vendor/autoload.php';
    $app = require __DIR__.'/../../bootstrap/app.php';
    $app->make(Kernel::class)->bootstrap();
    if (! $app->environment('devcontainer')) {
        throw new RuntimeException('Development worker check is restricted to the devcontainer.');
    }
    $matches = WorkerConnection::where('name', 'Linux Development Worker')->get();
    if ($matches->count() > 1) {
        throw new RuntimeException('Duplicate Linux Development Worker connections.');
    }
    $connection = $matches->first();
    if ($connection !== null) {
        if ($connection->url !== 'https://linux-worker:8081') {
            throw new RuntimeException('Unexpected Linux Development Worker URL.');
        }
        $client = AerisWorker::forConnection($connection);
    } else {
        $directory = __DIR__.'/../local/linux-worker/credentials/portal/';
        $read = static function (string $file) use ($directory): string {
            $value = @file_get_contents($directory.$file);
            if ($value === false || trim($value) === '') {
                throw new RuntimeException("Missing Linux worker credential $file.");
            }

            return $value;
        };
        $client = new AerisWorker('https://linux-worker:8081', trim($read('token')), [
            'ca_cert' => $read('ca.crt'),
            'client_cert' => $read('portal.crt'),
            'client_key' => $read('portal.key'),
        ]);
    }
    $capacity = $client->resourceStatus();
    if (($capacity['hybrid_reservations'] ?? false) !== true) {
        throw new RuntimeException('The worker is authenticated but its running build cannot report hybrid environment capacity. Rebuild the Linux development profile.');
    }
    echo "Authenticated Linux worker is ready and supports hybrid environment capacity reporting.\n";
} catch (Throwable $exception) {
    fwrite(STDERR, 'Linux worker check failed: '.$exception->getMessage()."\n");
    exit(1);
}
