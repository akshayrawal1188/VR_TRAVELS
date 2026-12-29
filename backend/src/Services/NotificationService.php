<?php
declare(strict_types=1);

namespace VRTravels\Services;

use VRTravels\Config\Database;

final class NotificationService
{
    public function __construct(
        private readonly FcmService $fcm = new FcmService()
    ) {}

    /**
     * Persists an in-app notification row and optionally pushes immediately via FCM HTTP v1 or enqueues a job.
     *
     * @param array<string, mixed> $data
     * @return array{id: int, push_status: string, no_token: bool}
     */
    public function createNotification(
        int $userId,
        string $type,
        string $title,
        string $body,
        array $data = [],
        ?int $createdBy = null,
        ?int $reminderLogId = null,
        bool $sendPushNow = true,
        bool $enqueueIfDeferred = false
    ): array {
        $pdo = Database::connection();
        $stmt = $pdo->prepare(
            "INSERT INTO notifications (user_id, reminder_log_id, type, title, body, data_json, is_read, push_status, created_by)
             VALUES (?, ?, ?, ?, ?, ?, 0, 'PENDING', ?)"
        );
        $stmt->execute([
            $userId,
            $reminderLogId,
            $type,
            mb_substr($title, 0, 180),
            $body,
            $data !== [] ? json_encode($data, JSON_UNESCAPED_UNICODE) : null,
            $createdBy,
        ]);
        $notifId = (int) $pdo->lastInsertId();

        if ($sendPushNow) {
            $res = $this->fcm->sendToUser($userId, $title, $body, array_merge($data, [
                'notification_id' => $notifId,
                'type'            => $type,
            ]));
            $pdo->prepare('UPDATE notifications SET push_status = ?, push_error = ? WHERE id = ?')
                ->execute([$res['status'], $res['error'], $notifId]);
            return ['id' => $notifId, 'push_status' => $res['status'], 'no_token' => $res['no_token']];
        }

        if ($enqueueIfDeferred) {
            $pdo->prepare(
                "INSERT INTO notification_jobs (notification_id, status, attempts, next_run_at)
                 VALUES (?, 'PENDING', 0, NOW())"
            )->execute([$notifId]);
        } else {
            $pdo->prepare("UPDATE notifications SET push_status = 'SKIPPED' WHERE id = ?")->execute([$notifId]);
        }

        return ['id' => $notifId, 'push_status' => $enqueueIfDeferred ? 'PENDING' : 'SKIPPED', 'no_token' => false];
    }

    /**
     * Inserts multiple notification rows first, then dispatches all FCM pushes in one parallel batch.
     * Prevents request timeouts and duplicate bursts on bulk Announcements & Fee Reminders.
     *
     * @param list<array{
     *   user_id: int,
     *   type: string,
     *   title: string,
     *   body: string,
     *   data?: array<string, mixed>,
     *   created_by?: ?int,
     *   reminder_log_id?: ?int
     * }> $specs
     * @return array{sent: int, failed: int, no_token: int}
     */
    public function sendBatchNotifications(array $specs, bool $sendPushNow = true, bool $enqueueIfDeferred = false): array
    {
        if ($specs === []) {
            return ['sent' => 0, 'failed' => 0, 'no_token' => 0];
        }

        $pdo = Database::connection();
        $ins = $pdo->prepare(
            "INSERT INTO notifications (user_id, reminder_log_id, type, title, body, data_json, is_read, push_status, created_by)
             VALUES (?, ?, ?, ?, ?, ?, 0, 'PENDING', ?)"
        );

        $batchItems = [];
        foreach ($specs as $spec) {
            $data = $spec['data'] ?? [];
            $ins->execute([
                (int) $spec['user_id'],
                $spec['reminder_log_id'] ?? null,
                (string) $spec['type'],
                mb_substr((string) $spec['title'], 0, 180),
                (string) $spec['body'],
                $data !== [] ? json_encode($data, JSON_UNESCAPED_UNICODE) : null,
                $spec['created_by'] ?? null,
            ]);
            $notifId = (int) $pdo->lastInsertId();

            $batchItems[] = [
                'key'     => (string) $notifId,
                'notif_id' => $notifId,
                'user_id' => (int) $spec['user_id'],
                'title'   => (string) $spec['title'],
                'body'    => (string) $spec['body'],
                'data'    => array_merge($data, [
                    'notification_id' => $notifId,
                    'type'            => (string) $spec['type'],
                ]),
            ];
        }

        if (!$sendPushNow) {
            if ($enqueueIfDeferred) {
                $jobIns = $pdo->prepare(
                    "INSERT INTO notification_jobs (notification_id, status, attempts, next_run_at)
                     VALUES (?, 'PENDING', 0, NOW())"
                );
                foreach ($batchItems as $bi) {
                    $jobIns->execute([$bi['notif_id']]);
                }
            } else {
                $ids = array_map(static fn(array $bi): int => $bi['notif_id'], $batchItems);
                $ph = implode(',', array_fill(0, count($ids), '?'));
                $pdo->prepare("UPDATE notifications SET push_status = 'SKIPPED' WHERE id IN ({$ph})")->execute($ids);
            }
            return ['sent' => 0, 'failed' => 0, 'no_token' => 0];
        }

        $pushResults = $this->fcm->sendBatch($batchItems);
        $upd = $pdo->prepare('UPDATE notifications SET push_status = ?, push_error = ? WHERE id = ?');

        $sent = 0;
        $failed = 0;
        $noToken = 0;
        foreach ($batchItems as $bi) {
            $res = $pushResults[$bi['key']] ?? ['status' => 'SKIPPED', 'no_token' => true, 'error' => 'No result'];
            $upd->execute([$res['status'], $res['error'], $bi['notif_id']]);
            if ($res['no_token']) {
                $noToken++;
            } elseif ($res['status'] === 'SENT') {
                $sent++;
            } elseif ($res['status'] === 'FAILED') {
                $failed++;
            }
        }

        return ['sent' => $sent, 'failed' => $failed, 'no_token' => $noToken];
    }

