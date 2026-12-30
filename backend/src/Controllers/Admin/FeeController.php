<?php
declare(strict_types=1);

namespace VRTravels\Controllers\Admin;

use VRTravels\Config\Database;
use VRTravels\Services\FeeService;
use VRTravels\Services\ReceiptPdfService;
use VRTravels\Support\Request;
use VRTravels\Support\Response;

final class FeeController
{
    public function __construct(
        private readonly FeeService $fees = new FeeService(),
        private readonly ReceiptPdfService $receipts = new ReceiptPdfService()
    ) {}

    public function generateDues(Request $request): never
    {
        $body = $request->json();
        $month = (string) ($body['billing_month'] ?? date('Y-m'));
        $dueDay = isset($body['due_day']) && is_numeric($body['due_day']) ? (int) $body['due_day'] : null;
        $res = $this->fees->generateMonthlyDues($month, $dueDay);
        Response::json($res, 200, "Generated {$res['created']} due(s)");
    }

    public function studentFees(Request $request): never
    {
        $studentId = (int) ($request->params['id'] ?? 0);
        Response::json($this->fees->getStudentFeeOverview($studentId));
    }

    public function recentPayments(Request $request): never
    {
        $limit = max(1, min(200, (int) $request->queryParam('limit', '50')));
        $stmt = Database::connection()->prepare(
            "SELECT p.id, p.receipt_no, p.student_id, s.student_code, s.full_name, s.department,
                    s.admission_status AS student_status,
                    p.entry_kind, p.amount, p.payment_date, p.payment_mode, p.reference_no,
                    p.remarks, p.status, p.void_reason, fd.billing_month
             FROM fee_payments p
             INNER JOIN students s ON s.id = p.student_id
             LEFT JOIN fee_dues fd ON fd.id = p.fee_due_id
             ORDER BY p.payment_date DESC, p.id DESC
             LIMIT ?"
        );
        $stmt->bindValue(1, $limit, \PDO::PARAM_INT);
        $stmt->execute();
        $rows = array_map(static function (array $r): array {
            $r['id'] = (int) $r['id'];
            $r['student_id'] = (int) $r['student_id'];
            $r['amount'] = (float) $r['amount'];
            return $r;
        }, $stmt->fetchAll());
        Response::json(['items' => $rows]);
    }

    public function recordPayment(Request $request): never
    {
        $res = $this->fees->recordPayment(
            $request->json(),
            (int) $request->auth['user_id'],
            $request->idempotencyKey(),
            $request->clientIp()
        );
        $count = (int) ($res['count'] ?? 1);
        $msg = !empty($res['idempotent_replay'])
            ? 'Payment already recorded'
            : ($count > 1 ? "Recorded {$count} monthly fee payment(s)" : 'Fee payment recorded');
        Response::json($res, !empty($res['idempotent_replay']) ? 200 : 201, $msg);
    }

    public function voidPayment(Request $request): never
    {
        $paymentId = (int) ($request->params['id'] ?? 0);
        $reason = (string) ($request->json()['reason'] ?? '');
        $this->fees->voidPayment($paymentId, $reason, (int) $request->auth['user_id'], $request->clientIp());
        Response::json(null, 200, 'Payment voided');
    }

    public function createAdjustment(Request $request): never
    {
        $res = $this->fees->createAdjustment($request->json(), (int) $request->auth['user_id'], $request->clientIp());
        Response::json($res, 201, 'Fee adjustment recorded');
    }

    public function receiptPdf(Request $request): never
    {
        $paymentId = (int) ($request->params['paymentId'] ?? 0);
        $res = $this->receipts->renderReceipt($paymentId, null);
        Response::binary($res['content'], $res['mime'], $res['filename'], false);
    }
}
