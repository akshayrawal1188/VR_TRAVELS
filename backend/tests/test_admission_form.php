<?php
declare(strict_types=1);

require_once dirname(__DIR__) . '/src/bootstrap.php';

use VRTravels\Config\AdmissionCatalog;
use VRTravels\Support\Currency;
use VRTravels\Support\JwtService;
use VRTravels\Support\PhoneNormalizer;

$passed = 0;
$failed = 0;

function assertEq(mixed $expected, mixed $actual, string $label): void
{
    global $passed, $failed;
    if ($expected === $actual) {
        $passed++;
        echo "PASS: {$label}\n";
    } else {
        $failed++;
        echo "FAIL: {$label}\n  Expected: " . var_export($expected, true) . "\n  Actual:   " . var_export($actual, true) . "\n";
    }
}

// 1. Verify all 19 canonical stops A–S
assertEq(19, count(AdmissionCatalog::STOPS), 'Exact 19 admission form stops configured');
foreach (AdmissionCatalog::STOPS as $code => $label) {
    assertEq($code, AdmissionCatalog::extractStopCode($label), "Stop {$label} -> {$code}");
}

// 2. Verify default trips & form URL helper
assertEq(['1', '2'], AdmissionCatalog::DEFAULT_TRIPS, 'Default trips 1 and 2 configured');
assertEq(true, str_ends_with(AdmissionCatalog::resolveFormUrl(), '/admission-form'), 'Form URL ends with /admission-form');

// 3. PhoneNormalizer & Currency
assertEq('9876543210', PhoneNormalizer::normalize('+91-98765 43210')['normalized'], 'Normalize +91 format');
assertEq('9876501234', PhoneNormalizer::normalize('09876501234')['normalized'], 'Normalize leading 0 format');
assertEq('Rupees One Thousand Five Hundred Only', Currency::inrWords(1500), 'INR words 1500');
assertEq('2026-27', Currency::financialYear('2026-12-25'), 'FY for Dec 2026 is 2026-27');
assertEq('2025-26', Currency::financialYear('2026-02-10'), 'FY for Feb 2026 is 2025-26');

// 4. JwtService roundtrip
putenv('JWT_SECRET=test_secret_key_that_is_longer_than_32_characters_for_unit_test');
$tok = JwtService::issueAccessToken(['sub' => 42, 'role' => 'STUDENT'], 60);
$decoded = JwtService::verify($tok);
assertEq(42, $decoded['sub'], 'JWT sub roundtrip');
assertEq('STUDENT', $decoded['role'], 'JWT role roundtrip');

echo "\nTotal: {$passed} passed, {$failed} failed.\n";
exit($failed > 0 ? 1 : 0);
