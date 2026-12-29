<?php
declare(strict_types=1);

namespace VRTravels\Support;

final class Request
{
    /** @var array<string, string> */
    private array $headers = [];
    /** @var array<string, mixed> */
    private array $jsonBody = [];
    private string $rawBody = '';
    /** @var array<string, string> */
    public array $params = [];
    /** @var array<string, mixed>|null */
    public ?array $auth = null;
    /** @var array<string, mixed>|null */
    public ?array $student = null;

    public function __construct(
        public readonly string $method,
        public readonly string $path,
        public readonly array $query
    ) {
        $this->headers = $this->collectHeaders();
        $this->rawBody = file_get_contents('php://input') ?: '';
        $contentType = $this->header('content-type') ?? '';
        if ($this->rawBody !== '' && str_contains(strtolower($contentType), 'application/json')) {
            $decoded = json_decode($this->rawBody, true);
            if (is_array($decoded)) {
                $this->jsonBody = $decoded;
            }
        }
    }

    public static function capture(): self
    {
        $method = strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET');
        $uri = $_SERVER['REQUEST_URI'] ?? '/';
        $path = parse_url($uri, PHP_URL_PATH) ?: '/';

        // Strip base subdirectory if hosted under e.g. /vr-travels/backend/public
        $scriptDir = rtrim(str_replace('\\', '/', dirname($_SERVER['SCRIPT_NAME'] ?? '')), '/');
        if ($scriptDir !== '' && $scriptDir !== '/' && str_starts_with($path, $scriptDir)) {
            $path = substr($path, strlen($scriptDir));
        }
        $path = '/' . trim($path, '/');

        return new self($method, $path, $_GET);
    }

    /** @return array<string, string> */
    private function collectHeaders(): array
    {
        $result = [];
        if (function_exists('getallheaders')) {
            foreach (getallheaders() as $k => $v) {
                $result[strtolower((string) $k)] = (string) $v;
            }
        } else {
            foreach ($_SERVER as $k => $v) {
                if (str_starts_with($k, 'HTTP_')) {
                    $name = strtolower(str_replace('_', '-', substr($k, 5)));
                    $result[$name] = (string) $v;
                }
            }
        }
        if (isset($_SERVER['CONTENT_TYPE']) && !isset($result['content-type'])) {
            $result['content-type'] = (string) $_SERVER['CONTENT_TYPE'];
        }
        if (isset($_SERVER['HTTP_AUTHORIZATION']) && !isset($result['authorization'])) {
            $result['authorization'] = (string) $_SERVER['HTTP_AUTHORIZATION'];
        }
        return $result;
    }

    public function header(string $name, ?string $default = null): ?string
    {
        return $this->headers[strtolower($name)] ?? $default;
    }

    public function rawBody(): string
    {
        return $this->rawBody;
    }

    /** @return array<string, mixed> */
    public function json(): array
    {
        return $this->jsonBody;
    }

    public function input(string $key, mixed $default = null): mixed
    {
        if (array_key_exists($key, $this->jsonBody)) {
            return $this->jsonBody[$key];
        }
        if (array_key_exists($key, $_POST)) {
            return $_POST[$key];
        }
        return $default;
    }

    public function queryParam(string $key, ?string $default = null): ?string
    {
        $val = $this->query[$key] ?? null;
        if ($val === null || is_array($val)) {
            return $default;
        }
        $trimmed = trim((string) $val);
        return $trimmed === '' ? $default : $trimmed;
    }

    public function bearerToken(): ?string
    {
        $auth = $this->header('authorization');
        if ($auth && preg_match('/^Bearer\s+(.+)$/i', trim($auth), $m)) {
            return trim($m[1]);
        }
        return null;
    }

    public function idempotencyKey(): ?string
    {
        $key = trim((string) ($this->header('idempotency-key') ?? ''));
        return $key === '' ? null : substr($key, 0, 100);
    }

    public function clientIp(): string
    {
        return substr((string) ($_SERVER['REMOTE_ADDR'] ?? '0.0.0.0'), 0, 45);
    }
}
