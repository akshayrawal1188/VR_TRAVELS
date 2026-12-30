<?php
declare(strict_types=1);

namespace VRTravels\Services;

use VRTravels\Config\Database;
use VRTravels\Config\Env;
use VRTravels\Support\AuditLogger;
use VRTravels\Support\Currency;
use VRTravels\Support\HttpException;
use VRTravels\Support\Validator;

final class FeeService
{
    public function __construct(
        private readonly NotificationService $notifications = new NotificationService()
    ) {}

    /**
     * Generates monthly fee_dues for all APPROVED students (idempotent via UNIQUE(student_id, billing_month)).
     *
     * @return array{billing_month: string, created: int, skipped: int}
     */
    public function generateMonthlyDues(string $billingMonthInput, ?int $dueDayOverride = null): array
    {
        $billingMonth = Validator::normalizeMonth($billingMonthInput);
        $pdo = Database::connection();

        $dueDay = $dueDayOverride;
        if ($dueDay === null) {
            $s = $pdo->query("SELECT setting_value FROM app_settings WHERE setting_key = 'default_due_day' LIMIT 1")->fetchColumn();
            $dueDay = ($s !== false && is_numeric($s)) ? (int) $s : 10;
        }
        $dueDay = max(1, min(28, $dueDay));
        $dueDate = date('Y-m-', strtotime($billingMonth)) . sprintf('%02d', $dueDay);

        $students = $pdo->query(
            "SELECT id, assigned_monthly_fee, default_concession
             FROM students
             WHERE admission_status = 'APPROVED' AND assigned_monthly_fee > 0"
        )->fetchAll();

        $stmt = $pdo->prepare(
            'INSERT IGNORE INTO fee_dues (
                student_id, billing_month, base_amount, additions_amount, deductions_amount, paid_amount, due_date, status
             ) VALUES (?, ?, ?, 0.00, ?, 0.00, ?, ?)'
        );

        $created = 0;
        $skipped = 0;
        foreach ($students as $st) {
            $base = (float) $st['assigned_monthly_fee'];
            $concession = min($base, max(0.0, (float) $st['default_concession']));
            $status = ($base - $concession) <= 0 ? 'WAIVED' : 'UNPAID';
            $stmt->execute([(int) $st['id'], $billingMonth, $base, $concession, $dueDate, $status]);
            if ($stmt->rowCount() > 0) {
                $created++;
            } else {
                $skipped++;
            }
        }

