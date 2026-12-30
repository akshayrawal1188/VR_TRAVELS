<?php
declare(strict_types=1);

namespace VRTravels\Services;

use VRTravels\Config\Database;
use VRTravels\Config\Env;
use VRTravels\Support\JwtService;

/**
 * Firebase Cloud Messaging HTTP v1 API client using pure PHP OpenSSL + cURL (with parallel curl_multi).
 * Features:
 *  - On-disk OAuth2 access token caching (~55 min TTL) so sends never block re-authenticating
 *  - Forced IPv4 + strict connect/total timeouts to avoid slow IPv6 fallbacks on shared hosting
 *  - Parallel curl_multi batch delivery so bulk Fee Reminders & Announcements finish in ~1 second
 *  - Instant APNs priority (apns-priority: 10) for iOS + HIGH priority for Android
 */
final class FcmService
{
    private ?string $cachedAccessToken = null;
    private int $tokenExpiresAt = 0;

    public function isConfigured(): bool
    {
        $projectId = trim((string) Env::get('FIREBASE_PROJECT_ID', ''));
        $saPath = $this->serviceAccountPath();
        return $projectId !== '' && $projectId !== 'your-firebase-project-id' && is_file($saPath);
    }

    private function serviceAccountPath(): string
    {
        $configured = (string) Env::get('FIREBASE_SERVICE_ACCOUNT_PATH', 'storage/secrets/firebase-service-account.json');
        $resolved = (str_starts_with($configured, '/') || preg_match('/^[A-Za-z]:[\\\\\/]/', $configured))
            ? $configured
            : Env::basePath($configured);

        // Prefer a PHP-protected sibling (.php) so Hostinger's static layer cannot expose the key publicly.
        if (!str_ends_with(strtolower($resolved), '.php')) {
            $phpSibling = preg_replace('/\.json$/i', '.php', $resolved);
            if (is_string($phpSibling) && is_file($phpSibling)) {
                return $phpSibling;
            }
        }
        return $resolved;
    }

    private function tokenCachePath(): string
    {
        return Env::basePath('storage/logs/.fcm_oauth_cache.php');
    }

    /** @return array<string, mixed>|null */
    private function loadServiceAccount(string $path): ?array
    {
        if (!is_file($path)) {
            return null;
        }
        if (str_ends_with(strtolower($path), '.php')) {
            $loaded = require $path;
            return is_array($loaded) ? $loaded : null;
        }
        $raw = @file_get_contents($path);
        $decoded = is_string($raw) ? json_decode($raw, true) : null;
        return is_array($decoded) ? $decoded : null;
    }

    /**
     * Send push notification to all active device tokens belonging to a single user.
     *
     * @param array<string, mixed> $data
     * @return array{status: string, sent: int, failed: int, no_token: bool, error: ?string}
     */
    public function sendToUser(int $userId, string $title, string $body, array $data = []): array
    {
        $res = $this->sendBatch([
            [
                'key'     => (string) $userId,
                'user_id' => $userId,
                'title'   => $title,
                'body'    => $body,
                'data'    => $data,
            ],
        ]);
        return $res[(string) $userId];
    }

