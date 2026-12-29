<?php
declare(strict_types=1);

namespace VRTravels\Middleware;

use VRTravels\Config\Database;
use VRTravels\Support\HttpException;
use VRTravels\Support\JwtService;
use VRTravels\Support\Request;

final class AuthMiddleware
{
    public static function requireAuth(Request $request): void
    {
        $token = $request->bearerToken();
        if (!$token) {
            throw new HttpException(401, 'Authentication token required.', 'TOKEN_MISSING');
        }

        $claims = JwtService::verify($token);
        $userId = isset($claims['sub']) ? (int) $claims['sub'] : 0;
        if ($userId <= 0) {
            throw new HttpException(401, 'Invalid token subject.', 'TOKEN_INVALID');
        }

        $stmt = Database::connection()->prepare(
            'SELECT id, role, phone, display_name, is_active, must_change_password FROM users WHERE id = ? LIMIT 1'
        );
        $stmt->execute([$userId]);
        $user = $stmt->fetch();

        if (!$user || (int) $user['is_active'] !== 1) {
            throw new HttpException(401, 'User account is inactive or no longer exists.', 'ACCOUNT_INACTIVE');
        }

        $request->auth = [
            'user_id'              => (int) $user['id'],
            'role'                 => (string) $user['role'],
            'phone'                => (string) $user['phone'],
            'display_name'         => (string) $user['display_name'],
            'must_change_password' => (bool) $user['must_change_password'],
        ];
    }
}
