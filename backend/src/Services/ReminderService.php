<?php
declare(strict_types=1);

namespace VRTravels\Services;

use VRTravels\Config\Database;
use VRTravels\Config\Env;
use VRTravels\Support\Currency;
use VRTravels\Support\HttpException;
use VRTravels\Support\Validator;

final class ReminderService
{
    public function __construct(
        private readonly NotificationService $notifications = new NotificationService()
    ) {}

    /**
     * Lists ALL APPROVED students with fee due/paid/pending info, last payment, last reminder, and push reachability.
     * Pending/rejected Google Form applicants NEVER appear here.
     *
     * @param array<string, mixed> $filters
     * @return list<array<string, mixed>>
     */
    public function listStudents(array $filters): array
    {
        $pdo = Database::connection();
        $month = !empty($filters['billing_month'])
            ? Validator::normalizeMonth((string) $filters['billing_month'])
            : date('Y-m-01');
        $statusFilter = isset($filters['status']) ? strtoupper(trim((string) $filters['status'])) : '';
        $tripId = !empty($filters['trip_id']) && is_numeric($filters['trip_id']) ? (int) $filters['trip_id'] : null;
        $search = trim((string) ($filters['q'] ?? ''));

        $where = ["s.admission_status = 'APPROVED'"];
        $params = [$month];

        if ($tripId !== null) {
            $where[] = 'sta.trip_id = ?';
            $params[] = $tripId;
        }
        if ($search !== '') {
            $where[] = '(s.full_name LIKE ? OR s.phone_number LIKE ? OR s.student_code LIKE ? OR s.department LIKE ?)';
            $like = "%{$search}%";
            array_push($params, $like, $like, $like, $like);
        }

        $sql = "
            SELECT
                s.id AS student_id,
                s.user_id,
                s.student_code,
                s.full_name,
                s.department,
                s.phone_number,
                s.father_mobile_no,
                s.assigned_monthly_fee,
                t.id AS trip_id,
                t.trip_name,
                rs.form_option_label AS stop_label,
                fd.id AS fee_due_id,
                COALESCE(fd.base_amount + fd.additions_amount - fd.deductions_amount, 0) AS due_amount,
                COALESCE(fd.paid_amount, 0) AS paid_amount,
                GREATEST(0, COALESCE(fd.base_amount + fd.additions_amount - fd.deductions_amount - fd.paid_amount, 0)) AS pending_amount,
                fd.due_date,
                COALESCE(fd.status, 'NO_DUE') AS due_status,
                (SELECT MAX(payment_date) FROM fee_payments p WHERE p.student_id = s.id AND p.status = 'POSTED' AND p.entry_kind = 'PAYMENT') AS last_payment_date,
                (SELECT MAX(n.created_at) FROM notifications n WHERE n.user_id = s.user_id AND n.type = 'FEE_REMINDER') AS last_reminded_at,
                (SELECT COUNT(*) FROM user_fcm_tokens ft WHERE ft.user_id = s.user_id AND ft.is_active = 1) AS active_token_count
            FROM students s
            LEFT JOIN student_trip_assignments sta ON sta.student_id = s.id AND sta.is_active = 1
            LEFT JOIN trips t ON t.id = sta.trip_id
            LEFT JOIN route_stops rs ON rs.id = sta.route_stop_id
            LEFT JOIN fee_dues fd ON fd.student_id = s.id AND fd.billing_month = ?
            WHERE " . implode(' AND ', $where) . "
            ORDER BY pending_amount DESC, s.full_name ASC
        ";

        $stmt = $pdo->prepare($sql);
        $stmt->execute($params);
        $rows = $stmt->fetchAll();

        $today = date('Y-m-d');
        $result = [];
        foreach ($rows as $r) {
            $pending = round((float) $r['pending_amount'], 2);
            $isOverdue = $pending > 0 && !empty($r['due_date']) && $r['due_date'] < $today;
            $effectiveStatus = $isOverdue ? 'OVERDUE' : (string) $r['due_status'];

            if ($statusFilter !== '' && $statusFilter !== 'ALL') {
                if ($statusFilter === 'OVERDUE' && !$isOverdue) {
                    continue;
                }
                if ($statusFilter !== 'OVERDUE' && (string) $r['due_status'] !== $statusFilter) {
                    continue;
                }
            }

            $result[] = [
                'student_id'         => (int) $r['student_id'],
                'user_id'            => (int) $r['user_id'],
                'student_code'       => (string) $r['student_code'],
                'full_name'          => (string) $r['full_name'],
                'department'         => (string) $r['department'],
                'phone_number'       => (string) $r['phone_number'],
                'father_mobile_no'   => (string) $r['father_mobile_no'],
                'assigned_monthly_fee' => (float) $r['assigned_monthly_fee'],
                'trip_id'            => $r['trip_id'] !== null ? (int) $r['trip_id'] : null,
                'trip_name'          => $r['trip_name'],
                'stop_label'         => $r['stop_label'],
                'fee_due_id'         => $r['fee_due_id'] !== null ? (int) $r['fee_due_id'] : null,
                'billing_month'      => $month,
                'due_amount'         => round((float) $r['due_amount'], 2),
                'paid_amount'        => round((float) $r['paid_amount'], 2),
                'pending_amount'     => $pending,
                'due_date'           => $r['due_date'],
                'due_status'         => $effectiveStatus,
                'last_payment_date'  => $r['last_payment_date'],
                'last_reminded_at'   => $r['last_reminded_at'],
                'has_push_token'     => ((int) $r['active_token_count']) > 0,
            ];
        }

        return $result;
    }