    /**
     * Dispatches push notifications for many users in parallel using curl_multi.
     * Automatically prunes UNREGISTERED / invalid tokens.
     *
     * @param list<array{key: string, user_id: int, title: string, body: string, data: array<string, mixed>}> $items
     * @return array<string, array{status: string, sent: int, failed: int, no_token: bool, error: ?string}>
     */
    public function sendBatch(array $items): array
    {
        $results = [];
        foreach ($items as $item) {
            $results[$item['key']] = [
                'status'   => 'SKIPPED',
                'sent'     => 0,
                'failed'   => 0,
                'no_token' => false,
                'error'    => null,
            ];
        }
        if ($items === []) {
            return $results;
        }

        $pdo = Database::connection();
        $userIds = array_values(array_unique(array_map(static fn(array $i): int => (int) $i['user_id'], $items)));
        $placeholders = implode(',', array_fill(0, count($userIds), '?'));
        $stmt = $pdo->prepare(
            "SELECT id, user_id, fcm_token FROM user_fcm_tokens WHERE user_id IN ({$placeholders}) AND is_active = 1"
        );
        $stmt->execute($userIds);

        $tokensByUser = [];
        foreach ($stmt->fetchAll() as $tok) {
            $tokensByUser[(int) $tok['user_id']][] = [
                'id'        => (int) $tok['id'],
                'fcm_token' => (string) $tok['fcm_token'],
            ];
        }

        $configured = $this->isConfigured();
        $dispatchJobs = [];

        foreach ($items as $item) {
            $key = $item['key'];
            $tokens = $tokensByUser[(int) $item['user_id']] ?? [];
            if ($tokens === []) {
                $results[$key] = [
                    'status'   => 'SKIPPED',
                    'sent'     => 0,
                    'failed'   => 0,
                    'no_token' => true,
                    'error'    => 'No active FCM token',
                ];
                continue;
            }
            if (!$configured) {
                $results[$key] = [
                    'status'   => 'SKIPPED',
                    'sent'     => 0,
                    'failed'   => 0,
                    'no_token' => false,
                    'error'    => 'Firebase Service Account not configured',
                ];
                continue;
            }

            $stringData = [];
            foreach ($item['data'] as $k => $v) {
                $stringData[(string) $k] = is_scalar($v) ? (string) $v : json_encode($v, JSON_UNESCAPED_UNICODE);
            }
            foreach ($tokens as $tok) {
                $dispatchJobs[] = [
                    'key'       => $key,
                    'token_id'  => $tok['id'],
                    'fcm_token' => $tok['fcm_token'],
                    'title'     => (string) $item['title'],
                    'body'      => (string) $item['body'],
                    'data'      => $stringData,
                ];
            }
        }

        if ($dispatchJobs === []) {
            return $results;
        }

        try {
            $accessToken = $this->fetchAccessToken();
        } catch (\Throwable $e) {
            $errMsg = substr($e->getMessage(), 0, 240);
            foreach ($dispatchJobs as $job) {
                $k = $job['key'];
                $results[$k]['failed']++;
                $results[$k]['error'] = $errMsg;
                $results[$k]['status'] = 'FAILED';
            }
            return $results;
        }

        $projectId = trim((string) Env::get('FIREBASE_PROJECT_ID', ''));
        $url = "https://fcm.googleapis.com/v1/projects/{$projectId}/messages:send";
        $headers = [
            'Authorization: Bearer ' . $accessToken,
            'Content-Type: application/json',
        ];

        // Dispatch in parallel chunks of 25 via curl_multi
        $invalidTokenIds = [];
        foreach (array_chunk($dispatchJobs, 25) as $chunk) {
            $mh = curl_multi_init();
            $handles = [];

            foreach ($chunk as $idx => $job) {
                $notifKey = isset($job['data']['notification_id']) && $job['data']['notification_id'] !== ''
                    ? 'vrt_' . $job['data']['notification_id']
                    : null;

                $androidNotif = [
                    'channel_id'            => 'vr_travels_alerts',
                    'sound'                 => 'default',
                    'default_sound'         => true,
                    'notification_priority' => 'PRIORITY_MAX',
                    'visibility'            => 'PUBLIC',
                ];
                $apnsHeaders = [
                    'apns-push-type' => 'alert',
                    'apns-priority'  => '10',
                ];
                if ($notifKey !== null) {
                    $androidNotif['tag'] = $notifKey;
                    $apnsHeaders['apns-collapse-id'] = $notifKey;
                }

                $payload = [
                    'message' => [
                        'token'        => $job['fcm_token'],
                        'notification' => [
                            'title' => $job['title'],
                            'body'  => $job['body'],
                        ],
                        'data'    => $job['data'],
                        'android' => [
                            'priority'     => 'HIGH',
                            'ttl'          => '86400s',
                            'notification' => $androidNotif,
                        ],
                        'apns' => [
                            'headers' => $apnsHeaders,
                            'payload' => [
                                'aps' => [
                                    'sound'             => 'default',
                                    'content-available' => 1,
                                ],
                            ],
                        ],
                    ],
                ];

                $ch = curl_init($url);
                curl_setopt_array($ch, [
                    CURLOPT_POST           => true,
                    CURLOPT_RETURNTRANSFER => true,
                    CURLOPT_IPRESOLVE      => CURL_IPRESOLVE_V4,
                    CURLOPT_CONNECTTIMEOUT => 5,
                    CURLOPT_TIMEOUT        => 8,
                    CURLOPT_HTTPHEADER     => $headers,
                    CURLOPT_POSTFIELDS     => json_encode($payload, JSON_UNESCAPED_UNICODE),
                ]);
                curl_multi_add_handle($mh, $ch);
                $handles[$idx] = ['ch' => $ch, 'job' => $job];
            }

            $running = 0;
            do {
                $mrc = curl_multi_exec($mh, $running);
                if ($running > 0 && $mrc === CURLM_OK) {
                    if (curl_multi_select($mh, 0.5) === -1) {
                        usleep(10000);
                    }
                }
            } while ($running > 0 && $mrc === CURLM_OK);

            foreach ($handles as $entry) {
                $ch = $entry['ch'];
                $job = $entry['job'];
                $k = $job['key'];

                $resp = curl_multi_getcontent($ch);
                $httpCode = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
                $curlErr = curl_error($ch);

                curl_multi_remove_handle($mh, $ch);
                curl_close($ch);

                if ($resp === false || $resp === '') {
                    $results[$k]['failed']++;
                    $results[$k]['error'] = substr($curlErr !== '' ? "cURL error: {$curlErr}" : "Empty FCM response (HTTP {$httpCode})", 0, 240);
                } elseif ($httpCode >= 200 && $httpCode < 300) {
                    $results[$k]['sent']++;
                } else {
                    $decoded = json_decode((string) $resp, true);
                    $errMsg = (string) ($decoded['error']['message'] ?? "HTTP {$httpCode}");
                    $results[$k]['failed']++;
                    $results[$k]['error'] = substr($errMsg, 0, 240);
                    $unregistered = str_contains($errMsg, 'UNREGISTERED')
                        || str_contains((string) $resp, 'UNREGISTERED')
                        || str_contains($errMsg, 'SENDER_ID_MISMATCH')
                        || str_contains($errMsg, 'not a valid FCM registration token')
                        || $httpCode === 404;
                    if ($unregistered) {
                        $invalidTokenIds[] = $job['token_id'];
                    }
                }
            }

            curl_multi_close($mh);
        }

        if ($invalidTokenIds !== []) {
            $invalidTokenIds = array_values(array_unique($invalidTokenIds));
            $ph = implode(',', array_fill(0, count($invalidTokenIds), '?'));
            $pdo->prepare("UPDATE user_fcm_tokens SET is_active = 0 WHERE id IN ({$ph})")->execute($invalidTokenIds);
        }

        foreach ($results as $k => $r) {
            if ($r['no_token'] || ($r['sent'] === 0 && $r['failed'] === 0)) {
                continue;
            }
            $results[$k]['status'] = $r['sent'] > 0 ? 'SENT' : 'FAILED';
        }

        return $results;
    }

