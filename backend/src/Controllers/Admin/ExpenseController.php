<?php
declare(strict_types=1);

namespace VRTravels\Controllers\Admin;

use VRTravels\Config\Database;
use VRTravels\Support\AuditLogger;
use VRTravels\Support\FileStorage;
use VRTravels\Support\HttpException;
use VRTravels\Support\Request;
use VRTravels\Support\Response;
use VRTravels\Support\Validator;

final class ExpenseController
{
    public function categories(Request $request): never
    {
        $rows = Database::connection()
            ->query('SELECT id, code, name, is_active FROM expense_categories ORDER BY name ASC')
            ->fetchAll();
        Response::json(['items' => $rows]);
    }

    public function createCategory(Request $request): never
    {
        $b = $request->json();
        $code = strtoupper(preg_replace('/[^A-Z0-9_]/i', '_', Validator::requireString($b, 'code', 'Category code', 2, 40)) ?? '');
        $name = Validator::requireString($b, 'name', 'Category name', 2, 100);
        $pdo = Database::connection();
        $pdo->prepare('INSERT INTO expense_categories (code, name, is_active) VALUES (?, ?, 1)')->execute([$code, $name]);
        Response::json(['id' => (int) $pdo->lastInsertId()], 201, 'Category created');
    }

    public function list(Request $request): never
    {
        $from = $request->queryParam('from', date('Y-m-01'));
        $to = $request->queryParam('to', date('Y-m-t'));
        $catId = $request->queryParam('category_id');
        $busId = $request->queryParam('bus_id');

        $where = ['e.expense_date BETWEEN ? AND ?'];
        $params = [$from, $to];
        if ($catId !== null && is_numeric($catId)) {
            $where[] = 'e.category_id = ?';
            $params[] = (int) $catId;
        }
        if ($busId !== null && is_numeric($busId)) {
            $where[] = 'e.bus_id = ?';
            $params[] = (int) $busId;
        }

        $stmt = Database::connection()->prepare(
            'SELECT e.*, c.name AS category_name, c.code AS category_code,
                    b.bus_code, b.registration_no, u.display_name AS recorded_by_name
             FROM expenses e
             INNER JOIN expense_categories c ON c.id = e.category_id
             LEFT JOIN buses b ON b.id = e.bus_id
             LEFT JOIN users u ON u.id = e.recorded_by
             WHERE ' . implode(' AND ', $where) . '
             ORDER BY e.expense_date DESC, e.id DESC'
        );
        $stmt->execute($params);
        $totalPosted = 0.0;
        $items = [];
        foreach ($stmt->fetchAll() as $r) {
            $r['id'] = (int) $r['id'];
            $r['category_id'] = (int) $r['category_id'];
            $r['bus_id'] = $r['bus_id'] !== null ? (int) $r['bus_id'] : null;
            $r['amount'] = round((float) $r['amount'], 2);
            $r['attachment_url'] = !empty($r['bill_attachment_path']) ? "/files/expense-bill/{$r['id']}" : null;
            if ($r['status'] === 'POSTED') {
                $totalPosted += $r['amount'];
            }
            $items[] = $r;
        }

        Response::json([
            'items'        => $items,
            'total_posted' => round($totalPosted, 2),
            'period'       => ['from' => $from, 'to' => $to],
        ]);
    }

    public function create(Request $request): never
    {
        $b = $request->json();
        $categoryId = Validator::requirePositiveInt($b, 'category_id', 'Expense category');
        $title = Validator::requireString($b, 'title', 'Title', 2, 180);
        $amount = Validator::requireAmount($b, 'amount', 'Amount');
        $expenseDate = !empty($b['expense_date']) ? Validator::requireDate($b, 'expense_date', 'Expense date') : date('Y-m-d');
        $billingMonth = date('Y-m-01', strtotime($expenseDate));
        $mode = Validator::requireEnum($b, 'payment_mode', 'Payment mode', ['CASH', 'UPI', 'BANK_TRANSFER', 'CHEQUE']);
        $busId = isset($b['bus_id']) && is_numeric($b['bus_id']) && (int) $b['bus_id'] > 0 ? (int) $b['bus_id'] : null;
        $idempotencyKey = $request->idempotencyKey();

        $pdo = Database::connection();
        if ($idempotencyKey !== null) {
            $dup = $pdo->prepare('SELECT * FROM expenses WHERE idempotency_key = ? LIMIT 1');
            $dup->execute([$idempotencyKey]);
            if ($row = $dup->fetch()) {
                $row['amount'] = (float) $row['amount'];
                Response::json(['expense' => $row, 'idempotent_replay' => true], 200, 'Expense already recorded');
            }
        }

        $pdo->prepare(
            "INSERT INTO expenses (category_id, bus_id, idempotency_key, title, vendor_name, amount, expense_date, billing_month, payment_mode, reference_no, notes, status, recorded_by)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'POSTED', ?)"
        )->execute([
            $categoryId,
            $busId,
            $idempotencyKey,
            $title,
            Validator::optionalString($b, 'vendor_name', 150),
            $amount,
            $expenseDate,
            $billingMonth,
            $mode,
            Validator::optionalString($b, 'reference_no', 100),
            Validator::optionalString($b, 'notes', 500),
            (int) $request->auth['user_id'],
        ]);
        $id = (int) $pdo->lastInsertId();

        AuditLogger::log((int) $request->auth['user_id'], 'EXPENSE_CREATED', 'expense', $id, null, [
            'title' => $title, 'amount' => $amount, 'category_id' => $categoryId,
        ], $request->clientIp());

        $stmt = $pdo->prepare('SELECT * FROM expenses WHERE id = ?');
        $stmt->execute([$id]);
        $row = $stmt->fetch();
        $row['amount'] = (float) $row['amount'];

        Response::json(['expense' => $row, 'idempotent_replay' => false], 201, 'Expense logged');
    }

    public function void(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $reason = trim((string) ($request->json()['reason'] ?? ''));
        if ($reason === '') {
            throw new HttpException(422, 'Void reason is required.', 'VALIDATION_ERROR');
        }
        $pdo = Database::connection();
        $stmt = $pdo->prepare('SELECT status, amount FROM expenses WHERE id = ? LIMIT 1');
        $stmt->execute([$id]);
        $ex = $stmt->fetch();
        if (!$ex) {
            throw new HttpException(404, 'Expense not found.', 'NOT_FOUND');
        }
        if ($ex['status'] === 'VOIDED') {
            throw new HttpException(409, 'Expense is already voided.', 'ALREADY_VOIDED');
        }

        $pdo->prepare("UPDATE expenses SET status = 'VOIDED', void_reason = ?, voided_by = ?, voided_at = NOW() WHERE id = ?")
            ->execute([$reason, (int) $request->auth['user_id'], $id]);

        AuditLogger::log((int) $request->auth['user_id'], 'EXPENSE_VOIDED', 'expense', $id, ['status' => 'POSTED'], ['status' => 'VOIDED', 'reason' => $reason], $request->clientIp());
        Response::json(null, 200, 'Expense voided');
    }

    public function uploadAttachment(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        if (!isset($_FILES['file'])) {
            throw new HttpException(422, 'Upload bill file under key "file".', 'VALIDATION_ERROR');
        }
        $rel = FileStorage::storeUpload($_FILES['file'], 'bills', false);
        Database::connection()->prepare('UPDATE expenses SET bill_attachment_path = ? WHERE id = ?')->execute([$rel, $id]);
        Response::json(['attachment_url' => "/files/expense-bill/{$id}"], 200, 'Bill attachment uploaded');
    }
}
