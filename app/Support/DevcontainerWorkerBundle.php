<?php

namespace App\Support;

use MM\Aeris\Workers\Exceptions\WorkerBundleFailure;
use MM\Aeris\Workers\Services\WorkerBundle;
use MM\Aeris\Workers\Services\WorkerPrivateFiles;

class DevcontainerWorkerBundle extends WorkerBundle
{
    public const VERSION = 'v0.0.0-dev';

    /**
     * Snapshot the local worker only for the explicit devcontainer version.
     *
     * @param  string  $source  Private checkout destination.
     * @param  WorkerPrivateFiles  $files  Isolated build workspace.
     * @param  array<string, string>  $data  Validated bundle parameters.
     * @return void
     */
    protected function compile(string $source, WorkerPrivateFiles $files, array $data): void
    {
        if ($data['version'] !== self::VERSION) {
            parent::compile($source, $files, $data);

            return;
        }
        if (! app()->environment('devcontainer')) {
            throw new WorkerBundleFailure('Local worker bundles are restricted to the devcontainer.');
        }
        $checkout = '/workspaces/aeris-worker';
        if (! is_file($checkout.'/go.mod')) {
            throw new WorkerBundleFailure('Mount the worker checkout at /workspaces/aeris-worker before building a local bundle.');
        }
        $this->run(['tar', '-cf', $files->path.'/local-source.tar', '--exclude=.git', '--exclude=node_modules',
            '--exclude=.env', '-C', $checkout, 'go.mod', 'go.sum', 'cmd', 'internal', 'deploy'], $files->path);
        $this->run(['tar', '-xf', $files->path.'/local-source.tar', '-C', $source], $files->path);
        $env = [
            'GIT_CONFIG_NOSYSTEM' => '1', 'GIT_CONFIG_GLOBAL' => '/dev/null', 'GIT_TERMINAL_PROMPT' => '0',
            'GIT_CONFIG_COUNT' => '0', 'HOME' => $files->path, 'TMPDIR' => $files->path,
            'GOCACHE' => $files->path.'/go-cache', 'GOMODCACHE' => $files->path.'/go-mod',
            'GOWORK' => 'off', 'GOFLAGS' => '-modcacherw', 'GOENV' => 'off', 'GOTOOLCHAIN' => 'auto',
            'GOPROXY' => 'https://proxy.golang.org,direct', 'GOSUMDB' => 'sum.golang.org',
            'GOPRIVATE' => '', 'GONOSUMDB' => '', 'GONOPROXY' => '', 'GOINSECURE' => '',
            'CGO_ENABLED' => '0', 'GOOS' => $data['os'], 'GOARCH' => $data['arch'],
        ];
        $this->run(['go', 'build', '-trimpath', '-ldflags',
            '-X github.com/mirror-and-mountain/aeris-worker/internal/cli.version='.self::VERSION,
            '-o', $files->path.'/aeris', './cmd/aeris'], $source, $env);
    }
}