        return ['billing_month' => $billingMonth, 'due_date' => $dueDate, 'created' => $created, 'skipped' => $skipped];
    }

    /**
     * Complete fee view for one APPROVED student (raises 404/403 if unapproved or missing).
     *
     * @return array<string, mixed>
     */
    public function getStudentFeeOverview(int $studentId): array
    {
        $pdo = Database::connection();
        $stStmt = $pdo->prepare(
            "SELECT s.id, s.student_code, s.full_name, s.department, s.phone_number,
                    s.assigned_monthly_fee, s.default_concession, s.admission_status,
                    rs.form_option_label AS stop_label, t.trip_name
             FROM students s
             LEFT JOIN student_trip_assignments sta ON sta.student_id = s.id AND sta.is_active = 1
             LEFT JOIN route_stops rs ON rs.id = sta.route_stop_id
             LEFT JOIN trips t ON t.id = sta.trip_id
             WHERE s.id = ? AND s.admission_status = 'APPROVED'
             LIMIT 1"
        );
        $stStmt->execute([$studentId]);
        $student = $stStmt->fetch();
        if (!$student) {
            throw new HttpException(404, 'Approved student not found.', 'STUDENT_NOT_APPROVED_OR_MISSING');
        }

        $duesStmt = $pdo->prepare(
            'SELECT id, billing_month, base_amount, additions_amount, deductions_amount, paid_amount,
                    (base_amount + additions_amount - deductions_amount) AS net_due_amount,
                    GREATEST(0, (base_amount + additions_amount - deductions_amount) - paid_amount) AS pending_amount,
                    due_date, status, notes
             FROM fee_dues
             WHERE student_id = ?
             ORDER BY billing_month DESC'
        );
        $duesStmt->execute([$studentId]);
        $dues = $duesStmt->fetchAll();

        $payStmt = $pdo->prepare(
            'SELECT p.id, p.receipt_no, p.student_id, s.full_name, s.student_code,
                    p.fee_due_id, p.entry_kind, p.amount, p.payment_date,
                    p.payment_mode, p.reference_no, p.remarks, p.status, p.void_reason, p.voided_at,
                    p.created_at, fd.billing_month, u.display_name AS collected_by_name
             FROM fee_payments p
             INNER JOIN students s ON s.id = p.student_id
             LEFT JOIN fee_dues fd ON fd.id = p.fee_due_id
             LEFT JOIN users u ON u.id = p.collected_by
             WHERE p.student_id = ?
             ORDER BY p.payment_date DESC, p.id DESC'
        );
        $payStmt->execute([$studentId]);
        $payments = $payStmt->fetchAll();

        $adjStmt = $pdo->prepare(
            'SELECT a.id, a.fee_due_id, a.adjustment_type, a.amount, a.reason, a.effective_date,
                    a.status, a.void_reason, fd.billing_month
             FROM fee_adjustments a
             LEFT JOIN fee_dues fd ON fd.id = a.fee_due_id
             WHERE a.student_id = ?
             ORDER BY a.effective_date DESC, a.id DESC'
        );
        $adjStmt->execute([$studentId]);
        $adjustments = $adjStmt->fetchAll();

        $totalBilled = 0.0;
        $totalAdditions = 0.0;
        $totalDeductions = 0.0;
        $nextDueDate = null;
        foreach ($dues as &$d) {
            $d['base_amount'] = (float) $d['base_amount'];
            $d['additions_amount'] = (float) $d['additions_amount'];
            $d['deductions_amount'] = (float) $d['deductions_amount'];
            $d['paid_amount'] = (float) $d['paid_amount'];
            $d['net_due_amount'] = (float) $d['net_due_amount'];
            $d['pending_amount'] = (float) $d['pending_amount'];
            $d['academic_year'] = Currency::financialYear((string) $d['billing_month']);
            $totalBilled += $d['net_due_amount'];
            $totalAdditions += $d['additions_amount'];
            $totalDeductions += $d['deductions_amount'];
            if ($d['pending_amount'] > 0 && ($nextDueDate === null || $d['due_date'] < $nextDueDate)) {
                $nextDueDate = $d['due_date'];
            }
        }
        unset($d);

        $totalPaid = 0.0;
        $totalRefunds = 0.0;
        foreach ($payments as &$p) {
            $p['amount'] = (float) $p['amount'];
            $ayRef = !empty($p['billing_month']) ? (string) $p['billing_month'] : (string) $p['payment_date'];
            $p['academic_year'] = Currency::financialYear($ayRef);
            if ($p['status'] === 'POSTED') {
                if ($p['entry_kind'] === 'PAYMENT') {
                    $totalPaid += $p['amount'];
                } else {
                    $totalRefunds += $p['amount'];
                }
            }
        }
        unset($p);

        foreach ($adjustments as &$a) {
            $a['amount'] = (float) $a['amount'];
        }
        unset($a);

        $netPaid = round($totalPaid - $totalRefunds, 2);
        $pendingTotal = round(max(0.0, $totalBilled - $netPaid), 2);

        return [
            'student' => $student,
            'summary' => [
                'assigned_monthly_fee' => (float) $student['assigned_monthly_fee'],
                'total_billed'         => round($totalBilled, 2),
                'total_additions'      => round($totalAdditions, 2),
                'total_deductions'     => round($totalDeductions, 2),
                'total_paid'           => round($totalPaid, 2),
                'total_refunds'        => round($totalRefunds, 2),
                'net_paid'             => $netPaid,
                'pending_balance'      => $pendingTotal,
                'next_due_date'        => $nextDueDate,
            ],
            'dues'        => $dues,
            'payments'    => $payments,
            'adjustments' => $adjustments,
        ];
    }

    /**
     * Records a fee PAYMENT or REFUND for one or multiple selected months atomically
     * with receipt sequence locking, idempotency, and a single consolidated notification.
     *
     * Supports:
     *   - billing_months: ["2026-01", "2026-02", "2026-03"] (checkbox multi-month!)
     *   - amount_mode: "PER_MONTH" (default) | "TOTAL" (evenly split)
     *   - billing_month: "2026-01" (legacy single-month)
     *
     * @param array<string, mixed> $input
     * @return array<string, mixed>
     */
    public function recordPayment(array $input, int $adminUserId, ?string $idempotencyKey, string $ip): array
    {
        $studentId = Validator::requirePositiveInt($input, 'student_id', 'Student');
        $rawAmount = Validator::requireAmount($input, 'amount', 'Amount');
        $paymentDate = !empty($input['payment_date'])
            ? Validator::requireDate($input, 'payment_date', 'Payment date')
            : date('Y-m-d');
        $paymentMode = Validator::requireEnum(
            $input,
            'payment_mode',
            'Payment mode',
            ['CASH', 'UPI', 'BANK_TRANSFER', 'CHEQUE']
        );
        $entryKind = isset($input['entry_kind']) && trim((string) $input['entry_kind']) !== ''
            ? Validator::requireEnum($input, 'entry_kind', 'Entry kind', ['PAYMENT', 'REFUND'])
            : 'PAYMENT';
        $referenceNo = Validator::optionalString($input, 'reference_no', 100);
        $remarks = Validator::optionalString($input, 'remarks', 500);
        $feeDueId = isset($input['fee_due_id']) && is_numeric($input['fee_due_id']) && (int) $input['fee_due_id'] > 0
            ? (int) $input['fee_due_id']
            : null;
        $billingMonthInput = Validator::optionalString($input, 'billing_month', 20);
        $amountMode = isset($input['amount_mode']) && strtoupper(trim((string) $input['amount_mode'])) === 'TOTAL'
            ? 'TOTAL'
            : 'PER_MONTH';

        // Parse optional multi-month checkbox array
        $monthsList = [];
        if (isset($input['billing_months']) && is_array($input['billing_months']) && $input['billing_months'] !== []) {
            foreach ($input['billing_months'] as $m) {
                $norm = Validator::normalizeMonth((string) $m);
                if (!in_array($norm, $monthsList, true)) {
                    $monthsList[] = $norm;
                }
            }
            sort($monthsList);
        } elseif ($billingMonthInput !== null) {
            $monthsList[] = Validator::normalizeMonth($billingMonthInput);
        }

        // Compute per-entry amounts
        $entryCount = max(1, count($monthsList));
        $amounts = [];
        if ($amountMode === 'TOTAL' && $entryCount > 1) {
            $per = floor(($rawAmount * 100) / $entryCount) / 100;
            $running = 0.0;
            for ($i = 0; $i < $entryCount; $i++) {
                if ($i === $entryCount - 1) {
                    $amounts[] = round($rawAmount - $running, 2);
                } else {
                    $amounts[] = $per;
                    $running += $per;
                }
            }
        } else {
            for ($i = 0; $i < $entryCount; $i++) {
                $amounts[] = $rawAmount;
            }
        }

        return Database::transaction(function (\PDO $pdo) use (
            $studentId, $amounts, $monthsList, $paymentDate, $paymentMode, $entryKind,
            $referenceNo, $remarks, $feeDueId, $adminUserId, $idempotencyKey, $ip
        ): array {
            // Strictly enforce approved student gate
            $stStmt = $pdo->prepare(
                "SELECT id, user_id, student_code, full_name, assigned_monthly_fee, default_concession
                 FROM students WHERE id = ? AND admission_status = 'APPROVED' LIMIT 1"
            );
            $stStmt->execute([$studentId]);
            $student = $stStmt->fetch();
            if (!$student) {
                throw new HttpException(403, 'Cannot record fee: student is not approved.', 'ADMISSION_NOT_APPROVED');
            }

            $slots = $monthsList !== [] ? $monthsList : [null];
            $payments = [];
            $receiptNos = [];
            $monthLabels = [];
            $totalAmount = 0.0;
            $replayedAll = true;

            $fy = Currency::financialYear($paymentDate);
            $prefix = Env::get('RECEIPT_PREFIX', 'VRT');
            $pdo->prepare('INSERT IGNORE INTO receipt_sequences (financial_year, last_seq) VALUES (?, 0)')->execute([$fy]);
            $seqStmt = $pdo->prepare('SELECT last_seq FROM receipt_sequences WHERE financial_year = ? FOR UPDATE');
            $seqStmt->execute([$fy]);
            $currentSeq = (int) $seqStmt->fetchColumn();

            foreach ($slots as $idx => $normMonth) {
                $perIdem = null;
                if ($idempotencyKey !== null) {
                    $perIdem = count($slots) === 1
                        ? $idempotencyKey
                        : substr($idempotencyKey, 0, 88) . '_' . ($normMonth ?? $idx);
                    $existing = $pdo->prepare('SELECT * FROM fee_payments WHERE idempotency_key = ? LIMIT 1');
                    $existing->execute([$perIdem]);
                    if ($row = $existing->fetch()) {
                        $row['amount'] = (float) $row['amount'];
                        $row['full_name'] = (string) $student['full_name'];
                        $row['student_code'] = (string) $student['student_code'];
                        $payments[] = $row;
                        $receiptNos[] = (string) $row['receipt_no'];
                        $totalAmount += $row['amount'];
                        continue;
                    }
                }
                $replayedAll = false;

                $entryAmount = $amounts[$idx];
                if ($entryAmount <= 0) {
                    continue;
                }

                // Resolve or auto-create fee_due for this billing month
                $targetDueId = ($idx === 0 && count($slots) === 1) ? $feeDueId : null;
                if ($targetDueId === null && $normMonth !== null) {
                    $dueStmt = $pdo->prepare('SELECT id FROM fee_dues WHERE student_id = ? AND billing_month = ? LIMIT 1');
                    $dueStmt->execute([$studentId, $normMonth]);
                    $existingDueId = $dueStmt->fetchColumn();
                    if ($existingDueId !== false) {
                        $targetDueId = (int) $existingDueId;
                    } else {
                        $dueDay = 10;
                        $dSet = $pdo->query("SELECT setting_value FROM app_settings WHERE setting_key = 'default_due_day' LIMIT 1")->fetchColumn();
                        if ($dSet !== false && is_numeric($dSet)) {
                            $dueDay = max(1, min(28, (int) $dSet));
                        }
                        $dueDate = date('Y-m-', strtotime($normMonth)) . sprintf('%02d', $dueDay);
                        $base = (float) $student['assigned_monthly_fee'] > 0
                            ? (float) $student['assigned_monthly_fee']
                            : $entryAmount;
                        $conc = min($base, max(0.0, (float) $student['default_concession']));
                        $pdo->prepare(
                            'INSERT INTO fee_dues (student_id, billing_month, base_amount, additions_amount, deductions_amount, paid_amount, due_date, status)
                             VALUES (?, ?, ?, 0.00, ?, 0.00, ?, \'UNPAID\')'
                        )->execute([$studentId, $normMonth, $base, $conc, $dueDate]);
                        $targetDueId = (int) $pdo->lastInsertId();
                    }
                }

                if ($targetDueId !== null) {
                    $chk = $pdo->prepare('SELECT id FROM fee_dues WHERE id = ? AND student_id = ? FOR UPDATE');
                    $chk->execute([$targetDueId, $studentId]);
                    if (!$chk->fetch()) {
                        throw new HttpException(422, 'Selected fee due does not belong to this student.', 'INVALID_DUE');
                    }
                }

                $currentSeq++;
                $receiptNo = sprintf('%s/%s/%04d', $prefix, $fy, $currentSeq);

                $pdo->prepare(
                    'INSERT INTO fee_payments (
                        receipt_no, student_id, fee_due_id, idempotency_key, entry_kind,
                        amount, payment_date, payment_mode, reference_no, remarks, status, collected_by
                     ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, \'POSTED\', ?)'
                )->execute([
                    $receiptNo, $studentId, $targetDueId, $perIdem, $entryKind,
                    $entryAmount, $paymentDate, $paymentMode, $referenceNo, $remarks, $adminUserId,
                ]);
                $paymentId = (int) $pdo->lastInsertId();

                if ($targetDueId !== null) {
                    $this->recalculateDue($pdo, $targetDueId);
                }

                AuditLogger::log($adminUserId, "FEE_{$entryKind}_CREATED", 'fee_payment', $paymentId, null, [
                    'receipt_no'    => $receiptNo,
                    'student_id'    => $studentId,
                    'billing_month' => $normMonth,
                    'amount'        => $entryAmount,
                    'mode'          => $paymentMode,
                ], $ip);

                $pStmt = $pdo->prepare('SELECT * FROM fee_payments WHERE id = ?');
                $pStmt->execute([$paymentId]);
                $paymentRow = $pStmt->fetch();
                $paymentRow['amount'] = (float) $paymentRow['amount'];
                $paymentRow['full_name'] = (string) $student['full_name'];
                $paymentRow['student_code'] = (string) $student['student_code'];
                $paymentRow['billing_month'] = $normMonth;

                $payments[] = $paymentRow;
                $receiptNos[] = $receiptNo;
                $totalAmount += $entryAmount;
                if ($normMonth !== null) {
                    $monthLabels[] = date('M Y', strtotime($normMonth));
                }
            }

            if (!$replayedAll) {
                $pdo->prepare('UPDATE receipt_sequences SET last_seq = ? WHERE financial_year = ?')
                    ->execute([$currentSeq, $fy]);

                $currency = Env::get('CURRENCY_SYMBOL', '₹');
                $totalFmt = number_format(round($totalAmount, 2), 2);
                $monthsText = $monthLabels !== [] ? ' for ' . implode(', ', $monthLabels) : '';
                $receiptText = count($receiptNos) === 1
                    ? "Receipt No: {$receiptNos[0]}."
                    : 'Receipts: ' . $receiptNos[0] . ' – ' . end($receiptNos) . '.';

                $title = $entryKind === 'PAYMENT' ? 'Fee Payment Received' : 'Fee Refund Recorded';
                $body = $entryKind === 'PAYMENT'
                    ? "Received {$currency}{$totalFmt}{$monthsText} via {$paymentMode}. {$receiptText}"
                    : "Refund of {$currency}{$totalFmt}{$monthsText} recorded. {$receiptText}";

                $this->notifications->createNotification(
                    (int) $student['user_id'],
                    'PAYMENT_RECEIVED',
                    $title,
                    $body,
                    [
                        'route'      => '/student/fees',
                        'payment_id' => $payments[0]['id'] ?? null,
                        'receipt_no' => $receiptNos[0] ?? null,
                    ],
                    $adminUserId,
                    null,
                    true
                );
            }

            return [
                'payment'           => $payments[0] ?? null,
                'payments'          => $payments,
                'count'             => count($payments),
                'total_amount'      => round($totalAmount, 2),
                'idempotent_replay' => $replayedAll,
            ];
        });
    }

    public function voidPayment(int $paymentId, string $reason, int $adminUserId, string $ip): void
    {
        $reason = trim($reason);
        if ($reason === '') {
            throw new HttpException(422, 'Void reason is required.', 'VALIDATION_ERROR');
        }

        Database::transaction(function (\PDO $pdo) use ($paymentId, $reason, $adminUserId, $ip): void {
            $stmt = $pdo->prepare('SELECT * FROM fee_payments WHERE id = ? FOR UPDATE');
            $stmt->execute([$paymentId]);
            $payment = $stmt->fetch();
            if (!$payment) {
                throw new HttpException(404, 'Payment record not found.', 'NOT_FOUND');
            }
            if ($payment['status'] === 'VOIDED') {
                throw new HttpException(409, 'Payment is already voided.', 'ALREADY_VOIDED');
            }

            $pdo->prepare(
                "UPDATE fee_payments SET status = 'VOIDED', void_reason = ?, voided_by = ?, voided_at = NOW() WHERE id = ?"
            )->execute([$reason, $adminUserId, $paymentId]);

            if ($payment['fee_due_id'] !== null) {
                $this->recalculateDue($pdo, (int) $payment['fee_due_id']);
            }

            AuditLogger::log($adminUserId, 'FEE_PAYMENT_VOIDED', 'fee_payment', $paymentId, [
                'status' => 'POSTED',
                'amount' => $payment['amount'],
            ], [
                'status'      => 'VOIDED',
                'void_reason' => $reason,
            ], $ip);
        });
    }

    /** @param array<string, mixed> $input */
    public function createAdjustment(array $input, int $adminUserId, string $ip): array
    {
        $studentId = Validator::requirePositiveInt($input, 'student_id', 'Student');
        $type = Validator::requireEnum($input, 'adjustment_type', 'Adjustment type', [
            'ADDITION_FINE',
            'ADDITION_OTHER',
            'DEDUCTION_CONCESSION',
            'DEDUCTION_DISCOUNT',
            'DEDUCTION_WAIVER',
        ]);
        $amount = Validator::requireAmount($input, 'amount', 'Amount');
        $reason = Validator::requireString($input, 'reason', 'Reason', 2, 255);
        $effectiveDate = !empty($input['effective_date'])
            ? Validator::requireDate($input, 'effective_date', 'Effective date')
            : date('Y-m-d');
        $feeDueId = isset($input['fee_due_id']) && is_numeric($input['fee_due_id']) && (int) $input['fee_due_id'] > 0
            ? (int) $input['fee_due_id']
            : null;

        return Database::transaction(function (\PDO $pdo) use ($studentId, $feeDueId, $type, $amount, $reason, $effectiveDate, $adminUserId, $ip): array {
            $chk = $pdo->prepare("SELECT id FROM students WHERE id = ? AND admission_status = 'APPROVED' LIMIT 1");
            $chk->execute([$studentId]);
            if (!$chk->fetch()) {
                throw new HttpException(403, 'Cannot adjust fee: student is not approved.', 'ADMISSION_NOT_APPROVED');
            }

            if ($feeDueId !== null) {
                $dChk = $pdo->prepare('SELECT id FROM fee_dues WHERE id = ? AND student_id = ? FOR UPDATE');
                $dChk->execute([$feeDueId, $studentId]);
                if (!$dChk->fetch()) {
                    throw new HttpException(422, 'Fee due does not belong to this student.', 'INVALID_DUE');
                }
            }

            $pdo->prepare(
                "INSERT INTO fee_adjustments (student_id, fee_due_id, adjustment_type, amount, reason, effective_date, status, created_by)
                 VALUES (?, ?, ?, ?, ?, ?, 'POSTED', ?)"
            )->execute([$studentId, $feeDueId, $type, $amount, $reason, $effectiveDate, $adminUserId]);
            $adjId = (int) $pdo->lastInsertId();

            if ($feeDueId !== null) {
                $this->recalculateDue($pdo, $feeDueId);
            }

            AuditLogger::log($adminUserId, 'FEE_ADJUSTMENT_CREATED', 'fee_adjustment', $adjId, null, [
                'student_id' => $studentId,
                'type'       => $type,
                'amount'     => $amount,
                'reason'     => $reason,
            ], $ip);

            $stmt = $pdo->prepare('SELECT * FROM fee_adjustments WHERE id = ?');
            $stmt->execute([$adjId]);
            $row = $stmt->fetch();
            $row['amount'] = (float) $row['amount'];
            return $row;
        });
    }

    private function recalculateDue(\PDO $pdo, int $feeDueId): void
    {
        $dueStmt = $pdo->prepare('SELECT * FROM fee_dues WHERE id = ? FOR UPDATE');
        $dueStmt->execute([$feeDueId]);
        $due = $dueStmt->fetch();
        if (!$due) {
            return;
        }

        $payStmt = $pdo->prepare(
            "SELECT
                COALESCE(SUM(CASE WHEN entry_kind = 'PAYMENT' THEN amount ELSE 0 END), 0) -
                COALESCE(SUM(CASE WHEN entry_kind = 'REFUND'  THEN amount ELSE 0 END), 0)
             FROM fee_payments
             WHERE fee_due_id = ? AND status = 'POSTED'"
        );
        $payStmt->execute([$feeDueId]);
        $paid = max(0.0, round((float) $payStmt->fetchColumn(), 2));

        $adjStmt = $pdo->prepare(
            "SELECT
                COALESCE(SUM(CASE WHEN adjustment_type LIKE 'ADDITION_%'  THEN amount ELSE 0 END), 0) AS adds,
                COALESCE(SUM(CASE WHEN adjustment_type LIKE 'DEDUCTION_%' THEN amount ELSE 0 END), 0) AS deds
             FROM fee_adjustments
             WHERE fee_due_id = ? AND status = 'POSTED'"
        );
        $adjStmt->execute([$feeDueId]);
        $adj = $adjStmt->fetch() ?: ['adds' => 0, 'deds' => 0];

        $base = (float) $due['base_amount'];
        $adds = round((float) $adj['adds'], 2);
        $deds = round((float) $adj['deds'], 2);
        $netDue = max(0.0, round($base + $adds - $deds, 2));

        if ($netDue <= 0.0) {
            $status = 'WAIVED';
        } elseif ($paid >= $netDue) {
            $status = 'PAID';
        } elseif ($paid > 0.0) {
            $status = 'PARTIAL';
        } else {
            $status = 'UNPAID';
        }

        $pdo->prepare(
            'UPDATE fee_dues SET additions_amount = ?, deductions_amount = ?, paid_amount = ?, status = ? WHERE id = ?'
        )->execute([$adds, $deds, $paid, $status, $feeDueId]);
    }
}
