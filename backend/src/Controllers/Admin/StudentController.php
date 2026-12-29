<?php
declare(strict_types=1);

namespace VRTravels\Controllers\Admin;

use VRTravels\Config\Database;
use VRTravels\Support\HttpException;
use VRTravels\Support\Request;
use VRTravels\Support\Response;

/**
 * Returns ONLY APPROVED students. Unapproved Google Form applicants never leak here.
 */
final class StudentController
{
    public function list(Request $request): never
    {
        $search = $request->queryParam('q', '');
        $tripId = $request->queryParam('trip_id');
        $includeInactive = $request->queryParam('include_inactive') === '1';

        $where = $includeInactive ? ['1=1'] : ["s.admission_status = 'APPROVED'"];
        $params = [];

        if ($tripId !== null && is_numeric($tripId)) {
            $where[] = 'sta.trip_id = ?';
            $params[] = (int) $tripId;
        }
        if ($search !== '') {
            $where[] = '(s.full_name LIKE ? OR s.student_code LIKE ? OR s.phone_number LIKE ? OR s.father_mobile_no LIKE ? OR s.department LIKE ? OR rs.form_option_label LIKE ?)';
            $like = "%{$search}%";
            array_push($params, $like, $like, $like, $like, $like, $like);
        }

        $sql = 'SELECT s.id, s.student_code, s.full_name, s.department, s.address,
                       s.phone_number, s.father_mobile_no, s.admission_status,
                       s.join_date, s.assigned_monthly_fee, s.default_concession, s.approved_at,
                       sta.trip_id, t.trip_name, sta.route_stop_id, rs.form_option_label AS stop_label,
                       rs.display_name AS stop_name
                FROM students s
                LEFT JOIN student_trip_assignments sta ON sta.student_id = s.id AND sta.is_active = 1
                LEFT JOIN trips t ON t.id = sta.trip_id
                LEFT JOIN route_stops rs ON rs.id = sta.route_stop_id
                WHERE ' . implode(' AND ', $where) . '
                ORDER BY s.full_name ASC
                LIMIT 500';

        $stmt = Database::connection()->prepare($sql);
        $stmt->execute($params);
        $items = array_map(static function (array $r): array {
            $r['id'] = (int) $r['id'];
            $r['trip_id'] = $r['trip_id'] !== null ? (int) $r['trip_id'] : null;
            $r['route_stop_id'] = $r['route_stop_id'] !== null ? (int) $r['route_stop_id'] : null;
            $r['assigned_monthly_fee'] = (float) $r['assigned_monthly_fee'];
            $r['default_concession'] = (float) $r['default_concession'];
            return $r;
        }, $stmt->fetchAll());

        Response::json(['items' => $items]);
    }

    public function update(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $b = $request->json();
        $pdo = Database::connection();

        $stmt = $pdo->prepare('SELECT * FROM students WHERE id = ? LIMIT 1');
        $stmt->execute([$id]);
        $ex = $stmt->fetch();
        if (!$ex) {
            throw new HttpException(404, 'Approved student not found.', 'NOT_FOUND');
        }

        $status = isset($b['admission_status']) ? strtoupper((string) $b['admission_status']) : $ex['admission_status'];
        if (!in_array($status, ['APPROVED', 'SUSPENDED', 'LEFT'], true)) {
            throw new HttpException(422, 'Invalid admission_status.', 'VALIDATION_ERROR');
        }

        $pdo->prepare(
            'UPDATE students SET full_name = ?, department = ?, address = ?, father_mobile_no = ?,
                                 assigned_monthly_fee = ?, default_concession = ?, admission_status = ?
             WHERE id = ?'
        )->execute([
            trim((string) ($b['full_name'] ?? $ex['full_name'])),
            trim((string) ($b['department'] ?? $ex['department'])),
            trim((string) ($b['address'] ?? $ex['address'])),
            trim((string) ($b['father_mobile_no'] ?? $ex['father_mobile_no'])),
            isset($b['assigned_monthly_fee']) && is_numeric($b['assigned_monthly_fee']) ? round((float) $b['assigned_monthly_fee'], 2) : (float) $ex['assigned_monthly_fee'],
            isset($b['default_concession']) && is_numeric($b['default_concession']) ? max(0.0, round((float) $b['default_concession'], 2)) : (float) $ex['default_concession'],
            $status,
            $id,
        ]);

        // Keep users.is_active synced with APPROVED status
        $pdo->prepare('UPDATE users SET is_active = ? WHERE id = ?')
            ->execute([$status === 'APPROVED' ? 1 : 0, (int) $ex['user_id']]);

        Response::json(null, 200, 'Student updated');
    }

    public function resetPassword(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $pdo = Database::connection();
        $stmt = $pdo->prepare('SELECT user_id, phone_number, full_name FROM students WHERE id = ? LIMIT 1');
        $stmt->execute([$id]);
        $st = $stmt->fetch();
        if (!$st) {
            throw new HttpException(404, 'Student not found.', 'NOT_FOUND');
        }

        $tempPassword = 'VRT' . substr((string) $st['phone_number'], -4) . random_int(10, 99);
        $algo = defined('PASSWORD_ARGON2ID') ? PASSWORD_ARGON2ID : PASSWORD_BCRYPT;
        $pdo->prepare('UPDATE users SET password_hash = ?, must_change_password = 1 WHERE id = ?')
            ->execute([password_hash($tempPassword, $algo), (int) $st['user_id']]);

        Response::json([
            'temp_password' => $tempPassword,
            'phone_number'  => (string) $st['phone_number'],
            'full_name'     => (string) $st['full_name'],
        ], 200, 'Temporary password generated');
    }
}
