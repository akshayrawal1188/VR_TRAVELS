<?php
declare(strict_types=1);

namespace VRTravels\Support;

use VRTravels\Config\Env;

/**
 * Dependency-free HS256 JWT implementation using PHP OpenSSL / hash_hmac.
 */
final class JwtService
{
    private static function secret(): string
    {
        $secret = Env::get('JWT_SECRET', '');
        if (strlen($secret) < 32) {
            throw new HttpException(500, 'Server JWT_SECRET is not configured properly (min 32 chars).', 'CONFIG_ERROR');
        }
        return $secret;
    }

    public static function base64UrlEncode(string $data): string
    {
        return rtrim(strtr(base64_encode($data), '+/', '-_'), '=');
    }

    public static function base64UrlDecode(string $data): string
    {
        $remainder = strlen($data) % 4;
        if ($remainder > 0) {
            $data .= str_repeat('=', 4 - $remainder);
        }
        $decoded = base64_decode(strtr($data, '-_', '+/'), true);
        if ($decoded === false) {
            throw new HttpException(401, 'Invalid token encoding.', 'TOKEN_INVALID');
        }
        return $decoded;
    }

    /** @param array<string, mixed> $claims */
    public static function issueAccessToken(array $claims, ?int $ttlSeconds = null): string
    {
        $ttl = $ttlSeconds ?? Env::int('JWT_ACCESS_TTL_SECONDS', 1800);
        $now = time();

        $header = ['alg' => 'HS256', 'typ' => 'JWT'];
        $payload = array_merge($claims, [
            'iat' => $now,
            'exp' => $now + $ttl,
            'iss' => 'vr-travels-api',
        ]);

        $segments = [
            self::base64UrlEncode(json_encode($header, JSON_THROW_ON_ERROR)),
            self::base64UrlEncode(json_encode($payload, JSON_THROW_ON_ERROR)),
        ];
        $signingInput = implode('.', $segments);
        $signature = hash_hmac('sha256', $signingInput, self::secret(), true);
        $segments[] = self::base64UrlEncode($signature);

        return implode('.', $segments);
    }

    /** @return array<string, mixed> */
    public static function verify(string $token): array
    {
        $parts = explode('.', $token);
        if (count($parts) !== 3) {
            throw new HttpException(401, 'Malformed authentication token.', 'TOKEN_INVALID');
        }
        [$encodedHeader, $encodedPayload, $encodedSig] = $parts;
        $header = json_decode(self::base64UrlDecode($encodedHeader), true);
        if (!is_array($header) || ($header['alg'] ?? '') !== 'HS256') {
            throw new HttpException(401, 'Unsupported token algorithm.', 'TOKEN_INVALID');
        }

        $expectedSig = hash_hmac('sha256', "{$encodedHeader}.{$encodedPayload}", self::secret(), true);
        $actualSig = self::base64UrlDecode($encodedSig);
        if (!hash_equals($expectedSig, $actualSig)) {
            throw new HttpException(401, 'Invalid token signature.', 'TOKEN_INVALID');
        }

        $payload = json_decode(self::base64UrlDecode($encodedPayload), true);
        if (!is_array($payload)) {
            throw new HttpException(401, 'Invalid token payload.', 'TOKEN_INVALID');
        }

        $now = time();
        if (isset($payload['exp']) && $now >= (int) $payload['exp']) {
            throw new HttpException(401, 'Authentication token expired.', 'TOKEN_EXPIRED');
        }

        return $payload;
    }

    /**
     * Sign RS256 JWT (used for Google OAuth2 Service Account token exchange for FCM HTTP v1).
     *
     * @param array<string, mixed> $claims
     */
    public static function signRs256(array $claims, string $privateKeyPem): string
    {
        $header = ['alg' => 'RS256', 'typ' => 'JWT'];
        $segments = [
            self::base64UrlEncode(json_encode($header, JSON_THROW_ON_ERROR)),
            self::base64UrlEncode(json_encode($claims, JSON_THROW_ON_ERROR)),
        ];
        $signingInput = implode('.', $segments);
        $signature = '';
        $ok = openssl_sign($signingInput, $signature, $privateKeyPem, OPENSSL_ALGO_SHA256);
        if (!$ok) {
            throw new HttpException(500, 'Failed to sign Service Account JWT.', 'FCM_SIGN_ERROR');
        }
        $segments[] = self::base64UrlEncode($signature);
        return implode('.', $segments);
    }
}
