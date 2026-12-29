<?php
declare(strict_types=1);

// Cron worker: Run every minute on server
// * * * * * php /path/to/backend/bin/process_notifications.php >> /path/to/backend/storage/logs/cron_notif.log 2>&1

if (PHP_SAPI !== 'cli') {
    exit(1);
}

require_once dirname(__DIR__) . '/src/bootstrap.php';

use VRTravels\Services\NotificationService;

$service = new NotificationService();
$res = $service->processQueue(50);
echo '[' . date('c') . '] Processed=' . $res['processed'] . ' Sent=' . $res['sent'] . ' Failed=' . $res['failed'] . PHP_EOL;
