<?php
declare(strict_types=1);

namespace VRTravels\Config;

use PDO;
use PDOException;
use VRTravels\Support\HttpException;

final class Database
{
    private static ?PDO $instance = null;

    public static function connection(): PDO
    {
        if (self::$instance instanceof PDO) {
            return self::$instance;
        }

        $host = Env::get('DB_HOST', '127.0.0.1');
        $port = Env::get('DB_PORT', '3306');
        $name = Env::get('DB_NAME', 'vr_travels');
        $user = Env::get('DB_USER', 'root');
        $pass = Env::get('DB_PASS', '');

        $dsn = "mysql:host={$host};port={$port};dbname={$name};charset=utf8mb4";

        try {
            self::$instance = new PDO($dsn, $user, $pass, [
                PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
                PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
                PDO::ATTR_EMULATE_PREPARES   => false,
                PDO::MYSQL_ATTR_INIT_COMMAND => "SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci",
            ]);
            // Keep MySQL NOW() / CURRENT_TIMESTAMP aligned with PHP APP_TIMEZONE (e.g. +05:30 IST).
            $tzOffset = (new \DateTimeImmutable('now'))->format('P');
            if (preg_match('/^[+-]\d{2}:\d{2}$/', $tzOffset) === 1) {
                self::$instance->exec("SET time_zone = '{$tzOffset}'");
            }
        } catch (PDOException $e) {
            error_log('[VRTravels DB] Connection failed: ' . $e->getMessage());
            throw new HttpException(500, 'Database connection failed.', 'DB_CONNECTION_ERROR');
        }

        return self::$instance;
    }

    /**
     * Execute a callback inside a database transaction with automatic rollback on error.
     *
     * @template T
     * @param callable(PDO): T $fn
     * @return T
     */
    public static function transaction(callable $fn): mixed
    {
        $pdo = self::connection();
        $startedHere = !$pdo->inTransaction();
        if ($startedHere) {
            $pdo->beginTransaction();
        }
        try {
            $result = $fn($pdo);
            if ($startedHere) {
                $pdo->commit();
            }
            return $result;
        } catch (\Throwable $e) {
            if ($startedHere && $pdo->inTransaction()) {
                $pdo->rollBack();
            }
            throw $e;
        }
    }
}
