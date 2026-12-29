<?php
declare(strict_types=1);

namespace VRTravels\Middleware;

use VRTravels\Support\HttpException;
use VRTravels\Support\Request;

final class RoleMiddleware
{
    public static function requireRole(string ...$roles): callable
    {
        return static function (Request $request) use ($roles): void {
            if ($request->auth === null) {
                throw new HttpException(401, 'Unauthorized.', 'TOKEN_MISSING');
            }
            if (!in_array($request->auth['role'], $roles, true)) {
                throw new HttpException(403, 'You do not have permission to access this resource.', 'FORBIDDEN');
            }
        };
    }
}
