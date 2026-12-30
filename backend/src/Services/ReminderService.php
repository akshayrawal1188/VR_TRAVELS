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
     * Parses an Academic Year string like "2026-27" into [startDate, endDate] (Apr 1 .. Mar 1).
     * Returns null when not supplied.
     *
     * @return array{label: string, start: string, end: string}|null
     */
    private function parseAcademicYear(?string $raw): ?array
    {
        $clean = trim((string) ($raw ?? ''));
        if ($clean === '') {
            return null;
        }
        if (preg_match('/^(\d{4})\s*-\s*(\d{2}|\d{4})$/', $clean, $m) === 1) {
            $startYear = (int) $m[1];
            $endSuffix = ($startYear + 1) % 100;
            return [
                'label' => sprintf('%d-%02d', $startYear, $endSuffix),
                'start' => sprintf('%04d-04-01', $startYear),
                'end'   => sprintf('%04d-03-01', $startYear + 1),
            ];
        }
        if (preg_match('/^\d{4}$/', $clean) === 1) {
            $startYear = (int) $clean;
            return [
                'label' => sprintf('%d-%02d', $startYear, ($startYear + 1) % 100),
                'start' => sprintf('%04d-04-01', $startYear),
                'end'   => sprintf('%04d-03-01', $startYear + 1),
            ];
        }
        return null;
    }

    /**
     * Normalizes single (`billing_month`) or multi-month (`billing_months` array/CSV) input
     * into a sorted unique list of YYYY-MM-01 strings strictly within optional Academic Year bounds.
     *
     * @param array<string, mixed> $source
     * @param array{label: string, start: string, end: string}|null $ay
     * @return list<string>
     */
    private function resolveMonths(array $source, ?array $ay = null): array
    {
        $rawList = [];
        if (isset($source['billing_months'])) {
            if (is_array($source['billing_months'])) {
                $rawList = $source['billing_months'];
            } elseif (is_string($source['billing_months']) && trim($source['billing_months']) !== '') {
                $rawList = explode(',', $source['billing_months']);
            }
        }
        if ($rawList === [] && !empty($source['billing_month'])) {
            $rawList = [(string) $source['billing_month']];
        }
        if ($rawList === []) {
            if ($ay !== null) {
                $current = date('Y-m-01');
                $rawList = ($current >= $ay['start'] && $current <= $ay['end'])
                    ? [$current]
                    : [$ay['start']];
            } else {
                $rawList = [date('Y-m-01')];
            }
        }

        $months = [];
        foreach ($rawList as $m) {
            $s = trim((string) $m);
            if ($s === '') {
                continue;
            }
            $norm = Validator::normalizeMonth($s);
            if ($ay !== null && ($norm < $ay['start'] || $norm > $ay['end'])) {
                // Strictly prevent months from another academic year leaking in!
                continue;
            }
            if (!in_array($norm, $months, true)) {
                $months[] = $norm;
            }
        }
        sort($months);
        return $months;
    }

    /**
     * Evaluates each APPROVED student's fee status across the selected billing month(s).
     * Students who already paid ALL selected months are marked PAID (pending_amount = 0).
     *
     * @param array<string, mixed> $filters
     * @return list<array<string, mixed>>
     */
    public function listStudents(array $filters): array
    {
        $pdo = Database::connection();
        $ay = $this->parseAcademicYear(isset($filters['academic_year']) ? (string) $filters['academic_year'] : null);
        $months = $this->resolveMonths($filters, $ay);
        if ($months === []) {
            return [];
        }
        $ayLabel = $ay !== null ? $ay['label'] : Currency::financialYear($months[0]);
        $statusFilter = isset($filters['status']) ? strtoupper(trim((string) $filters['status'])) : '';
        $tripId = !empty($filters['trip_id']) && is_numeric($filters['trip_id']) ? (int) $filters['trip_id'] : null;
        $search = trim((string) ($filters['q'] ?? ''));

        $where = ["s.admission_status = 'APPROVED'"];
        $params = [];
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
                (SELECT MAX(payment_date) FROM fee_payments p WHERE p.student_id = s.id AND p.status = 'POSTED' AND p.entry_kind = 'PAYMENT') AS last_payment_date,
                (SELECT MAX(n.created_at) FROM notifications n WHERE n.user_id = s.user_id AND n.type = 'FEE_REMINDER') AS last_reminded_at,
                (SELECT COUNT(*) FROM user_fcm_tokens ft WHERE ft.user_id = s.user_id AND ft.is_active = 1) AS active_token_count
            FROM students s
            LEFT JOIN student_trip_assignments sta ON sta.student_id = s.id AND sta.is_active = 1
            LEFT JOIN trips t ON t.id = sta.trip_id
            LEFT JOIN route_stops rs ON rs.id = sta.route_stop_id
            WHERE " . implode(' AND ', $where) . "
            ORDER BY s.full_name ASC
        ";
        $stmt = $pdo->prepare($sql);
        $stmt->execute($params);
        $students = $stmt->fetchAll();

        if ($students === []) {
            return [];
        }

        // Load all fee_dues rows strictly for the selected months (and academic year window when supplied)
        $mPh = implode(',', array_fill(0, count($months), '?'));
        $duesSql = "SELECT id, student_id, billing_month, base_amount, additions_amount, deductions_amount, paid_amount, due_date, status
                    FROM fee_dues
                    WHERE billing_month IN ({$mPh})";
        $duesParams = $months;
        if ($ay !== null) {
            $duesSql .= ' AND billing_month BETWEEN ? AND ?';
            $duesParams[] = $ay['start'];
            $duesParams[] = $ay['end'];
        }
        $duesStmt = $pdo->prepare($duesSql);
        $duesStmt->execute($duesParams);
        $duesMap = [];
        foreach ($duesStmt->fetchAll() as $d) {
            $duesMap[(int) $d['student_id']][(string) $d['billing_month']] = $d;
        }

        $today = date('Y-m-d');
        $result = [];
        foreach ($students as $s) {
            $sid = (int) $s['student_id'];
            $monthlyFee = round((float) $s['assigned_monthly_fee'], 2);
            $dueTotal = 0.0;
            $paidTotal = 0.0;
            $pendingTotal = 0.0;
            $earliestPendingDue = null;
            $pendingMonths = [];
            $paidCount = 0;
            $partialSeen = false;
            $hasOverdue = false;

            foreach ($months as $m) {
                $d = $duesMap[$sid][$m] ?? null;
                if ($d !== null) {
                    $status = strtoupper((string) $d['status']);
                    $netDue = max(0.0, round((float) $d['base_amount'] + (float) $d['additions_amount'] - (float) $d['deductions_amount'], 2));
                    $paid = round((float) $d['paid_amount'], 2);
                    $dueTotal += $netDue;
                    $paidTotal += $paid;

                    if ($status === 'PAID' || $status === 'WAIVED' || $paid >= $netDue) {
                        $paidCount++;
                        continue;
                    }
                    $pend = max(0.0, round($netDue - $paid, 2));
                    if ($pend > 0) {
                        $pendingTotal += $pend;
                        $pendingMonths[] = date('M Y', strtotime($m));
                        if ($status === 'PARTIAL' || $paid > 0) {
                            $partialSeen = true;
                        }
                        if (!empty($d['due_date'])) {
                            $dd = (string) $d['due_date'];
                            if ($earliestPendingDue === null || $dd < $earliestPendingDue) {
                                $earliestPendingDue = $dd;
                            }
                            if ($dd < $today) {
                                $hasOverdue = true;
                            }
                        }
                    } else {
                        $paidCount++;
                    }
                } else {
                    // No fee_dues row yet for this month: treat as pending if student has an assigned monthly fee.
                    if ($monthlyFee > 0) {
                        $dueTotal += $monthlyFee;
                        $pendingTotal += $monthlyFee;
                        $pendingMonths[] = date('M Y', strtotime($m));
                        $dd = date('Y-m-10', strtotime($m));
                        if ($earliestPendingDue === null || $dd < $earliestPendingDue) {
                            $earliestPendingDue = $dd;
                        }
                        if ($dd < $today) {
                            $hasOverdue = true;
                        }
                    } else {
                        $paidCount++;
                    }
                }
            }

            $pendingTotal = round($pendingTotal, 2);
            if ($pendingTotal <= 0) {
                $effectiveStatus = 'PAID';
            } elseif ($hasOverdue) {
                $effectiveStatus = 'OVERDUE';
            } elseif ($partialSeen || $paidCount > 0) {
                $effectiveStatus = 'PARTIAL';
            } else {
                $effectiveStatus = 'UNPAID';
            }

            if ($statusFilter !== '' && $statusFilter !== 'ALL') {
                if ($statusFilter === 'PENDING' && $pendingTotal <= 0) {
                    continue;
                }
                if ($statusFilter !== 'PENDING' && $effectiveStatus !== $statusFilter) {
                    continue;
                }
            }

            $result[] = [
                'student_id'           => $sid,
                'user_id'              => (int) $s['user_id'],
                'student_code'         => (string) $s['student_code'],
                'full_name'            => (string) $s['full_name'],
                'department'           => (string) $s['department'],
                'phone_number'         => (string) $s['phone_number'],
                'father_mobile_no'     => (string) $s['father_mobile_no'],
                'assigned_monthly_fee' => $monthlyFee,
                'trip_id'              => $s['trip_id'] !== null ? (int) $s['trip_id'] : null,
                'trip_name'            => $s['trip_name'],
                'stop_label'           => $s['stop_label'],
                'fee_due_id'           => null,
                'academic_year'        => $ayLabel,
                'billing_month'        => $months[0],
                'billing_months'       => $months,
                'pending_months'       => $pendingMonths,
                'due_amount'           => round($dueTotal, 2),
                'paid_amount'          => round($paidTotal, 2),
                'pending_amount'       => $pendingTotal,
                'due_date'             => $earliestPendingDue,
                'due_status'           => $effectiveStatus,
                'last_payment_date'    => $s['last_payment_date'],
                'last_reminded_at'     => $s['last_reminded_at'],
                'has_push_token'       => ((int) $s['active_token_count']) > 0,
            ];
        }

        // Pending students first, then alphabetical
        usort($result, static function (array $a, array $b): int {
            $cmp = $b['pending_amount'] <=> $a['pending_amount'];
            return $cmp !== 0 ? $cmp : strcasecmp((string) $a['full_name'], (string) $b['full_name']);
        });

        return $result;
    }

    /**
     * Sends fee reminders ONLY to students who still have pending fees for at least one selected month.
     * Students who already paid ALL selected months are automatically skipped.
     *
     * @param array<string, mixed> $input
     * @return array<string, mixed>
     */
    public function sendReminders(array $input, int $adminUserId): array
    {
        $ay = $this->parseAcademicYear(isset($input['academic_year']) ? (string) $input['academic_year'] : null);
        $months = $this->resolveMonths($input, $ay);
        if ($months === []) {
            throw new HttpException(422, 'Select at least one month within the chosen academic year.', 'VALIDATION_ERROR');
        }
        $ayLabel = $ay !== null ? $ay['label'] : Currency::financialYear($months[0]);
        $selectedMonthLabels = array_map(static fn(string $m): string => date('M Y', strtotime($m)), $months);
        $monthsSummary = count($selectedMonthLabels) === 1
            ? date('F Y', strtotime($months[0]))
            : implode(', ', $selectedMonthLabels);

        $title = Validator::optionalString($input, 'title', 180) ?? "VR Travels Fee Reminder (AY {$ayLabel}) — {$monthsSummary}";
        $template = Validator::optionalString($input, 'message', 1000)
            ?? 'Dear {{name}}, your bus fee of {{amount}} for {{month}} is pending (Due: {{due_date}}). Please pay promptly. — VR Travels';

        // Evaluate all approved students strictly within the selected academic year & months
        $allEvaluated = $this->listStudents([
            'academic_year'  => $ayLabel,
            'billing_months' => $months,
        ]);
        $studentIds = $input['student_ids'] ?? null;
        if (is_array($studentIds) && $studentIds !== []) {
            $cleanIds = array_values(array_unique(array_filter(array_map('intval', $studentIds), static fn($id) => $id > 0)));
            $allEvaluated = array_values(array_filter(
                $allEvaluated,
                static fn(array $row): bool => in_array((int) $row['student_id'], $cleanIds, true)
            ));
        }

        // Core rule: ONLY pending students receive notifications; PAID students are skipped!
        $targets = array_values(array_filter(
            $allEvaluated,
            static fn(array $row): bool => (float) $row['pending_amount'] > 0
        ));
        $skippedPaid = count($allEvaluated) - count($targets);

        if ($targets === []) {
            throw new HttpException(
                422,
                'All approved students have already paid for the selected month(s). No notifications sent.',
                'NO_PENDING_STUDENTS'
            );
        }

        $pdo = Database::connection();
        $batchUuid = Currency::uuidV4();
        $pdo->prepare(
            'INSERT INTO reminder_logs (batch_uuid, sent_by, billing_month, filter_criteria_json, title, message_template, total_targeted)
             VALUES (?, ?, ?, ?, ?, ?, ?)'
        )->execute([
            $batchUuid,
            $adminUserId,
            $months[0],
            json_encode(['academic_year' => $ayLabel, 'billing_months' => $months, 'skipped_paid' => $skippedPaid], JSON_UNESCAPED_UNICODE),
            $title,
            $template,
            count($targets),
        ]);
        $logId = (int) $pdo->lastInsertId();

        $currency = Env::get('CURRENCY_SYMBOL', '₹');
        $inlineLimit = Env::int('FCM_INLINE_BATCH_LIMIT', 25);
        $sendInline = count($targets) <= $inlineLimit;

        $specs = [];
        foreach ($targets as $t) {
            $amtFmt = $currency . number_format((float) $t['pending_amount'], 2);
            $pendingMonthsText = !empty($t['pending_months'])
                ? implode(', ', $t['pending_months'])
                : $monthsSummary;
            $dueFmt = !empty($t['due_date']) ? date('d M Y', strtotime((string) $t['due_date'])) : $pendingMonthsText;
            $body = str_replace(
                ['{{name}}', '{{amount}}', '{{month}}', '{{due_date}}'],
                [(string) $t['full_name'], $amtFmt, $pendingMonthsText, $dueFmt],
                $template
            );

            $specs[] = [
                'user_id'         => (int) $t['user_id'],
                'type'            => 'FEE_REMINDER',
                'title'           => $title,
                'body'            => $body,
                'data'            => [
                    'route'          => '/student/fees',
                    'academic_year'  => $ayLabel,
                    'billing_month'  => $months[0],
                    'billing_months' => implode(',', $months),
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
            'batch_uuid'         => $batchUuid,
            'reminder_log_id'    => $logId,
            'mode'               => $sendInline ? 'INLINE' : 'QUEUED',
            'academic_year'      => $ayLabel,
            'billing_months'     => $months,
            'total_targeted'     => count($targets),
            'total_skipped_paid' => $skippedPaid,
            'total_push_sent'    => $pushSent,
            'total_failed'       => $pushFailed,
            'total_no_token'     => $noToken,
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
        $rows = $stmt->fetchAll();
        foreach ($rows as &$r) {
            $criteria = !empty($r['filter_criteria_json']) ? json_decode((string) $r['filter_criteria_json'], true) : null;
            $r['academic_year'] = is_array($criteria) && !empty($criteria['academic_year'])
                ? (string) $criteria['academic_year']
                : (!empty($r['billing_month']) ? Currency::financialYear((string) $r['billing_month']) : '');
        }
        unset($r);
        return $rows;
    }
}
