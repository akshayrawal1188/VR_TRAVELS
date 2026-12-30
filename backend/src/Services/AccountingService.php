<?php
declare(strict_types=1);

namespace VRTravels\Services;

use VRTravels\Config\Database;

final class AccountingService
{
    /**
     * Consolidated KPIs covering fees, additions, deductions, refunds, voids, expenses & net surplus.
     *
     * @return array<string, mixed>
     */
    public function summary(string $fromDate, string $toDate, ?int $tripId = null, ?int $busId = null): array
    {
        $pdo = Database::connection();

        // Fee payments & refunds (cash basis within date range)
        $payWhere = ['p.payment_date BETWEEN ? AND ?'];
        $payParams = [$fromDate, $toDate];
        if ($tripId !== null) {
            $payWhere[] = 'EXISTS (SELECT 1 FROM student_trip_assignments sta WHERE sta.student_id = p.student_id AND sta.trip_id = ? AND sta.is_active = 1)';
            $payParams[] = $tripId;
        }
        $paySql = 'SELECT
                COALESCE(SUM(CASE WHEN p.status = \'POSTED\' AND p.entry_kind = \'PAYMENT\' THEN p.amount ELSE 0 END), 0) AS gross_collected,
                COALESCE(SUM(CASE WHEN p.status = \'POSTED\' AND p.entry_kind = \'REFUND\'  THEN p.amount ELSE 0 END), 0) AS refunds,
                COALESCE(SUM(CASE WHEN p.status = \'VOIDED\' THEN p.amount ELSE 0 END), 0) AS voided_amount,
                SUM(CASE WHEN p.status = \'VOIDED\' THEN 1 ELSE 0 END) AS voided_count,
                SUM(CASE WHEN p.status = \'POSTED\' AND p.entry_kind = \'PAYMENT\' THEN 1 ELSE 0 END) AS payment_count
            FROM fee_payments p
            INNER JOIN students s ON s.id = p.student_id
            WHERE ' . implode(' AND ', $payWhere);
        $pStmt = $pdo->prepare($paySql);
        $pStmt->execute($payParams);
        $pRow = $pStmt->fetch() ?: [];

        $grossCollected = round((float) ($pRow['gross_collected'] ?? 0), 2);
        $refunds = round((float) ($pRow['refunds'] ?? 0), 2);
        $studentFeeNet = round($grossCollected - $refunds, 2);

        // Other Income (extra / private trips — posted entries in date range)
        $hasOtherIncome = $this->hasOtherIncomeTable($pdo);
        $otherIncomeTotal = 0.0;
        $otherIncomeCount = 0;
        $voidedOtherIncomeAmt = 0.0;
        $includeOtherIncome = $hasOtherIncome && $tripId === null && $busId === null;
        if ($includeOtherIncome) {
            $oiStmt = $pdo->prepare(
                "SELECT
                    COALESCE(SUM(CASE WHEN status = 'POSTED' THEN amount ELSE 0 END), 0) AS total_other,
                    COALESCE(SUM(CASE WHEN status = 'VOIDED' THEN amount ELSE 0 END), 0) AS voided_other,
                    SUM(CASE WHEN status = 'POSTED' THEN 1 ELSE 0 END) AS other_count
                 FROM other_income
                 WHERE income_date BETWEEN ? AND ?"
            );
            $oiStmt->execute([$fromDate, $toDate]);
            $oiRow = $oiStmt->fetch() ?: [];
            $otherIncomeTotal = round((float) ($oiRow['total_other'] ?? 0), 2);
            $otherIncomeCount = (int) ($oiRow['other_count'] ?? 0);
            $voidedOtherIncomeAmt = round((float) ($oiRow['voided_other'] ?? 0), 2);
        }

        // Combined net income from student fees + other income
        $netFeeCollected = round($studentFeeNet + $otherIncomeTotal, 2);

        // Payment mode breakdown (student fee payments + other income)
        $modeSql = 'SELECT p.payment_mode, COALESCE(SUM(p.amount), 0) AS total
            FROM fee_payments p
            INNER JOIN students s ON s.id = p.student_id
            WHERE p.status = \'POSTED\' AND p.entry_kind = \'PAYMENT\' AND ' . implode(' AND ', $payWhere) . '
            GROUP BY p.payment_mode';
        $mStmt = $pdo->prepare($modeSql);
        $mStmt->execute($payParams);
        $byMode = [];
        foreach ($mStmt->fetchAll() as $m) {
            $byMode[(string) $m['payment_mode']] = round((float) $m['total'], 2);
        }
        if ($includeOtherIncome) {
            $oiModeStmt = $pdo->prepare(
                "SELECT payment_mode, COALESCE(SUM(amount), 0) AS total
                 FROM other_income
                 WHERE status = 'POSTED' AND income_date BETWEEN ? AND ?
                 GROUP BY payment_mode"
            );
            $oiModeStmt->execute([$fromDate, $toDate]);
            foreach ($oiModeStmt->fetchAll() as $m) {
                $mk = (string) $m['payment_mode'];
                $byMode[$mk] = round(($byMode[$mk] ?? 0.0) + (float) $m['total'], 2);
            }
        }

        // Adjustments (additions/fines & deductions/concessions)
        $adjStmt = $pdo->prepare(
            "SELECT
                COALESCE(SUM(CASE WHEN adjustment_type LIKE 'ADDITION_%'  THEN amount ELSE 0 END), 0) AS total_additions,
                COALESCE(SUM(CASE WHEN adjustment_type LIKE 'DEDUCTION_%' THEN amount ELSE 0 END), 0) AS total_deductions
             FROM fee_adjustments
             WHERE status = 'POSTED' AND effective_date BETWEEN ? AND ?"
        );
        $adjStmt->execute([$fromDate, $toDate]);
        $aRow = $adjStmt->fetch() ?: [];
        $totalAdditions = round((float) ($aRow['total_additions'] ?? 0), 2);
        $totalDeductions = round((float) ($aRow['total_deductions'] ?? 0), 2);

        // Accrued dues in range (billing months overlapping fromDate..toDate)
        $fromMonth = date('Y-m-01', strtotime($fromDate));
        $toMonth = date('Y-m-01', strtotime($toDate));
        $duesStmt = $pdo->prepare(
            "SELECT
                COALESCE(SUM(fd.base_amount), 0) AS base_billed,
                COALESCE(SUM(fd.additions_amount), 0) AS due_additions,
                COALESCE(SUM(fd.deductions_amount), 0) AS due_deductions,
                COALESCE(SUM(GREATEST(0, (fd.base_amount + fd.additions_amount - fd.deductions_amount) - fd.paid_amount)), 0) AS pending_dues
             FROM fee_dues fd
             INNER JOIN students s ON s.id = fd.student_id AND s.admission_status = 'APPROVED'
             WHERE fd.billing_month BETWEEN ? AND ?"
        );
        $duesStmt->execute([$fromMonth, $toMonth]);
        $dRow = $duesStmt->fetch() ?: [];
        $baseBilled = round((float) ($dRow['base_billed'] ?? 0), 2);
        $pendingDues = round((float) ($dRow['pending_dues'] ?? 0), 2);

        // Expenses
        $expWhere = ['e.expense_date BETWEEN ? AND ?'];
        $expParams = [$fromDate, $toDate];
        if ($busId !== null) {
            $expWhere[] = 'e.bus_id = ?';
            $expParams[] = $busId;
        }
        $expStmt = $pdo->prepare(
            'SELECT
                COALESCE(SUM(CASE WHEN e.status = \'POSTED\' THEN e.amount ELSE 0 END), 0) AS total_expenses,
                COALESCE(SUM(CASE WHEN e.status = \'VOIDED\' THEN e.amount ELSE 0 END), 0) AS voided_expenses,
                SUM(CASE WHEN e.status = \'POSTED\' THEN 1 ELSE 0 END) AS expense_count
             FROM expenses e
             WHERE ' . implode(' AND ', $expWhere)
        );
        $expStmt->execute($expParams);
        $eRow = $expStmt->fetch() ?: [];
        $totalExpenses = round((float) ($eRow['total_expenses'] ?? 0), 2);

        // Expenses by category
        $catStmt = $pdo->prepare(
            'SELECT c.id, c.code, c.name, COALESCE(SUM(e.amount), 0) AS total
             FROM expenses e
             INNER JOIN expense_categories c ON c.id = e.category_id
             WHERE e.status = \'POSTED\' AND ' . implode(' AND ', $expWhere) . '
             GROUP BY c.id, c.code, c.name
             ORDER BY total DESC'
        );
        $catStmt->execute($expParams);
        $expenseByCategory = array_map(static fn(array $r) => [
            'category_id' => (int) $r['id'],
            'code'        => (string) $r['code'],
            'name'        => (string) $r['name'],
            'total'       => round((float) $r['total'], 2),
        ], $catStmt->fetchAll());

        // Per-bus expenses
        $busStmt = $pdo->prepare(
            "SELECT COALESCE(b.bus_code, 'GENERAL') AS bus_code,
                    COALESCE(b.registration_no, 'Unassigned / Office') AS registration_no,
                    COALESCE(SUM(e.amount), 0) AS total
             FROM expenses e
             LEFT JOIN buses b ON b.id = e.bus_id
             WHERE e.status = 'POSTED' AND e.expense_date BETWEEN ? AND ?
             GROUP BY b.id, b.bus_code, b.registration_no
             ORDER BY total DESC"
        );
        $busStmt->execute([$fromDate, $toDate]);
        $expenseByBus = array_map(static fn(array $r) => [
            'bus_code'        => (string) $r['bus_code'],
            'registration_no' => (string) $r['registration_no'],
            'total'           => round((float) $r['total'], 2),
        ], $busStmt->fetchAll());

        // Trip-wise collections
        $tripCollStmt = $pdo->prepare(
            "SELECT COALESCE(t.trip_name, 'Unassigned') AS trip_name,
                    COALESCE(SUM(CASE WHEN p.entry_kind = 'PAYMENT' THEN p.amount ELSE -p.amount END), 0) AS total
             FROM fee_payments p
             INNER JOIN students s ON s.id = p.student_id
             LEFT JOIN student_trip_assignments sta ON sta.student_id = s.id AND sta.is_active = 1
             LEFT JOIN trips t ON t.id = sta.trip_id
             WHERE p.status = 'POSTED' AND p.payment_date BETWEEN ? AND ?
             GROUP BY t.id, t.trip_name
             ORDER BY total DESC"
        );
        $tripCollStmt->execute([$fromDate, $toDate]);
        $collectionByTrip = array_map(static fn(array $r) => [
            'trip_name' => (string) $r['trip_name'],
            'total'     => round((float) $r['total'], 2),
        ], $tripCollStmt->fetchAll());

        return [
            'period' => ['from' => $fromDate, 'to' => $toDate],
            'kpis'   => [
                'gross_fee_collected'     => $grossCollected,
                'total_refunds'           => $refunds,
                'student_fee_net'         => $studentFeeNet,
                'other_income_total'      => $otherIncomeTotal,
                'other_income_count'      => $otherIncomeCount,
                'total_income'            => $netFeeCollected,
                'net_fee_collected'       => $netFeeCollected,
                'total_additions'         => $totalAdditions,
                'total_deductions'        => $totalDeductions,
                'base_billed'             => $baseBilled,
                'pending_dues'            => $pendingDues,
                'total_expenses'          => $totalExpenses,
                'net_surplus'             => round($netFeeCollected - $totalExpenses, 2),
                'payment_count'           => (int) ($pRow['payment_count'] ?? 0),
                'expense_count'           => (int) ($eRow['expense_count'] ?? 0),
                'voided_fee_count'        => (int) ($pRow['voided_count'] ?? 0),
                'voided_fee_amount'       => round((float) ($pRow['voided_amount'] ?? 0), 2),
                'voided_expense_amt'      => round((float) ($eRow['voided_expenses'] ?? 0), 2),
                'voided_other_income_amt' => $voidedOtherIncomeAmt,
            ],
            'collection_by_mode'  => $byMode,
            'collection_by_trip'  => $collectionByTrip,
            'expense_by_category' => $expenseByCategory,
            'expense_by_bus'      => $expenseByBus,
        ];
    }

    /**
     * Unified chronological cashbook ledger (IN = fee payments, OUT = refunds & expenses) with running balance.
     *
     * @return list<array<string, mixed>>
     */
    public function ledger(string $fromDate, string $toDate, ?string $flowFilter = null): array
    {
        $pdo = Database::connection();

        $otherIncomeUnion = '';
        $params = [$fromDate, $toDate, $fromDate, $toDate];
        if ($this->hasOtherIncomeTable($pdo)) {
            $otherIncomeUnion = "
            UNION ALL

            SELECT
                oi.income_date AS txn_date,
                oi.created_at,
                'IN' AS flow,
                'OTHER_INCOME' AS category,
                COALESCE(NULLIF(oi.party_name, ''), oi.trip_description) AS party,
                COALESCE(NULLIF(oi.reference_no, ''), CONCAT('INC-', oi.id)) AS ref_no,
                oi.payment_mode,
                oi.amount,
                CONCAT_WS(' · ', oi.trip_description, NULLIF(oi.vehicle_number, ''),
                    CASE WHEN oi.trip_kms IS NOT NULL THEN CONCAT(oi.trip_kms, ' km') ELSE NULL END,
                    NULLIF(oi.driver_name, '')) AS notes
            FROM other_income oi
            WHERE oi.status = 'POSTED' AND oi.income_date BETWEEN ? AND ?
            ";
            $params[] = $fromDate;
            $params[] = $toDate;
        }

        $sql = "
            SELECT
                p.payment_date AS txn_date,
                p.created_at,
                CASE WHEN p.entry_kind = 'PAYMENT' THEN 'IN' ELSE 'OUT' END AS flow,
                CASE WHEN p.entry_kind = 'PAYMENT' THEN 'FEE_PAYMENT' ELSE 'FEE_REFUND' END AS category,
                CONCAT(s.full_name, ' (', s.student_code, ')') AS party,
                p.receipt_no AS ref_no,
                p.payment_mode,
                p.amount,
                p.remarks AS notes
            FROM fee_payments p
            INNER JOIN students s ON s.id = p.student_id
            WHERE p.status = 'POSTED' AND p.payment_date BETWEEN ? AND ?

            UNION ALL

            SELECT
                e.expense_date AS txn_date,
                e.created_at,
                'OUT' AS flow,
                c.name AS category,
                COALESCE(e.vendor_name, e.title) AS party,
                COALESCE(e.reference_no, CONCAT('EXP-', e.id)) AS ref_no,
                e.payment_mode,
                e.amount,
                e.title AS notes
            FROM expenses e
            INNER JOIN expense_categories c ON c.id = e.category_id
            WHERE e.status = 'POSTED' AND e.expense_date BETWEEN ? AND ?
            {$otherIncomeUnion}
            ORDER BY txn_date ASC, created_at ASC
        ";
        $stmt = $pdo->prepare($sql);
        $stmt->execute($params);
        $rows = $stmt->fetchAll();

        $balance = 0.0;
        $ledger = [];
        foreach ($rows as $row) {
            $amt = round((float) $row['amount'], 2);
            $balance += $row['flow'] === 'IN' ? $amt : -$amt;
            $item = [
                'txn_date'        => (string) $row['txn_date'],
                'flow'            => (string) $row['flow'],
                'category'        => (string) $row['category'],
                'party'           => (string) $row['party'],
                'ref_no'          => (string) $row['ref_no'],
                'payment_mode'    => (string) $row['payment_mode'],
                'amount'          => $amt,
                'notes'           => (string) ($row['notes'] ?? ''),
                'running_balance' => round($balance, 2),
            ];
            if ($flowFilter === null || $flowFilter === '' || strtoupper($flowFilter) === $item['flow']) {
                $ledger[] = $item;
            }
        }
        return array_reverse($ledger);
    }

    /**
     * Monthly income vs. expense series for charts.
     *
     * @return list<array{month: string, label: string, collected: float, expenses: float, net: float}>
     */
    public function monthlyChart(int $year): array
    {
        $pdo = Database::connection();
        $incomeStmt = $pdo->prepare(
            "SELECT DATE_FORMAT(p.payment_date, '%Y-%m') AS ym,
                    COALESCE(SUM(CASE WHEN p.entry_kind = 'PAYMENT' THEN p.amount ELSE -p.amount END), 0) AS total
             FROM fee_payments p
             INNER JOIN students s ON s.id = p.student_id
             WHERE p.status = 'POSTED' AND YEAR(p.payment_date) = ?
             GROUP BY ym"
        );
        $incomeStmt->execute([$year]);
        $incomeMap = [];
        foreach ($incomeStmt->fetchAll() as $r) {
            $incomeMap[(string) $r['ym']] = round((float) $r['total'], 2);
        }

        $expStmt = $pdo->prepare(
            "SELECT DATE_FORMAT(expense_date, '%Y-%m') AS ym, COALESCE(SUM(amount), 0) AS total
             FROM expenses
             WHERE status = 'POSTED' AND YEAR(expense_date) = ?
             GROUP BY ym"
        );
        $expStmt->execute([$year]);
        $expMap = [];
        foreach ($expStmt->fetchAll() as $r) {
            $expMap[(string) $r['ym']] = round((float) $r['total'], 2);
        }

        $otherIncomeMap = [];
        if ($this->hasOtherIncomeTable($pdo)) {
            $oiChartStmt = $pdo->prepare(
                "SELECT DATE_FORMAT(income_date, '%Y-%m') AS ym, COALESCE(SUM(amount), 0) AS total
                 FROM other_income
                 WHERE status = 'POSTED' AND YEAR(income_date) = ?
                 GROUP BY ym"
            );
            $oiChartStmt->execute([$year]);
            foreach ($oiChartStmt->fetchAll() as $r) {
                $otherIncomeMap[(string) $r['ym']] = round((float) $r['total'], 2);
            }
        }

        $series = [];
        for ($m = 1; $m <= 12; $m++) {
            $ym = sprintf('%04d-%02d', $year, $m);
            $feeCol = $incomeMap[$ym] ?? 0.0;
            $otherCol = $otherIncomeMap[$ym] ?? 0.0;
            $col = round($feeCol + $otherCol, 2);
            $exp = $expMap[$ym] ?? 0.0;
            $series[] = [
                'month'             => $ym,
                'label'             => date('M', mktime(0, 0, 0, $m, 1, $year)),
                'student_collected' => $feeCol,
                'other_income'      => $otherCol,
                'collected'         => $col,
                'expenses'          => $exp,
                'net'               => round($col - $exp, 2),
            ];
        }
        return $series;
    }

    private function hasOtherIncomeTable(\PDO $pdo): bool
    {
        try {
            $stmt = $pdo->query("SHOW TABLES LIKE 'other_income'");
            return $stmt !== false && $stmt->fetchColumn() !== false;
        } catch (\Throwable) {
            return false;
        }
    }
}
