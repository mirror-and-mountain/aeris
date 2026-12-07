<?php

use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Http\Middleware\TrustProxies;
use MM\Aeris\Portal\Middleware\TrustPortalProxies;

$app = Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        web: __DIR__.'/../routes/web.php',
        commands: __DIR__.'/../routes/console.php',
        health: '/up',
    )
    ->withMiddleware(function (Middleware $middleware): void {
        $middleware->replace(TrustProxies::class, TrustPortalProxies::class);
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        $exceptions->dontFlash(['token', 'write_token', 'private_key', 'connector_token']);
    })->create();

if (getenv('APP_ENV') === 'devcontainer') {
    $app->useEnvironmentPath($app->basePath('.devcontainer'));
}

if ($storagePath = env('AERIS_STORAGE_PATH')) {
    $app->useStoragePath($storagePath);
}

return $app;
