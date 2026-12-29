<?php
declare(strict_types=1);

// Cron worker: Run 1st of every month at 00:15 AM
// 15 0 1 * * php /path/to/backend/bin/generate_monthly_dues.php >> /path/to/backend/storage/logs/cron_dues.log 2>&1

if (PHP_SAPI !== 'cli') {
    exit(1);
}

require_once dirname(__DIR__) . '/src/bootstrap.php';

use VRTravels\Services\FeeService;

$month = $argv[1] ?? date('Y-m');
$service = new FeeService();
$res = $service->generateMonthlyDues($month);
echo '[' . date('c') . "] Dues for {$res['billing_month']} (due {$res['due_date']}): created={$res['created']}, skipped={$res['skipped']}" . PHP_EOL;
