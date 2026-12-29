<?php
declare(strict_types=1);

namespace VRTravels\Support;

final class Validator
{
    public static function requireString(array $data, string $key, string $label, int $min = 1, int $max = 255): string
    {
        $val = trim((string) ($data[$key] ?? ''));
        $len = mb_strlen($val, 'UTF-8');
        if ($len < $min || $len > $max) {
            throw new HttpException(422, "{$label} must be between {$min} and {$max} characters.", 'VALIDATION_ERROR', ['field' => $key]);
        }
        return $val;
    }

    public static function optionalString(array $data, string $key, int $max = 1000): ?string
    {
        if (!array_key_exists($key, $data) || $data[$key] === null) {
            return null;
        }
        $val = trim((string) $data[$key]);
        if ($val === '') {
            return null;
        }
        if (mb_strlen($val, 'UTF-8') > $max) {
            throw new HttpException(422, "{$key} exceeds max length {$max}.", 'VALIDATION_ERROR', ['field' => $key]);
        }
        return $val;
    }

    public static function requirePositiveInt(array $data, string $key, string $label): int
    {
        $raw = $data[$key] ?? null;
        if (!is_numeric($raw) || (int) $raw <= 0) {
            throw new HttpException(422, "{$label} must be a positive integer.", 'VALIDATION_ERROR', ['field' => $key]);
        }
        return (int) $raw;
    }

    public static function requireAmount(array $data, string $key, string $label, bool $allowZero = false): float
    {
        $raw = $data[$key] ?? null;
        if (!is_numeric($raw)) {
            throw new HttpException(422, "{$label} must be a valid number.", 'VALIDATION_ERROR', ['field' => $key]);
        }
        $amount = round((float) $raw, 2);
        if ($allowZero ? $amount < 0 : $amount <= 0) {
            $cmp = $allowZero ? 'zero or greater' : 'greater than zero';
            throw new HttpException(422, "{$label} must be {$cmp}.", 'VALIDATION_ERROR', ['field' => $key]);
        }
        return $amount;
    }

    /** @param list<string> $allowed */
    public static function requireEnum(array $data, string $key, string $label, array $allowed): string
    {
        $val = strtoupper(trim((string) ($data[$key] ?? '')));
        if (!in_array($val, $allowed, true)) {
            throw new HttpException(422, "{$label} must be one of: " . implode(', ', $allowed) . '.', 'VALIDATION_ERROR', ['field' => $key]);
        }
        return $val;
    }

    public static function requireDate(array $data, string $key, string $label): string
    {
        $val = trim((string) ($data[$key] ?? ''));
        $dt = \DateTimeImmutable::createFromFormat('Y-m-d', $val);
        if (!$dt || $dt->format('Y-m-d') !== $val) {
            throw new HttpException(422, "{$label} must be a valid date (YYYY-MM-DD).", 'VALIDATION_ERROR', ['field' => $key]);
        }
        return $val;
    }

    public static function normalizeMonth(string $input): string
    {
        $input = trim($input);
        if (preg_match('/^\d{4}-\d{2}$/', $input)) {
            $input .= '-01';
        }
        $dt = \DateTimeImmutable::createFromFormat('Y-m-d', $input);
        if (!$dt) {
            throw new HttpException(422, 'Billing month must be YYYY-MM or YYYY-MM-DD.', 'VALIDATION_ERROR', ['field' => 'billing_month']);
        }
        return $dt->format('Y-m-01');
    }
}
