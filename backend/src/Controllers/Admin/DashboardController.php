<?php
declare(strict_types=1);

namespace VRTravels\Controllers\Admin;

use VRTravels\Config\AdmissionCatalog;
use VRTravels\Config\Database;
use VRTravels\Services\AccountingService;
use VRTravels\Support\Request;
use VRTravels\Support\Response;

final class DashboardController
{
    public function __construct(private readonly AccountingService $accounting = new AccountingService()) {}

    public function index(Request $request): never
    {
        $pdo = Database::connection();
        $monthStart = date('Y-m-01');
        $monthEnd = date('Y-m-t');

        $pendingAdmissions = (int) $pdo->query("SELECT COUNT(*) FROM admission_applications WHERE status = 'PENDING'")->fetchColumn();
        $approvedStudents = (int) $pdo->query("SELECT COUNT(*) FROM students WHERE admission_status = 'APPROVED'")->fetchColumn();
        $activeTrips = (int) $pdo->query('SELECT COUNT(*) FROM trips WHERE is_active = 1')->fetchColumn();
        $activeBuses = (int) $pdo->query('SELECT COUNT(*) FROM buses WHERE is_active = 1')->fetchColumn();

        $monthSummary = $this->accounting->summary($monthStart, $monthEnd);

        $tripCounts = $pdo->query(
            "SELECT t.id, t.trip_number, t.trip_name, b.capacity,
                    COUNT(DISTINCT CASE WHEN s.admission_status = 'APPROVED' THEN sta.student_id END) AS student_count
             FROM trips t
             LEFT JOIN buses b ON b.id = t.bus_id
             LEFT JOIN student_trip_assignments sta ON sta.trip_id = t.id AND sta.is_active = 1
             LEFT JOIN students s ON s.id = sta.student_id
             WHERE t.is_active = 1
             GROUP BY t.id, t.trip_number, t.trip_name, b.capacity
             ORDER BY t.trip_number ASC"
        )->fetchAll();

        Response::json([
            'counts' => [
                'pending_admissions' => $pendingAdmissions,
                'approved_students'  => $approvedStudents,
                'active_trips'       => $activeTrips,
                'active_buses'       => $activeBuses,
            ],
            'current_month'      => $monthSummary['kpis'],
            'trip_occupancy'     => $tripCounts,
            'admission_form_url' => AdmissionCatalog::resolveFormUrl(),
        ]);
    }
}
