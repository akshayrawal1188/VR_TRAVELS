<?php
declare(strict_types=1);

namespace VRTravels\Services;

use VRTravels\Config\Database;
use VRTravels\Config\Env;
use VRTravels\Support\HttpException;
use VRTravels\Support\JwtService;
use VRTravels\Support\PhoneNormalizer;

final class AuthService
{
    /** @return array<string, mixed> */
    public function login(string $phoneInput, string $password, ?string $deviceId = null): array
    {
        $phone = PhoneNormalizer::normalize($phoneInput);
        $loginPhone = $phone['normalized'] ?? trim($phoneInput);

        $pdo = Database::connection();
        $stmt = $pdo->prepare(
            'SELECT id, role, phone, password_hash, display_name, is_active, must_change_password
             FROM users
             WHERE phone = ?
             LIMIT 1'
        );
        $stmt->execute([$loginPhone]);
        $user = $stmt->fetch();

        if (!$user || !password_verify($password, (string) $user['password_hash'])) {
            throw new HttpException(401, 'Invalid phone number or password.', 'INVALID_CREDENTIALS');
        }

        if ((int) $user['is_active'] !== 1) {
            throw new HttpException(403, 'Your account has been disabled. Contact VR Travels Admin.', 'ACCOUNT_DISABLED');
        }

        $studentInfo = null;
        if ($user['role'] === 'STUDENT') {
            $sStmt = $pdo->prepare(
                'SELECT id, student_code, admission_status FROM students WHERE user_id = ? LIMIT 1'
            );
            $sStmt->execute([(int) $user['id']]);
            $studentInfo = $sStmt->fetch() ?: null;
            if (!$studentInfo || $studentInfo['admission_status'] !== 'APPROVED') {
                throw new HttpException(
                    403,
                    'Your admission is not active/approved yet. Contact VR Travels Admin.',
                    'ADMISSION_NOT_APPROVED'
                );
            }
        }

        $pdo->prepare('UPDATE users SET last_login_at = NOW() WHERE id = ?')->execute([(int) $user['id']]);

        $accessToken = JwtService::issueAccessToken([
            'sub'  => (int) $user['id'],
            'role' => (string) $user['role'],
        ]);
        $refreshToken = $this->issueRefreshToken((int) $user['id'], $deviceId);

        return [
            'access_token'  => $accessToken,
            'refresh_token' => $refreshToken,
            'expires_in'    => Env::int('JWT_ACCESS_TTL_SECONDS', 1800),
            'user'          => [
                'id'                   => (int) $user['id'],
                'role'                 => (string) $user['role'],
                'phone'                => (string) $user['phone'],
                'display_name'         => (string) $user['display_name'],
                'must_change_password' => (bool) $user['must_change_password'],
                'student_id'           => $studentInfo ? (int) $studentInfo['id'] : null,
                'student_code'         => $studentInfo ? (string) $studentInfo['student_code'] : null,
            ],
        ];
    }

    /** @return array<string, mixed> */
    public function refresh(string $rawRefreshToken, ?string $deviceId = null): array
    {
        $hash = hash('sha256', trim($rawRefreshToken));
        $pdo = Database::connection();

        $stmt = $pdo->prepare(
            'SELECT rt.id, rt.user_id, rt.expires_at, rt.revoked_at,
                    u.role, u.phone, u.display_name, u.is_active, u.must_change_password
             FROM refresh_tokens rt
             INNER JOIN users u ON u.id = rt.user_id
             WHERE rt.token_hash = ?
             LIMIT 1'
        );
        $stmt->execute([$hash]);
        $row = $stmt->fetch();

        if (!$row || $row['revoked_at'] !== null || strtotime((string) $row['expires_at']) <= time()) {
            throw new HttpException(401, 'Refresh token is invalid or expired.', 'REFRESH_INVALID');
        }
        if ((int) $row['is_active'] !== 1) {
            throw new HttpException(403, 'Account is disabled.', 'ACCOUNT_DISABLED');
        }

        // Rotate refresh token
        $pdo->prepare('UPDATE refresh_tokens SET revoked_at = NOW() WHERE id = ?')->execute([(int) $row['id']]);
        $newRefresh = $this->issueRefreshToken((int) $row['user_id'], $deviceId);

        $accessToken = JwtService::issueAccessToken([
            'sub'  => (int) $row['user_id'],
            'role' => (string) $row['role'],
        ]);

        return [
            'access_token'  => $accessToken,
            'refresh_token' => $newRefresh,
            'expires_in'    => Env::int('JWT_ACCESS_TTL_SECONDS', 1800),
        ];
    }

