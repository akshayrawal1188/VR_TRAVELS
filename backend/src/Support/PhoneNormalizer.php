<?php
declare(strict_types=1);

namespace VRTravels\Support;

final class PhoneNormalizer
{
    /**
     * Normalizes Indian mobile numbers (+91, spaces, hyphens, leading 0) to 10 digits when valid.
     * Returns ['raw' => string, 'normalized' => ?string, 'valid' => bool].
     *
     * @return array{raw: string, normalized: ?string, valid: bool}
     */
    public static function normalize(string $input): array
    {
        $raw = trim($input);
        $digits = preg_replace('/\D+/', '', $raw) ?? '';

        if (strlen($digits) === 12 && str_starts_with($digits, '91')) {
            $digits = substr($digits, 2);
        } elseif (strlen($digits) === 11 && str_starts_with($digits, '0')) {
            $digits = substr($digits, 1);
        } elseif (strlen($digits) === 13 && str_starts_with($digits, '091')) {
            $digits = substr($digits, 3);
        }

        $isValid = (bool) preg_match('/^[6-9]\d{9}$/', $digits);
        if (!$isValid && strlen($digits) === 10) {
            // Accept 10-digit numbers for login compatibility even if non-standard prefix
            $isValid = true;
        }

        return [
            'raw'        => $raw,
            'normalized' => strlen($digits) >= 10 && strlen($digits) <= 15 ? $digits : null,
            'valid'      => strlen($digits) === 10,
        ];
    }

    public static function requireTenDigits(string $input, string $fieldLabel = 'Phone number'): string
    {
        $res = self::normalize($input);
        if (!$res['valid'] || $res['normalized'] === null) {
            throw new HttpException(422, "{$fieldLabel} must be a valid 10-digit mobile number.", 'VALIDATION_ERROR', ['field' => $fieldLabel]);
        }
        return $res['normalized'];
    }
}
