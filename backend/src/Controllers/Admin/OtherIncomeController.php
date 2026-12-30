<?php
declare(strict_types=1);

namespace VRTravels\Controllers\Admin;

use VRTravels\Config\Database;
use VRTravels\Support\AuditLogger;
use VRTravels\Support\HttpException;
use VRTravels\Support\Request;
use VRTravels\Support\Response;
use VRTravels\Support\Validator;

/**
 * Manages non-student "Other Income" entries (e.g. extra/private/charter trips).
 * Required fields: trip_description, amount.
 * Optional fields: vehicle_number, trip_kms, driver_name, party_name, reference_no, notes, income_date, payment_mode.
 */
final class OtherIncomeController
{
    public function list(Request $request): never
    {
        $from = $request->queryParam('from');
        $to = $request->queryParam('to');

        $where = ['1=1'];
        $params = [];
        if ($from !== null && $from !== '' && $to !== null && $to !== '') {
            $where[] = 'oi.income_date BETWEEN ? AND ?';
            $params[] = $from;
            $params[] = $to;
        }

        $pdo = Database::connection();
        $stmt = $pdo->prepare(
            'SELECT oi.*, u.display_name AS recorded_by_name
             FROM other_income oi
             LEFT JOIN users u ON u.id = oi.recorded_by
             WHERE ' . implode(' AND ', $where) . '
             ORDER BY oi.income_date DESC, oi.id DESC
             LIMIT 200'
        );
        $stmt->execute($params);

        $totalPosted = 0.0;
        $postedCount = 0;
        $items = [];
        foreach ($stmt->fetchAll() as $r) {
            $r['id'] = (int) $r['id'];
            $r['amount'] = round((float) $r['amount'], 2);
            $r['trip_kms'] = $r['trip_kms'] !== null ? round((float) $r['trip_kms'], 2) : null;
            if ($r['status'] === 'POSTED') {
                $totalPosted += $r['amount'];
                $postedCount++;
            }
            $items[] = $r;
        }

        Response::json([
            'items'        => $items,
            'total_posted' => round($totalPosted, 2),
            'posted_count' => $postedCount,
        ]);
    }

    public function create(Request $request): never
    {
        $b = $request->json();
        $description = Validator::requireString($b, 'trip_description', 'Trip description', 2, 255);
        $amount = Validator::requireAmount($b, 'amount', 'Income amount');
        $incomeDate = !empty($b['income_date'])
            ? Validator::requireDate($b, 'income_date', 'Trip date')
            : date('Y-m-d');
        $billingMonth = date('Y-m-01', strtotime($incomeDate));
        $modeInput = isset($b['payment_mode']) && trim((string) $b['payment_mode']) !== ''
            ? strtoupper(trim((string) $b['payment_mode']))
            : 'CASH';
        if (!in_array($modeInput, ['CASH', 'UPI', 'BANK_TRANSFER', 'CHEQUE'], true)) {
            throw new HttpException(422, 'Invalid payment mode.', 'VALIDATION_ERROR');
        }

        $tripKms = null;
        if (isset($b['trip_kms']) && trim((string) $b['trip_kms']) !== '') {
            if (!is_numeric($b['trip_kms']) || (float) $b['trip_kms'] < 0) {
                throw new HttpException(422, 'Trip KMs must be a valid non-negative number.', 'VALIDATION_ERROR');
            }
            $tripKms = round((float) $b['trip_kms'], 2);
        }

        $vehicleNumber = Validator::optionalString($b, 'vehicle_number', 50);
        $driverName = Validator::optionalString($b, 'driver_name', 120);
        $partyName = Validator::optionalString($b, 'party_name', 150);
        $referenceNo = Validator::optionalString($b, 'reference_no', 100);
        $notes = Validator::optionalString($b, 'notes', 500);
        $idempotencyKey = $request->idempotencyKey();

        $pdo = Database::connection();
        if ($idempotencyKey !== null) {
            $dup = $pdo->prepare('SELECT * FROM other_income WHERE idempotency_key = ? LIMIT 1');
            $dup->execute([$idempotencyKey]);
            if ($row = $dup->fetch()) {
                $row['id'] = (int) $row['id'];
                $row['amount'] = round((float) $row['amount'], 2);
                $row['trip_kms'] = $row['trip_kms'] !== null ? round((float) $row['trip_kms'], 2) : null;
                Response::json(['item' => $row, 'idempotent_replay' => true], 200, 'Other income already recorded');
            }
        }

        $pdo->prepare(
            "INSERT INTO other_income (
                idempotency_key, trip_description, amount, income_date, billing_month,
                payment_mode, vehicle_number, trip_kms, driver_name, party_name,
                reference_no, notes, status, recorded_by
             ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'POSTED', ?)"
        )->execute([
            $idempotencyKey,
            $description,
            $amount,
            $incomeDate,
            $billingMonth,
            $modeInput,
            $vehicleNumber,
            $tripKms,
            $driverName,
            $partyName,
            $referenceNo,
            $notes,
            (int) $request->auth['user_id'],
        ]);
        $id = (int) $pdo->lastInsertId();

        AuditLogger::log(
            (int) $request->auth['user_id'],
            'OTHER_INCOME_CREATED',
            'other_income',
            $id,
            null,
            [
                'trip_description' => $description,
                'amount'           => $amount,
                'vehicle_number'   => $vehicleNumber,
                'trip_kms'         => $tripKms,
                'driver_name'      => $driverName,
            ],
            $request->clientIp()
        );

        $stmt = $pdo->prepare('SELECT oi.*, u.display_name AS recorded_by_name FROM other_income oi LEFT JOIN users u ON u.id = oi.recorded_by WHERE oi.id = ?');
        $stmt->execute([$id]);
        $row = $stmt->fetch();
        $row['id'] = (int) $row['id'];
        $row['amount'] = round((float) $row['amount'], 2);
        $row['trip_kms'] = $row['trip_kms'] !== null ? round((float) $row['trip_kms'], 2) : null;

        Response::json(['item' => $row, 'idempotent_replay' => false], 201, 'Other income recorded');
    }

    public function void(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $reason = trim((string) ($request->json()['reason'] ?? ''));
        if ($reason === '') {
            throw new HttpException(422, 'Void reason is required.', 'VALIDATION_ERROR');
        }

        $pdo = Database::connection();
        $stmt = $pdo->prepare('SELECT status, amount FROM other_income WHERE id = ? LIMIT 1');
        $stmt->execute([$id]);
        $existing = $stmt->fetch();
        if (!$existing) {
            throw new HttpException(404, 'Other income entry not found.', 'NOT_FOUND');
        }
        if ($existing['status'] === 'VOIDED') {
            throw new HttpException(409, 'Entry is already voided.', 'ALREADY_VOIDED');
        }

        $pdo->prepare(
            "UPDATE other_income SET status = 'VOIDED', void_reason = ?, voided_by = ?, voided_at = NOW() WHERE id = ?"
        )->execute([$reason, (int) $request->auth['user_id'], $id]);

        AuditLogger::log(
            (int) $request->auth['user_id'],
            'OTHER_INCOME_VOIDED',
            'other_income',
            $id,
            ['status' => 'POSTED'],
            ['status' => 'VOIDED', 'reason' => $reason],
            $request->clientIp()
        );

        Response::json(null, 200, 'Other income entry voided');
    }
}