    /**
     * Triggers single or bulk fee reminders (in-app + FCM HTTP v1 push notifications).
     *
     * @param array<string, mixed> $input
     * @return array<string, mixed>
     */
    public function sendReminders(array $input, int $adminUserId): array
    {
        $studentIds = $input['student_ids'] ?? [];
        if (!is_array($studentIds) || $studentIds === []) {
            throw new HttpException(422, 'Select at least one approved student.', 'VALIDATION_ERROR');
        }
        $cleanIds = array_values(array_unique(array_filter(array_map('intval', $studentIds), static fn($id) => $id > 0)));
        if ($cleanIds === []) {
            throw new HttpException(422, 'Invalid student selection.', 'VALIDATION_ERROR');
        }

        $billingMonth = !empty($input['billing_month'])
            ? Validator::normalizeMonth((string) $input['billing_month'])
            : date('Y-m-01');
        $monthLabel = date('F Y', strtotime($billingMonth));
        $title = Validator::optionalString($input, 'title', 180) ?? "VR Travels Fee Reminder — {$monthLabel}";
        $template = Validator::optionalString($input, 'message', 1000)
            ?? 'Dear {{name}}, your bus fee of {{amount}} for {{month}} is pending (Due: {{due_date}}). Please pay promptly. — VR Travels';

        $pdo = Database::connection();
        $placeholders = implode(',', array_fill(0, count($cleanIds), '?'));
        $sql = "
            SELECT s.id, s.user_id, s.full_name, s.assigned_monthly_fee,
                   COALESCE(GREATEST(0, (fd.base_amount + fd.additions_amount - fd.deductions_amount) - fd.paid_amount), s.assigned_monthly_fee) AS pending_amount,
                   COALESCE(fd.due_date, DATE_FORMAT(?, '%Y-%m-10')) AS due_date
            FROM students s
            LEFT JOIN fee_dues fd ON fd.student_id = s.id AND fd.billing_month = ?
            WHERE s.id IN ({$placeholders}) AND s.admission_status = 'APPROVED'
        ";
        $stmt = $pdo->prepare($sql);
        $stmt->execute(array_merge([$billingMonth, $billingMonth], $cleanIds));
        $targets = $stmt->fetchAll();

        if ($targets === []) {
            throw new HttpException(404, 'No approved students matched your selection.', 'NO_TARGETS');
        }

        $batchUuid = Currency::uuidV4();
        $pdo->prepare(
            'INSERT INTO reminder_logs (batch_uuid, sent_by, billing_month, title, message_template, total_targeted)
             VALUES (?, ?, ?, ?, ?, ?)'
        )->execute([$batchUuid, $adminUserId, $billingMonth, $title, $template, count($targets)]);
        $logId = (int) $pdo->lastInsertId();

        $currency = Env::get('CURRENCY_SYMBOL', '₹');
        $inlineLimit = Env::int('FCM_INLINE_BATCH_LIMIT', 25);
        $sendInline = count($targets) <= $inlineLimit;

        $specs = [];
        foreach ($targets as $t) {
            $amtFmt = $currency . number_format((float) $t['pending_amount'], 2);
            $dueFmt = !empty($t['due_date']) ? date('d M Y', strtotime((string) $t['due_date'])) : $monthLabel;
            $body = str_replace(
                ['{{name}}', '{{amount}}', '{{month}}', '{{due_date}}'],
                [(string) $t['full_name'], $amtFmt, $monthLabel, $dueFmt],
                $template
            );

            $specs[] = [
                'user_id'         => (int) $t['user_id'],
                'type'            => 'FEE_REMINDER',
                'title'           => $title,
                'body'            => $body,
                'data'            => [
                    'route'          => '/student/fees',
                    'billing_month'  => $billingMonth,
                    'pending_amount' => number_format((float) $t['pending_amount'], 2, '.', ''),
                ],
                'created_by'      => $adminUserId,
                'reminder_log_id' => $logId,
            ];
        }

        $batchRes = $this->notifications->sendBatchNotifications($specs, $sendInline, !$sendInline);
        $pushSent = $batchRes['sent'];
        $pushFailed = $batchRes['failed'];
        $noToken = $batchRes['no_token'];

        $pdo->prepare(
            'UPDATE reminder_logs SET total_push_sent = ?, total_failed = ?, total_no_token = ? WHERE id = ?'
        )->execute([$pushSent, $pushFailed, $noToken, $logId]);

        return [
            'batch_uuid'      => $batchUuid,
            'reminder_log_id' => $logId,
            'mode'            => $sendInline ? 'INLINE' : 'QUEUED',
            'total_targeted'  => count($targets),
            'total_push_sent' => $pushSent,
            'total_failed'    => $pushFailed,
            'total_no_token'  => $noToken,
        ];
    }

    /** @return list<array<string, mixed>> */
    public function history(int $limit = 30): array
    {
        $stmt = Database::connection()->prepare(
            'SELECT rl.*, u.display_name AS sent_by_name
             FROM reminder_logs rl
             LEFT JOIN users u ON u.id = rl.sent_by
             ORDER BY rl.created_at DESC
             LIMIT ?'
        );
        $stmt->bindValue(1, $limit, \PDO::PARAM_INT);
        $stmt->execute();
        return $stmt->fetchAll();
    }
}