    public function logout(int $userId, ?string $rawRefreshToken = null, ?string $fcmToken = null): void
    {
        $pdo = Database::connection();
        if ($rawRefreshToken !== null && trim($rawRefreshToken) !== '') {
            $hash = hash('sha256', trim($rawRefreshToken));
            $pdo->prepare('UPDATE refresh_tokens SET revoked_at = NOW() WHERE user_id = ? AND token_hash = ?')
                ->execute([$userId, $hash]);
        } else {
            $pdo->prepare('UPDATE refresh_tokens SET revoked_at = NOW() WHERE user_id = ? AND revoked_at IS NULL')
                ->execute([$userId]);
        }

        if ($fcmToken !== null && trim($fcmToken) !== '') {
            $pdo->prepare('UPDATE user_fcm_tokens SET is_active = 0 WHERE user_id = ? AND fcm_token = ?')
                ->execute([$userId, trim($fcmToken)]);
        }
    }

    public function changePassword(int $userId, string $currentPassword, string $newPassword): void
    {
        if (strlen($newPassword) < 6) {
            throw new HttpException(422, 'New password must be at least 6 characters.', 'VALIDATION_ERROR');
        }

        $pdo = Database::connection();
        $stmt = $pdo->prepare('SELECT password_hash FROM users WHERE id = ? LIMIT 1');
        $stmt->execute([$userId]);
        $user = $stmt->fetch();

        if (!$user || !password_verify($currentPassword, (string) $user['password_hash'])) {
            throw new HttpException(422, 'Current password is incorrect.', 'INVALID_PASSWORD');
        }

        $algo = defined('PASSWORD_ARGON2ID') ? PASSWORD_ARGON2ID : PASSWORD_BCRYPT;
        $newHash = password_hash($newPassword, $algo);

        $pdo->prepare('UPDATE users SET password_hash = ?, must_change_password = 0 WHERE id = ?')
            ->execute([$newHash, $userId]);
    }

    public function registerFcmToken(int $userId, string $fcmToken, string $platform = 'ANDROID', ?string $deviceId = null): void
    {
        $token = trim($fcmToken);
        if ($token === '' || strlen($token) > 255) {
            throw new HttpException(422, 'Valid FCM token is required.', 'VALIDATION_ERROR');
        }
        $platform = strtoupper($platform);
        if (!in_array($platform, ['ANDROID', 'IOS', 'WEB'], true)) {
            $platform = 'ANDROID';
        }

        $stmt = Database::connection()->prepare(
            'INSERT INTO user_fcm_tokens (user_id, fcm_token, device_id, platform, is_active, last_seen_at)
             VALUES (?, ?, ?, ?, 1, NOW())
             ON DUPLICATE KEY UPDATE user_id = VALUES(user_id), device_id = VALUES(device_id),
                                     platform = VALUES(platform), is_active = 1, last_seen_at = NOW()'
        );
        $stmt->execute([$userId, $token, $deviceId, $platform]);
    }

    public function unregisterFcmToken(int $userId, string $fcmToken): void
    {
        Database::connection()
            ->prepare('UPDATE user_fcm_tokens SET is_active = 0 WHERE user_id = ? AND fcm_token = ?')
            ->execute([$userId, trim($fcmToken)]);
    }

    private function issueRefreshToken(int $userId, ?string $deviceId): string
    {
        $raw = bin2hex(random_bytes(32));
        $hash = hash('sha256', $raw);
        $days = Env::int('JWT_REFRESH_TTL_DAYS', 30);
        $expiresAt = date('Y-m-d H:i:s', time() + ($days * 86400));

        Database::connection()
            ->prepare('INSERT INTO refresh_tokens (user_id, token_hash, device_id, expires_at) VALUES (?, ?, ?, ?)')
            ->execute([$userId, $hash, $deviceId, $expiresAt]);

        return $raw;
    }
}
