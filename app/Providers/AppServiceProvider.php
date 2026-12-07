<?php

namespace App\Providers;

use App\Support\DevcontainerWorkerBundle;
use Illuminate\Support\ServiceProvider;
use MM\Aeris\Workers\Services\WorkerBundle;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register application-specific extensions.
     *
     * @return void
     */
    public function register(): void
    {
        if ($this->app->environment('devcontainer')) {
            $this->app->bind(WorkerBundle::class, DevcontainerWorkerBundle::class);
        }
    }

    /**
     * Bootstrap application-specific extensions.
     *
     * @return void
     */
    public function boot(): void {}
}