    /** @param array<string, mixed> $data */
    public function notifyAdmins(string $type, string $title, string $body, array $data = []): void
    {
        $admins = Database::connection()
            ->query("SELECT id FROM users WHERE role = 'ADMIN' AND is_active = 1")
            ->fetchAll();

        if ($admins === []) {
            return;
        }

        $specs = [];
        foreach ($admins as $a) {
            $specs[] = [
                'user_id' => (int) $a['id'],
                'type'    => $type,
                'title'   => $title,
                'body'    => $body,
                'data'    => $data,
            ];
        }
        $this->sendBatchNotifications($specs, true, false);
    }

    /** @return array{items: list<array<string, mixed>>, unread_count: int} */
    public function listForUser(int $userId, int $limit = 50, int $offset = 0): array
    {
        $pdo = Database::connection();
        $stmt = $pdo->prepare(
            'SELECT id, type, title, body, data_json, is_read, read_at, push_status, created_at
             FROM notifications
             WHERE user_id = ?
             ORDER BY created_at DESC, id DESC
             LIMIT ? OFFSET ?'
        );
        $stmt->bindValue(1, $userId, \PDO::PARAM_INT);
        $stmt->bindValue(2, $limit, \PDO::PARAM_INT);
        $stmt->bindValue(3, $offset, \PDO::PARAM_INT);
        $stmt->execute();

        $items = [];
        foreach ($stmt->fetchAll() as $row) {
            $items[] = [
                'id'          => (int) $row['id'],
                'type'        => (string) $row['type'],
                'title'       => (string) $row['title'],
                'body'        => (string) $row['body'],
                'data'        => $row['data_json'] ? json_decode((string) $row['data_json'], true) : null,
                'is_read'     => (bool) $row['is_read'],
                'read_at'     => $row['read_at'],
                'push_status' => (string) $row['push_status'],
                'created_at'  => (string) $row['created_at'],
            ];
        }

        return ['items' => $items, 'unread_count' => $this->unreadCount($userId)];
    }

    public function unreadCount(int $userId): int
    {
        $stmt = Database::connection()->prepare(
            'SELECT COUNT(*) FROM notifications WHERE user_id = ? AND is_read = 0'
        );
        $stmt->execute([$userId]);
        return (int) $stmt->fetchColumn();
    }

    public function markRead(int $userId, int $notificationId): void
    {
        Database::connection()
            ->prepare('UPDATE notifications SET is_read = 1, read_at = NOW() WHERE id = ? AND user_id = ?')
            ->execute([$notificationId, $userId]);
    }

    public function markAllRead(int $userId): void
    {
        Database::connection()
            ->prepare('UPDATE notifications SET is_read = 1, read_at = NOW() WHERE user_id = ? AND is_read = 0')
            ->execute([$userId]);
    }

    /**
     * Processes queued FCM notification jobs (run from cron: bin/process_notifications.php).
     *
     * @return array{processed: int, sent: int, failed: int}
     */
    public function processQueue(int $batchSize = 50): array
    {
        $pdo = Database::connection();
        $stmt = $pdo->prepare(
            "SELECT j.id AS job_id, j.attempts, n.id AS notif_id, n.user_id, n.type, n.title, n.body, n.data_json
             FROM notification_jobs j
             INNER JOIN notifications n ON n.id = j.notification_id
             WHERE j.status = 'PENDING' AND j.next_run_at <= NOW()
             ORDER BY j.id ASC
             LIMIT ?"
        );
        $stmt->bindValue(1, $batchSize, \PDO::PARAM_INT);
        $stmt->execute();
        $jobs = $stmt->fetchAll();

        $processed = 0;
        $sent = 0;
        $failed = 0;

        foreach ($jobs as $job) {
            $processed++;
            $jobId = (int) $job['job_id'];
            $notifId = (int) $job['notif_id'];
            $attempts = (int) $job['attempts'] + 1;

            $pdo->prepare("UPDATE notification_jobs SET status = 'PROCESSING', attempts = ? WHERE id = ?")
                ->execute([$attempts, $jobId]);

            $data = $job['data_json'] ? (json_decode((string) $job['data_json'], true) ?: []) : [];
            $res = $this->fcm->sendToUser(
                (int) $job['user_id'],
                (string) $job['title'],
                (string) $job['body'],
                array_merge($data, ['notification_id' => $notifId, 'type' => $job['type']])
            );

            $pdo->prepare('UPDATE notifications SET push_status = ?, push_error = ? WHERE id = ?')
                ->execute([$res['status'], $res['error'], $notifId]);

            if ($res['status'] === 'SENT' || $res['status'] === 'SKIPPED') {
                $pdo->prepare("UPDATE notification_jobs SET status = 'DONE', last_error = ? WHERE id = ?")
                    ->execute([$res['error'], $jobId]);
                if ($res['status'] === 'SENT') {
                    $sent++;
                }
            } else {
                $nextStatus = $attempts >= 3 ? 'FAILED' : 'PENDING';
                $pdo->prepare(
                    "UPDATE notification_jobs SET status = ?, last_error = ?, next_run_at = DATE_ADD(NOW(), INTERVAL ? MINUTE) WHERE id = ?"
                )->execute([$nextStatus, $res['error'], $attempts * 5, $jobId]);
                $failed++;
            }
        }

        return ['processed' => $processed, 'sent' => $sent, 'failed' => $failed];
    }
}
