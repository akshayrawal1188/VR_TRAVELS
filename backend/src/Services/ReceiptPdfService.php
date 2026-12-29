<?php
declare(strict_types=1);

namespace VRTravels\Services;

use VRTravels\Config\Database;
use VRTravels\Config\Env;
use VRTravels\Support\Currency;
use VRTravels\Support\HttpException;

final class ReceiptPdfService
{
    /**
     * Generates a branded VR Travels payment receipt PDF using Dompdf if installed,
     * otherwise outputs a clean print-ready HTML receipt so dev setups never crash.
     *
     * @return array{content: string, mime: string, filename: string, payment: array<string, mixed>}
     */
    public function renderReceipt(int $paymentId, ?int $enforceStudentId = null): array
    {
        $pdo = Database::connection();
        $stmt = $pdo->prepare(
            "SELECT p.*, s.student_code, s.full_name, s.department, s.phone_number,
                    s.father_mobile_no, s.address, fd.billing_month,
                    rs.form_option_label AS stop_label, t.trip_name,
                    u.display_name AS collected_by_name
             FROM fee_payments p
             INNER JOIN students s ON s.id = p.student_id
             LEFT JOIN fee_dues fd ON fd.id = p.fee_due_id
             LEFT JOIN student_trip_assignments sta ON sta.student_id = s.id AND sta.is_active = 1
             LEFT JOIN route_stops rs ON rs.id = sta.route_stop_id
             LEFT JOIN trips t ON t.id = sta.trip_id
             LEFT JOIN users u ON u.id = p.collected_by
             WHERE p.id = ?
             LIMIT 1"
        );
        $stmt->execute([$paymentId]);
        $row = $stmt->fetch();

        if (!$row) {
            throw new HttpException(404, 'Receipt not found.', 'NOT_FOUND');
        }
        if ($enforceStudentId !== null && (int) $row['student_id'] !== $enforceStudentId) {
            throw new HttpException(403, 'You can only download your own fee receipts.', 'FORBIDDEN');
        }

        $agencyName = Env::get('AGENCY_NAME', 'VR Travels');
        $settingsRows = $pdo->query("SELECT setting_key, setting_value FROM app_settings")->fetchAll();
        $settings = [];
        foreach ($settingsRows as $sr) {
            $settings[(string) $sr['setting_key']] = (string) ($sr['setting_value'] ?? '');
        }
        $currency = $settings['currency_symbol'] ?? '₹';
        $agencyPhone = $settings['agency_phone'] ?? '';
        $agencyAddress = $settings['agency_address'] ?? '';

        $html = $this->buildReceiptHtml($row, $settings['agency_name'] ?: $agencyName, $agencyPhone, $agencyAddress, $currency);
        $safeReceipt = preg_replace('/[^A-Za-z0-9_-]/', '-', (string) $row['receipt_no']) ?: "receipt-{$paymentId}";

        if (class_exists(\Dompdf\Dompdf::class)) {
            $dompdf = new \Dompdf\Dompdf([
                'isRemoteEnabled' => false,
                'defaultFont'     => 'DejaVu Sans',
            ]);
            $dompdf->loadHtml($html, 'UTF-8');
            $dompdf->setPaper('A4', 'portrait');
            $dompdf->render();
            return [
                'content'  => $dompdf->output(),
                'mime'     => 'application/pdf',
                'filename' => "VR-Travels-{$safeReceipt}.pdf",
                'payment'  => $row,
            ];
        }

        return [
            'content'  => $html,
            'mime'     => 'text/html; charset=utf-8',
            'filename' => "VR-Travels-{$safeReceipt}.html",
            'payment'  => $row,
        ];
    }

