<?php
declare(strict_types=1);

namespace VRTravels\Controllers\Admin;

use VRTravels\Config\AdmissionCatalog;
use VRTravels\Config\Database;
use VRTravels\Services\AdmissionIntakeService;
use VRTravels\Services\ApprovalService;
use VRTravels\Support\HttpException;
use VRTravels\Support\PhoneNormalizer;
use VRTravels\Support\Request;
use VRTravels\Support\Response;

final class AdmissionController
{
    public function __construct(
        private readonly ApprovalService $approval = new ApprovalService(),
        private readonly AdmissionIntakeService $intake = new AdmissionIntakeService()
    ) {}

    public function formLink(Request $request): never
    {
        $formUrl = AdmissionCatalog::resolveFormUrl();
        Response::json(['form_url' => $formUrl], 200, 'Admission form link ready');
    }

    public function list(Request $request): never
    {
        $status = strtoupper((string) ($request->queryParam('status', 'PENDING')));
        $search = $request->queryParam('q', '');
        $formIdFilter = (int) $request->queryParam('form_id', '0');
        $where = [];
        $params = [];

        if (in_array($status, ['PENDING', 'APPROVED', 'REJECTED'], true)) {
            $where[] = 'a.status = ?';
            $params[] = $status;
        }
        if ($formIdFilter > 0) {
            $where[] = 'a.form_id = ?';
            $params[] = $formIdFilter;
        }
        if ($search !== '') {
            $where[] = '(a.full_name LIKE ? OR a.phone_number LIKE ? OR a.father_mobile_no LIKE ? OR a.department LIKE ? OR a.pickup_stop_raw LIKE ?)';
            $like = "%{$search}%";
            array_push($params, $like, $like, $like, $like, $like);
        }

        $sql = 'SELECT a.*, rs.display_name AS matched_stop_name, rs.form_option_label AS matched_stop_label,
                       rs.default_monthly_fee AS matched_stop_fee, t.trip_name AS matched_trip_name,
                       af.slug AS form_slug, af.title AS form_title,
                       st.id AS student_id, st.student_code AS student_code, st.admission_status AS student_status
                FROM admission_applications a
                LEFT JOIN route_stops rs ON rs.id = a.matched_stop_id
                LEFT JOIN trips t ON t.id = a.matched_trip_id
                LEFT JOIN admission_forms af ON af.id = a.form_id
                LEFT JOIN students st ON st.application_id = a.id';
        if ($where !== []) {
            $sql .= ' WHERE ' . implode(' AND ', $where);
        }
        $sql .= ' ORDER BY a.submitted_at DESC, a.id DESC LIMIT 200';

        $stmt = Database::connection()->prepare($sql);
        $stmt->execute($params);
        $rows = array_map([$this, 'formatRow'], $stmt->fetchAll());

        $countsStmt = Database::connection()->query(
            'SELECT status, COUNT(*) AS cnt FROM admission_applications GROUP BY status'
        );
        $counts = ['PENDING' => 0, 'APPROVED' => 0, 'REJECTED' => 0];
        foreach ($countsStmt->fetchAll() as $c) {
            $counts[(string) $c['status']] = (int) $c['cnt'];
        }

        Response::json([
            'items'    => $rows,
            'counts'   => $counts,
            'form_url' => AdmissionCatalog::resolveFormUrl(),
        ]);
    }

    public function show(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $stmt = Database::connection()->prepare(
            'SELECT a.*, rs.display_name AS matched_stop_name, rs.form_option_label AS matched_stop_label,
                    rs.default_monthly_fee AS matched_stop_fee, t.trip_name AS matched_trip_name,
                    af.slug AS form_slug, af.title AS form_title,
                    st.id AS student_id, st.student_code AS student_code, st.admission_status AS student_status
             FROM admission_applications a
             LEFT JOIN route_stops rs ON rs.id = a.matched_stop_id
             LEFT JOIN trips t ON t.id = a.matched_trip_id
             LEFT JOIN admission_forms af ON af.id = a.form_id
             LEFT JOIN students st ON st.application_id = a.id
             WHERE a.id = ? LIMIT 1'
        );
        $stmt->execute([$id]);
        $row = $stmt->fetch();
        if (!$row) {
            throw new HttpException(404, 'Admission application not found.', 'NOT_FOUND');
        }
        Response::json($this->formatRow($row));
    }

