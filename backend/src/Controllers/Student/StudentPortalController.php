<?php
declare(strict_types=1);

namespace VRTravels\Controllers\Student;

use VRTravels\Config\Database;
use VRTravels\Services\FeeService;
use VRTravels\Services\ReceiptPdfService;
use VRTravels\Support\FileStorage;
use VRTravels\Support\HttpException;
use VRTravels\Support\Request;
use VRTravels\Support\Response;

final class StudentPortalController
{
    public function __construct(
        private readonly FeeService $fees = new FeeService(),
        private readonly ReceiptPdfService $receipts = new ReceiptPdfService()
    ) {}

    public function profile(Request $request): never
    {
        $student = $request->student;
        $studentId = (int) $student['id'];

        $assignStmt = Database::connection()->prepare(
            'SELECT t.trip_number, t.trip_name, t.departure_time, t.arrival_time,
                    r.route_code, r.route_name,
                    rs.stop_code, rs.form_option_label AS stop_label, rs.display_name AS stop_name,
                    b.bus_code, b.registration_no, b.driver_name, b.driver_phone,
                    tst.pickup_eta_time, tst.drop_eta_time
             FROM student_trip_assignments sta
             INNER JOIN trips t ON t.id = sta.trip_id
             INNER JOIN routes r ON r.id = t.route_id
             INNER JOIN route_stops rs ON rs.id = sta.route_stop_id
             LEFT JOIN buses b ON b.id = t.bus_id
             LEFT JOIN trip_stop_times tst ON tst.trip_id = t.id AND tst.route_stop_id = rs.id
             WHERE sta.student_id = ? AND sta.is_active = 1
             ORDER BY sta.id DESC
             LIMIT 1'
        );
        $assignStmt->execute([$studentId]);
        $assignment = $assignStmt->fetch() ?: null;

        Response::json([
            'id'                   => $studentId,
            'student_code'         => (string) $student['student_code'],
            'full_name'            => (string) $student['full_name'],
            'department'           => (string) $student['department'],
            'address'              => (string) $student['address'],
            'phone_number'         => (string) $student['phone_number'],
            'father_mobile_no'     => (string) $student['father_mobile_no'],
            'admission_status'     => (string) $student['admission_status'],
            'join_date'            => (string) $student['join_date'],
            'assigned_monthly_fee' => (float) $student['assigned_monthly_fee'],
            'has_photo'            => !empty($student['photo_path']),
            'photo_url'            => !empty($student['photo_path']) ? "/files/student-photo/{$studentId}" : null,
            'assignment'           => $assignment,
            'qr_payload'           => "VRT:{$student['student_code']}:{$studentId}",
        ]);
    }

    public function uploadPhoto(Request $request): never
    {
        if (!isset($_FILES['photo'])) {
            throw new HttpException(422, 'Please upload a photo file under key "photo".', 'VALIDATION_ERROR');
        }
        $path = FileStorage::storeUpload($_FILES['photo'], 'photos', true);
        $studentId = (int) $request->student['id'];
        Database::connection()->prepare('UPDATE students SET photo_path = ? WHERE id = ?')->execute([$path, $studentId]);
        Response::json(['photo_url' => "/files/student-photo/{$studentId}"], 200, 'Profile photo updated');
    }

    public function route(Request $request): never
    {
        $studentId = (int) $request->student['id'];
        $pdo = Database::connection();

        $stmt = $pdo->prepare(
            'SELECT sta.id AS assignment_id, sta.trip_slot, sta.route_stop_id AS boarding_stop_id,
                    t.id AS trip_id, t.trip_number, t.trip_name, t.direction, t.departure_time, t.arrival_time,
                    r.id AS route_id, r.route_code, r.route_name, r.start_point, r.end_point,
                    b.bus_code, b.registration_no, b.driver_name, b.driver_phone, b.conductor_name, b.conductor_phone
             FROM student_trip_assignments sta
             INNER JOIN trips t ON t.id = sta.trip_id
             INNER JOIN routes r ON r.id = t.route_id
             LEFT JOIN buses b ON b.id = t.bus_id
             WHERE sta.student_id = ? AND sta.is_active = 1
             ORDER BY sta.id ASC'
        );
        $stmt->execute([$studentId]);
        $assignments = $stmt->fetchAll();

        $stopStmt = $pdo->prepare(
            'SELECT rs.id, rs.stop_code, rs.form_option_label, rs.display_name, rs.stop_order,
                    tst.pickup_eta_time, tst.drop_eta_time
             FROM route_stops rs
             LEFT JOIN trip_stop_times tst ON tst.route_stop_id = rs.id AND tst.trip_id = ?
             WHERE rs.route_id = ? AND rs.is_active = 1
             ORDER BY rs.stop_order ASC'
        );

        $trips = [];
        foreach ($assignments as $a) {
            $stopStmt->execute([(int) $a['trip_id'], (int) $a['route_id']]);
            $stops = array_map(static fn(array $s) => [
                'id'                => (int) $s['id'],
                'stop_code'         => (string) $s['stop_code'],
                'form_option_label' => (string) $s['form_option_label'],
                'display_name'      => (string) $s['display_name'],
                'stop_order'        => (int) $s['stop_order'],
                'pickup_eta_time'   => $s['pickup_eta_time'],
                'drop_eta_time'     => $s['drop_eta_time'],
                'is_my_stop'        => (int) $s['id'] === (int) $a['boarding_stop_id'],
            ], $stopStmt->fetchAll());

            $trips[] = [
                'trip_id'          => (int) $a['trip_id'],
                'trip_number'      => (string) $a['trip_number'],
                'trip_name'        => (string) $a['trip_name'],
                'direction'        => (string) $a['direction'],
                'trip_slot'        => (string) $a['trip_slot'],
                'departure_time'   => $a['departure_time'],
                'arrival_time'     => $a['arrival_time'],
                'route_code'       => (string) $a['route_code'],
                'route_name'       => (string) $a['route_name'],
                'start_point'      => $a['start_point'],
                'end_point'        => $a['end_point'],
                'bus_code'         => $a['bus_code'],
                'registration_no'  => $a['registration_no'],
                'driver_name'      => $a['driver_name'],
                'driver_phone'     => $a['driver_phone'],
                'conductor_name'   => $a['conductor_name'],
                'conductor_phone'  => $a['conductor_phone'],
                'boarding_stop_id' => (int) $a['boarding_stop_id'],
                'stops'            => $stops,
            ];
        }

        Response::json(['trips' => $trips]);
    }

    public function fees(Request $request): never
    {
        $studentId = (int) $request->student['id'];
        Response::json($this->fees->getStudentFeeOverview($studentId));
    }

    public function receiptPdf(Request $request): never
    {
        $studentId = (int) $request->student['id'];
        $paymentId = (int) ($request->params['paymentId'] ?? 0);
        $res = $this->receipts->renderReceipt($paymentId, $studentId);
        Response::binary($res['content'], $res['mime'], $res['filename'], false);
    }
}
