<?php
declare(strict_types=1);

namespace VRTravels\Controllers\Admin;

use VRTravels\Services\AccountingService;
use VRTravels\Services\ReceiptPdfService;
use VRTravels\Support\Request;
use VRTravels\Support\Response;

final class AccountingController
{
    public function __construct(
        private readonly AccountingService $accounting = new AccountingService(),
        private readonly ReceiptPdfService $exporter = new ReceiptPdfService()
    ) {}

    public function summary(Request $request): never
    {
        $from = $request->queryParam('from', date('Y-m-01'));
        $to = $request->queryParam('to', date('Y-m-t'));
        $tripId = $request->queryParam('trip_id');
        $busId = $request->queryParam('bus_id');

        Response::json($this->accounting->summary(
            $from,
            $to,
            $tripId !== null && is_numeric($tripId) ? (int) $tripId : null,
            $busId !== null && is_numeric($busId) ? (int) $busId : null
        ));
    }

    public function ledger(Request $request): never
    {
        $from = $request->queryParam('from', date('Y-m-01'));
        $to = $request->queryParam('to', date('Y-m-t'));
        $flow = $request->queryParam('flow');
        Response::json(['items' => $this->accounting->ledger($from, $to, $flow)]);
    }

    public function charts(Request $request): never
    {
        $year = (int) $request->queryParam('year', date('Y'));
        if ($year < 2020 || $year > 2100) {
            $year = (int) date('Y');
        }
        Response::json(['year' => $year, 'monthly' => $this->accounting->monthlyChart($year)]);
    }

    public function exportCsv(Request $request): never
    {
        $from = $request->queryParam('from', date('Y-m-01'));
        $to = $request->queryParam('to', date('Y-m-t'));
        $rows = array_reverse($this->accounting->ledger($from, $to));
        $csv = $this->exporter->renderAccountingCsv($rows);
        Response::binary($csv, 'text/csv; charset=utf-8', "VR-Travels-Accounting-{$from}-to-{$to}.csv", false);
    }
}