    public function update(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $body = $request->json();
        $pdo = Database::connection();

        $chk = $pdo->prepare('SELECT * FROM admission_applications WHERE id = ? LIMIT 1');
        $chk->execute([$id]);
        $existing = $chk->fetch();
        if (!$existing) {
            throw new HttpException(404, 'Admission application not found.', 'NOT_FOUND');
        }

        $fullName = trim((string) ($body['full_name'] ?? $existing['full_name']));
        $department = trim((string) ($body['department'] ?? $existing['department']));
        $address = trim((string) ($body['address'] ?? $existing['address']));
        $phone = PhoneNormalizer::normalize((string) ($body['phone_number'] ?? $existing['phone_number']));
        $father = PhoneNormalizer::normalize((string) ($body['father_mobile_no'] ?? $existing['father_mobile_no']));
        $matchedStopId = array_key_exists('matched_stop_id', $body) ? ((int) $body['matched_stop_id'] ?: null) : $existing['matched_stop_id'];
        $matchedTripId = array_key_exists('matched_trip_id', $body) ? ((int) $body['matched_trip_id'] ?: null) : $existing['matched_trip_id'];
        $adminNotes = array_key_exists('admin_notes', $body) ? trim((string) $body['admin_notes']) : $existing['admin_notes'];

        $pdo->prepare(
            'UPDATE admission_applications
             SET full_name = ?, department = ?, address = ?,
                 phone_number = ?, phone_normalized = ?,
                 father_mobile_no = ?, father_mobile_normalized = ?,
                 matched_stop_id = ?, matched_trip_id = ?, admin_notes = ?
             WHERE id = ?'
        )->execute([
            $fullName, $department, $address,
            $phone['raw'], $phone['normalized'],
            $father['raw'], $father['normalized'],
            $matchedStopId, $matchedTripId, $adminNotes, $id,
        ]);

        Response::json(null, 200, 'Application updated');
    }

    public function approve(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $res = $this->approval->approve($id, (int) $request->auth['user_id'], $request->json(), $request->clientIp());
        Response::json($res, 200, 'Admission approved successfully');
    }

    public function reject(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $reason = (string) ($request->json()['reason'] ?? '');
        $this->approval->reject($id, (int) $request->auth['user_id'], $reason, $request->clientIp());
        Response::json(null, 200, 'Admission rejected');
    }

    /**
     * Manual / walk-in admission entry endpoint using the exact same 7 form fields.
     */
    public function createManual(Request $request): never
    {
        $res = $this->intake->submit($request->json(), 'MANUAL', false);
        Response::json($res, 201, 'Manual admission application added');
    }

    /** @param array<string, mixed> $r @return array<string, mixed> */
    private function formatRow(array $r): array
    {
        $id = (int) $r['id'];
        return [
            'id'                 => $id,
            'reference_no'       => sprintf('ADM-%04d', $id),
            'submission_uid'     => (string) ($r['submission_uid'] ?? ''),
            'form_id'            => isset($r['form_id']) && $r['form_id'] !== null ? (int) $r['form_id'] : null,
            'form_slug'          => $r['form_slug'] ?? null,
            'form_title'         => $r['form_title'] ?? null,
            'source'             => (string) $r['source'],
            'submitted_at'       => (string) $r['submitted_at'],
            'pickup_stop_raw'    => (string) $r['pickup_stop_raw'],
            'matched_stop_id'    => $r['matched_stop_id'] !== null ? (int) $r['matched_stop_id'] : null,
            'matched_stop_label' => $r['matched_stop_label'],
            'matched_stop_name'  => $r['matched_stop_name'],
            'matched_stop_fee'   => $r['matched_stop_fee'] !== null ? (float) $r['matched_stop_fee'] : 0.0,
            'full_name'          => (string) $r['full_name'],
            'trip_choice'        => (string) $r['trip_choice'],
            'matched_trip_id'    => $r['matched_trip_id'] !== null ? (int) $r['matched_trip_id'] : null,
            'matched_trip_name'  => $r['matched_trip_name'],
            'address'            => (string) $r['address'],
            'phone_number'       => (string) $r['phone_number'],
            'phone_normalized'   => $r['phone_normalized'],
            'father_mobile_no'   => (string) $r['father_mobile_no'],
            'father_mobile_norm' => $r['father_mobile_normalized'],
            'department'         => (string) $r['department'],
            'warnings'           => $r['validation_warnings_json'] ? json_decode((string) $r['validation_warnings_json'], true) : [],
            'raw_payload'        => $r['raw_payload'] ? json_decode((string) $r['raw_payload'], true) : new \stdClass(),
            'status'             => (string) $r['status'],
            'student_id'         => isset($r['student_id']) && $r['student_id'] !== null ? (int) $r['student_id'] : null,
            'student_code'       => $r['student_code'] ?? null,
            'student_status'     => $r['student_status'] ?? null,
            'rejection_reason'   => $r['rejection_reason'],
            'admin_notes'        => $r['admin_notes'],
            'reviewed_at'        => $r['reviewed_at'],
        ];
    }
}
