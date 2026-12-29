<?php
declare(strict_types=1);

// Usage: php backend/bin/create_admin.php <phone_10_digits> <password> "<display_name>"

if (PHP_SAPI !== 'cli') {
    exit(1);
}

require_once dirname(__DIR__) . '/src/bootstrap.php';

use VRTravels\Config\Database;
use VRTravels\Support\PhoneNormalizer;

if ($argc < 3) {
    echo "Usage: php bin/create_admin.php <phone> <password> [display_name]\n";
    exit(1);
}

$phone = PhoneNormalizer::requireTenDigits($argv[1], 'Admin phone');
$password = $argv[2];
$name = $argv[3] ?? 'VR Travels Admin';
$algo = defined('PASSWORD_ARGON2ID') ? PASSWORD_ARGON2ID : PASSWORD_BCRYPT;
$hash = password_hash($password, $algo);

Database::connection()->prepare(
    "INSERT INTO users (role, phone, password_hash, display_name, is_active, must_change_password)
     VALUES ('ADMIN', ?, ?, ?, 1, 0)
     ON DUPLICATE KEY UPDATE role = 'ADMIN', password_hash = VALUES(password_hash),
                             display_name = VALUES(display_name), is_active = 1, must_change_password = 0"
)->execute([$phone, $hash, $name]);

echo "Admin account ready for phone {$phone} ({$name}).\n";