    private function fetchAccessToken(): string
    {
        $now = time();

        // 1. In-memory cache
        if ($this->cachedAccessToken !== null && $now < ($this->tokenExpiresAt - 120)) {
            return $this->cachedAccessToken;
        }

        // 2. Persistent disk cache (reused across PHP requests for ~55 minutes; PHP-guarded so HTTP access returns 403)
        $saPath = $this->serviceAccountPath();
        $saMtime = @filemtime($saPath) ?: 0;
        $cacheFile = $this->tokenCachePath();
        if (is_file($cacheFile) && (@filemtime($cacheFile) ?: 0) >= $saMtime) {
            $cachedRaw = @file_get_contents($cacheFile);
            if (is_string($cachedRaw)) {
                $nlPos = strpos($cachedRaw, "\n");
                $jsonPart = $nlPos !== false ? substr($cachedRaw, $nlPos + 1) : '';
                $cached = json_decode($jsonPart, true);
                if (is_array($cached) && !empty($cached['access_token']) && (int) ($cached['expires_at'] ?? 0) > ($now + 120)) {
                    $this->cachedAccessToken = (string) $cached['access_token'];
                    $this->tokenExpiresAt = (int) $cached['expires_at'];
                    return $this->cachedAccessToken;
                }
            }
        }

        $sa = $this->loadServiceAccount($saPath);
        if (!is_array($sa) || empty($sa['client_email']) || empty($sa['private_key'])) {
            throw new \RuntimeException('Invalid Firebase Service Account credentials.');
        }

        $jwt = JwtService::signRs256([
            'iss'   => $sa['client_email'],
            'scope' => 'https://www.googleapis.com/auth/firebase.messaging',
            'aud'   => 'https://oauth2.googleapis.com/token',
            'iat'   => $now,
            'exp'   => $now + 3600,
        ], (string) $sa['private_key']);

        $ch = curl_init('https://oauth2.googleapis.com/token');
        curl_setopt_array($ch, [
            CURLOPT_POST           => true,
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_IPRESOLVE      => CURL_IPRESOLVE_V4,
            CURLOPT_CONNECTTIMEOUT => 5,
            CURLOPT_TIMEOUT        => 8,
            CURLOPT_HTTPHEADER     => ['Content-Type: application/x-www-form-urlencoded'],
            CURLOPT_POSTFIELDS     => http_build_query([
                'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer',
                'assertion'  => $jwt,
            ]),
        ]);
        $resp = curl_exec($ch);
        $httpCode = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $curlErr = curl_error($ch);
        curl_close($ch);

        $decoded = is_string($resp) ? json_decode($resp, true) : null;
        if ($resp === false || $httpCode !== 200 || !is_array($decoded) || empty($decoded['access_token'])) {
            $detail = $curlErr !== '' ? $curlErr : "HTTP {$httpCode}";
            throw new \RuntimeException("Failed to fetch Google OAuth2 access token ({$detail}).");
        }

        $this->cachedAccessToken = (string) $decoded['access_token'];
        $this->tokenExpiresAt = $now + (int) ($decoded['expires_in'] ?? 3600);

        $dir = dirname($cacheFile);
        if (is_dir($dir) && is_writable($dir)) {
            $guard = "<?php http_response_code(403); exit; ?>\n";
            $payload = json_encode([
                'access_token' => $this->cachedAccessToken,
                'expires_at'   => $this->tokenExpiresAt,
            ]);
            $tmp = $cacheFile . '.' . bin2hex(random_bytes(4)) . '.tmp';
            if ($payload !== false && @file_put_contents($tmp, $guard . $payload) !== false) {
                @chmod($tmp, 0600);
                @rename($tmp, $cacheFile);
            }
        }

        return $this->cachedAccessToken;
    }
}
