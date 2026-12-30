<?php
declare(strict_types=1);

namespace VRTravels\Controllers\Admin;

use VRTravels\Services\ReminderService;
use VRTravels\Support\Request;
use VRTravels\Support\Response;

final class ReminderController
{
    public function __construct(private readonly ReminderService $reminders = new ReminderService()) {}

    public function students(Request $request): never
    {
        $items = $this->reminders->listStudents([
            'academic_year'  => $request->queryParam('academic_year'),
            'billing_month'  => $request->queryParam('billing_month'),
            'billing_months' => $request->queryParam('billing_months'),
            'status'         => $request->queryParam('status'),
            'trip_id'        => $request->queryParam('trip_id'),
            'q'              => $request->queryParam('q'),
        ]);
        Response::json(['items' => $items]);
    }

    public function send(Request $request): never
    {
        $res = $this->reminders->sendReminders($request->json(), (int) $request->auth['user_id']);
        Response::json($res, 200, "Reminders processed for {$res['total_targeted']} student(s)");
    }

    public function history(Request $request): never
    {
        Response::json(['items' => $this->reminders->history()]);
    }
}
