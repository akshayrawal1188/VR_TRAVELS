<?php
declare(strict_types=1);

namespace VRTravels\Config;

/**
 * Canonical VR Travels admission form catalog (replaces the old external Google Form).
 * Preserves the exact 19 pickup stops (A–S) and default trip options (1, 2).
 */
final class AdmissionCatalog
{
    /**
     * Exact 19 pickup stops in order A–S.
     *
     * @var array<string, string>
     */
    public const STOPS = [
        'A' => 'A. RAGINI',
        'B' => 'B. APPLE PLAZA',
        'C' => 'C. AMBE GREEN (SAYONA)',
        'D' => 'D. MEERA MADHAV',
        'E' => 'E. VISION SCHOOL',
        'F' => 'F. I B SINGH (CHITRAKUT)',
        'G' => 'G. SHAVAN CHOKDI',
        'H' => 'H. PARASMANI CHOKDI',
        'I' => 'I. NIYAM CHOKDI',
        'J' => 'J. CANDDEL WOOD',
        'K' => 'K. GOLDEN POINT',
        'L' => 'L. LA PINOZ PIZZA',
        'M' => 'M. CITY CENTER',
        'N' => 'N. TULSI SOCEITY',
        'O' => 'O. MANSI HONDA',
        'P' => 'P. SARDAR PARK',
        'Q' => 'Q. GATTU CHOKDI',
        'R' => 'R. JOGES PARK (HAVELI)',
        'S' => 'S. AAMRAPALI',
    ];

    /** @var list<string> */
    public const DEFAULT_TRIPS = ['1', '2'];

    /**
     * Extract stop code (A–S) from e.g. "G. SHAVAN CHOKDI" or match known labels.
     */
    public static function extractStopCode(string $rawStop): ?string
    {
        $trimmed = trim(preg_replace('/[\x{00A0}\s]+/u', ' ', $rawStop) ?? $rawStop);
        if ($trimmed === '') {
            return null;
        }
        if (preg_match('/^([A-S])\.\s*/i', $trimmed, $m)) {
            return strtoupper($m[1]);
        }
        $upper = strtoupper($trimmed);
        foreach (self::STOPS as $code => $label) {
            if (strtoupper($label) === $upper) {
                return $code;
            }
        }
        return null;
    }

    /**
     * Resolves the shareable public admission form URL.
     * Priority: PUBLIC_FORM_URL in .env -> live request host -> APP_URL -> localhost fallback.
     * When $slug is provided (and not 'default'), appends '/{slug}'.
     */
    public static function resolveFormUrl(?string $slug = null): string
    {
        $cleanSlug = $slug !== null ? strtolower(trim($slug)) : '';
        $suffix = ($cleanSlug !== '' && $cleanSlug !== 'default') ? '/' . rawurlencode($cleanSlug) : '';

        $explicit = trim((string) Env::get('PUBLIC_FORM_URL', ''));
        if ($explicit !== '') {
            return rtrim($explicit, '/') . $suffix;
        }

        if (!empty($_SERVER['HTTP_HOST'])) {
            $https = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off')
                || (($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') === 'https');
            $scheme = $https ? 'https' : 'http';
            $host = (string) $_SERVER['HTTP_HOST'];
            $scriptDir = rtrim(str_replace('\\', '/', dirname($_SERVER['SCRIPT_NAME'] ?? '')), '/');
            if ($scriptDir === '/' || $scriptDir === '.') {
                $scriptDir = '';
            }
            return "{$scheme}://{$host}{$scriptDir}/admission-form{$suffix}";
        }

        $appUrl = rtrim((string) Env::get('APP_URL', 'http://localhost:8080'), '/');
        return "{$appUrl}/admission-form{$suffix}";
    }
}
