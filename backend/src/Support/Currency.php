<?php
declare(strict_types=1);

namespace VRTravels\Support;

/**
 * Converts INR amounts into readable English words (Indian numbering system: Thousand, Lakh, Crore).
 */
final class Currency
{
    private const ONES = [
        0 => '', 1 => 'One', 2 => 'Two', 3 => 'Three', 4 => 'Four', 5 => 'Five',
        6 => 'Six', 7 => 'Seven', 8 => 'Eight', 9 => 'Nine', 10 => 'Ten',
        11 => 'Eleven', 12 => 'Twelve', 13 => 'Thirteen', 14 => 'Fourteen', 15 => 'Fifteen',
        16 => 'Sixteen', 17 => 'Seventeen', 18 => 'Eighteen', 19 => 'Nineteen',
    ];

    private const TENS = [
        2 => 'Twenty', 3 => 'Thirty', 4 => 'Forty', 5 => 'Fifty',
        6 => 'Sixty', 7 => 'Seventy', 8 => 'Eighty', 9 => 'Ninety',
    ];

    public static function inrWords(float $amount): string
    {
        $rounded = round(abs($amount), 2);
        $rupees = (int) floor($rounded);
        $paise = (int) round(($rounded - $rupees) * 100);

        $words = $rupees === 0 ? 'Zero' : self::convertIndianInt($rupees);
        $result = "Rupees {$words}";
        if ($paise > 0) {
            $result .= ' and ' . self::convertIndianInt($paise) . ' Paise';
        }
        return trim($result) . ' Only';
    }

    private static function convertIndianInt(int $num): string
    {
        if ($num < 20) {
            return self::ONES[$num];
        }
        if ($num < 100) {
            return trim(self::TENS[intdiv($num, 10)] . ' ' . self::ONES[$num % 10]);
        }
        if ($num < 1000) {
            $rem = $num % 100;
            return trim(self::ONES[intdiv($num, 100)] . ' Hundred' . ($rem > 0 ? ' ' . self::convertIndianInt($rem) : ''));
        }
        if ($num < 100000) {
            $rem = $num % 1000;
            return trim(self::convertIndianInt(intdiv($num, 1000)) . ' Thousand' . ($rem > 0 ? ' ' . self::convertIndianInt($rem) : ''));
        }
        if ($num < 10000000) {
            $rem = $num % 100000;
            return trim(self::convertIndianInt(intdiv($num, 100000)) . ' Lakh' . ($rem > 0 ? ' ' . self::convertIndianInt($rem) : ''));
        }
        $rem = $num % 10000000;
        return trim(self::convertIndianInt(intdiv($num, 10000000)) . ' Crore' . ($rem > 0 ? ' ' . self::convertIndianInt($rem) : ''));
    }

    public static function financialYear(string $dateYmd): string
    {
        $ts = strtotime($dateYmd) ?: time();
        $year = (int) date('Y', $ts);
        $month = (int) date('n', $ts);
        if ($month >= 4) {
            return sprintf('%d-%02d', $year, ($year + 1) % 100);
        }
        return sprintf('%d-%02d', $year - 1, $year % 100);
    }

    public static function uuidV4(): string
    {
        $bytes = random_bytes(16);
        $bytes[6] = chr((ord($bytes[6]) & 0x0f) | 0x40);
        $bytes[8] = chr((ord($bytes[8]) & 0x3f) | 0x80);
        return vsprintf('%s%s-%s-%s-%s-%s%s%s', str_split(bin2hex($bytes), 4));
    }
}
