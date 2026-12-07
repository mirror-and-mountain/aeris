<?php

namespace Tests\Devcontainer;

use App\Providers\AppServiceProvider;
use App\Support\DevcontainerWorkerBundle;
use MM\Aeris\Workers\Exceptions\WorkerBundleFailure;
use MM\Aeris\Workers\Services\WorkerBundle;
use MM\Aeris\Workers\Services\WorkerPrivateFiles;
use Tests\TestCase;

require_once __DIR__.'/../../app/Support/DevcontainerWorkerBundle.php';
require_once __DIR__.'/../../app/Providers/AppServiceProvider.php';

class DevcontainerWorkerBundleTest extends TestCase
{
    /**
     * Keep production builds on the normal fixed-tag compiler.
     *
     * @return void
     */
    public function test_local_compiler_is_bound_only_in_the_devcontainer(): void
    {
        foreach (['production', 'local', 'testing'] as $environment) {
            $this->app->instance('env', $environment);
            (new AppServiceProvider($this->app))->register();
            $this->assertSame(WorkerBundle::class, $this->app->make(WorkerBundle::class)::class);
        }
        $this->app->instance('env', 'devcontainer');
        (new AppServiceProvider($this->app))->register();
        $this->assertInstanceOf(DevcontainerWorkerBundle::class, $this->app->make(WorkerBundle::class));
    }

    /**
     * Refuse a local build outside the development environment even if bound.
     *
     * @return void
     */
    public function test_local_version_cannot_build_outside_the_devcontainer(): void
    {
        $files = new WorkerPrivateFiles;
        try {
            $this->expectException(WorkerBundleFailure::class);
            $this->expectExceptionMessage('restricted to the devcontainer');
            (new DevcontainerWorkerBundle)->build([
                'name' => 'Local fixture', 'url' => 'https://linux-install-worker:8081',
                'version' => DevcontainerWorkerBundle::VERSION, 'os' => 'linux', 'arch' => 'arm64',
            ], $files);
        } finally {
            $files->clean();
        }
    }
}
