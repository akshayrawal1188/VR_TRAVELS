<?php
declare(strict_types=1);

use VRTravels\Config\Env;

$root = dirname(__DIR__);
$composerAutoload = $root . '/vendor/autoload.php';
if (is_file($composerAutoload)) {
    require_once $composerAutoload;
}

// Fallback PSR-4 autoloader for VRTravels\* (works even before composer install)
spl_autoload_register(static function (string $class) use ($root): void {
    $prefix = 'VRTravels\\';
    if (!str_starts_with($class, $prefix)) {
        return;
    }
    $relative = str_replace('\\', DIRECTORY_SEPARATOR, substr($class, strlen($prefix)));
    $file = $root . DIRECTORY_SEPARATOR . 'src' . DIRECTORY_SEPARATOR . $relative . '.php';
    if (is_file($file)) {
        require_once $file;
    }
});

Env::load($root . '/.env');
date_default_timezone_set(Env::get('APP_TIMEZONE', 'Asia/Kolkata') ?: 'Asia/Kolkata');