    /** @param array<string, mixed> $r */
    private function buildReceiptHtml(array $r, string $agencyName, string $agencyPhone, string $agencyAddress, string $currency): string
    {
        $e = static fn(mixed $v): string => htmlspecialchars((string) ($v ?? '—'), ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
        $amount = (float) $r['amount'];
        $amountFmt = number_format($amount, 2);
        $amountWords = Currency::inrWords($amount);
        $monthLabel = !empty($r['billing_month']) ? date('F Y', strtotime((string) $r['billing_month'])) : 'On Account / Advance';
        $voidBanner = $r['status'] === 'VOIDED'
            ? '<div style="background:#FEE2E2;color:#991B1B;border:1px solid #DC2626;padding:10px;text-align:center;font-weight:bold;margin-bottom:14px;">VOIDED RECEIPT — ' . $e($r['void_reason']) . '</div>'
            : '';

        return <<<HTML
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<style>
  body { font-family: 'DejaVu Sans', Arial, sans-serif; color: #1E293B; font-size: 12px; margin: 28px; }
  .card { border: 2px solid #365F66; border-radius: 8px; padding: 22px; }
  .header { border-bottom: 3px solid #DB9409; padding-bottom: 12px; margin-bottom: 16px; }
  .brand { font-size: 24px; font-weight: bold; color: #365F66; margin: 0; }
  .tagline { font-size: 11px; color: #64748B; margin: 3px 0 0 0; }
  .badge { background: #FAEFDA; color: #92400E; padding: 4px 10px; border-radius: 4px; font-weight: bold; font-size: 11px; display: inline-block; }
  table { width: 100%; border-collapse: collapse; margin-top: 10px; }
  td, th { padding: 7px 9px; text-align: left; border: 1px solid #CBD5E1; vertical-align: top; }
  th { background: #365F66; color: #FFFFFF; font-size: 11px; }
  .meta-table td { border: none; padding: 4px 0; }
  .amount-box { background: #FAEFDA; border: 1px solid #DB9409; padding: 12px; margin-top: 14px; }
  .amount-big { font-size: 18px; font-weight: bold; color: #365F66; }
  .footer { margin-top: 28px; font-size: 10px; color: #64748B; border-top: 1px dashed #CBD5E1; padding-top: 10px; }
</style>
</head>
<body>
<div class="card">
  {$voidBanner}
  <div class="header">
    <table class="meta-table">
      <tr>
        <td style="width:65%;">
          <div class="brand">{$e($agencyName)}</div>
          <div class="tagline">College Student Bus Transportation Service</div>
          <div class="tagline">{$e($agencyAddress)} {$e($agencyPhone)}</div>
        </td>
        <td style="width:35%; text-align:right;">
          <div class="badge">PAYMENT RECEIPT</div>
          <div style="margin-top:6px;"><strong>Receipt No:</strong> {$e($r['receipt_no'])}</div>
          <div><strong>Date:</strong> {$e(date('d M Y', strtotime((string) $r['payment_date'])))}</div>
        </td>
      </tr>
    </table>
  </div>

  <div style="background:#F1F5F9;border-left:4px solid #365F66;padding:10px 12px;margin-bottom:12px;font-size:13px;">
    <strong>Received from:</strong> {$e($r['full_name'])} &nbsp;({$e($r['student_code'])})
  </div>

  <table>
    <tr>
      <th colspan="4">Student Details</th>
    </tr>
    <tr>
      <td style="width:20%;"><strong>Student Name</strong></td>
      <td style="width:30%;font-weight:bold;color:#1E293B;">{$e($r['full_name'])}</td>
      <td style="width:20%;"><strong>Student ID</strong></td>
      <td style="width:30%;">{$e($r['student_code'])}</td>
    </tr>
    <tr>
      <td><strong>Department</strong></td>
      <td>{$e($r['department'])}</td>
      <td><strong>Phone</strong></td>
      <td>{$e($r['phone_number'])}</td>
    </tr>
    <tr>
      <td><strong>Pick Up Stop</strong></td>
      <td>{$e($r['stop_label'])}</td>
      <td><strong>Trip</strong></td>
      <td>{$e($r['trip_name'])}</td>
    </tr>
    <tr>
      <td><strong>Father Mob.</strong></td>
      <td>{$e($r['father_mobile_no'])}</td>
      <td><strong>Address</strong></td>
      <td>{$e($r['address'])}</td>
    </tr>
  </table>

  <table>
    <tr>
      <th>Billing Period</th>
      <th>Type</th>
      <th>Payment Mode</th>
      <th>Reference / UTR</th>
      <th style="text-align:right;">Amount</th>
    </tr>
    <tr>
      <td>{$e($monthLabel)}</td>
      <td>{$e($r['entry_kind'])}</td>
      <td>{$e($r['payment_mode'])}</td>
      <td>{$e($r['reference_no'])}</td>
      <td style="text-align:right; font-weight:bold;">{$e($currency)} {$e($amountFmt)}</td>
    </tr>
  </table>

  <div class="amount-box">
    <div class="amount-big">Total Received: {$e($currency)} {$e($amountFmt)}</div>
    <div style="margin-top:4px; color:#334155;"><em>{$e($amountWords)}</em></div>
    <div style="margin-top:4px; font-size:11px; color:#475569;"><strong>Remarks:</strong> {$e($r['remarks'])}</div>
  </div>

  <table class="meta-table" style="margin-top:34px;">
    <tr>
      <td style="width:60%;">Collected By: <strong>{$e($r['collected_by_name'] ?? 'VR Travels Admin')}</strong></td>
      <td style="width:40%; text-align:right; border-top:1px solid #475569; padding-top:4px;">Authorized Signatory ({$e($agencyName)})</td>
    </tr>
  </table>

  <div class="footer">
    This is a system-generated receipt from {$e($agencyName)}. Please keep it for your records.
  </div>
</div>
</body>
</html>
HTML;
    }

    /** @param list<array<string, mixed>> $ledgerRows */
    public function renderAccountingCsv(array $ledgerRows): string
    {
        $out = fopen('php://temp', 'r+');
        fputcsv($out, ['Date', 'Flow', 'Category', 'Party', 'Reference No', 'Payment Mode', 'Amount', 'Running Balance', 'Notes']);
        foreach ($ledgerRows as $row) {
            fputcsv($out, [
                $row['txn_date'],
                $row['flow'],
                $row['category'],
                $row['party'],
                $row['ref_no'],
                $row['payment_mode'],
                number_format((float) $row['amount'], 2, '.', ''),
                number_format((float) $row['running_balance'], 2, '.', ''),
                $row['notes'],
            ]);
        }
        rewind($out);
        $csv = (string) stream_get_contents($out);
        fclose($out);
        return $csv;
    }
}
