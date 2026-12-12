<?php

namespace Tests\Devcontainer;

use Illuminate\Database\SQLiteConnection;
use PDO;
use PDOException;
use Tests\TestCase;

class DevcontainerSqliteTest extends TestCase
{
    /**
     * Reserve the SQLite write lock before authorization reads in the devcontainer.
     *
     * @return void
     */
    public function test_devcontainer_transactions_prevent_read_to_write_lock_upgrades(): void
    {
        $config = $this->databaseConfig('devcontainer');
        $path = tempnam(sys_get_temp_dir(), 'aeris-sqlite-');
        $this->assertNotFalse($path);

        try {
            $first = new PDO('sqlite:'.$path);
            $second = new PDO('sqlite:'.$path);
            $second->exec('PRAGMA busy_timeout = 0');
            $first->exec('CREATE TABLE example (value INTEGER NOT NULL)');
            $first->exec('INSERT INTO example VALUES (0)');
            $connection = new SQLiteConnection($first, $path, '', $config);
            $connection->beginTransaction();
            $connection->select('SELECT value FROM example');
            $second->exec('BEGIN');

            try {
                $second->exec('UPDATE example SET value = 2');
                $this->fail('A concurrent writer acquired the lock before the portal transaction.');
            } catch (PDOException $exception) {
                $this->assertStringContainsString('database is locked', $exception->getMessage());
            }

            $connection->update('UPDATE example SET value = 1');
            $connection->commit();
            $second->exec('UPDATE example SET value = 2');
            $second->exec('COMMIT');
            $this->assertSame(2, (int) $first->query('SELECT value FROM example')->fetchColumn());
        } finally {
            unset($connection, $first, $second);
            unlink($path);
        }
    }

    /**
     * Keep the existing SQLite transaction behavior outside the devcontainer.
     *
     * @return void
     */
    public function test_other_environments_keep_deferred_sqlite_transactions(): void
    {
        $this->assertSame('DEFERRED', $this->databaseConfig('production')['transaction_mode']);
    }

    /**
     * Load the starter's SQLite configuration for a particular environment.
     *
     * @param  string  $environment  Application environment.
     * @return array<string, mixed>
     */
    private function databaseConfig(string $environment): array
    {
        $previousEnv = $_ENV['APP_ENV'] ?? null;
        $previousServer = $_SERVER['APP_ENV'] ?? null;
        $previousProcess = getenv('APP_ENV');
        $_ENV['APP_ENV'] = $_SERVER['APP_ENV'] = $environment;
        putenv('APP_ENV='.$environment);

        try {
            return (require __DIR__.'/../../config/database.php')['connections']['sqlite'];
        } finally {
            if ($previousEnv === null) {
                unset($_ENV['APP_ENV']);
            } else {
                $_ENV['APP_ENV'] = $previousEnv;
            }
            if ($previousServer === null) {
                unset($_SERVER['APP_ENV']);
            } else {
                $_SERVER['APP_ENV'] = $previousServer;
            }
            $previousProcess === false ? putenv('APP_ENV') : putenv('APP_ENV='.$previousProcess);
        }
    }
}
