<?php
declare(strict_types=1);

namespace VRTravels\Controllers\Admin;

use VRTravels\Config\Database;
use VRTravels\Config\Env;
use VRTravels\Support\AuditLogger;
use VRTravels\Support\HttpException;
use VRTravels\Support\PhoneNormalizer;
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
        $adminUserId = (int) $request->auth['user_id'];
        $ip = $request->clientIp();

        Database::transaction(function (\PDO $pdo) use ($id, $b, $adminUserId, $ip): void {
            $stmt = $pdo->prepare('SELECT * FROM students WHERE id = ? LIMIT 1 FOR UPDATE');
            $stmt->execute([$id]);
            $ex = $stmt->fetch();
            if (!$ex) {
                throw new HttpException(404, 'Approved student not found.', 'NOT_FOUND');
            }

            $status = isset($b['admission_status']) ? strtoupper((string) $b['admission_status']) : (string) $ex['admission_status'];
            if (!in_array($status, ['APPROVED', 'SUSPENDED', 'LEFT'], true)) {
                throw new HttpException(422, 'Invalid admission_status.', 'VALIDATION_ERROR');
            }

            $fullName = trim((string) ($b['full_name'] ?? $ex['full_name']));
            if ($fullName === '') {
                throw new HttpException(422, 'Student name is required.', 'VALIDATION_ERROR');
            }
            $department = trim((string) ($b['department'] ?? $ex['department']));
            $address = trim((string) ($b['address'] ?? $ex['address']));

            $phone = (string) $ex['phone_number'];
            if (array_key_exists('phone_number', $b) && trim((string) $b['phone_number']) !== '') {
                $newPhone = PhoneNormalizer::requireTenDigits((string) $b['phone_number'], 'Student phone number');
                if ($newPhone !== $phone) {
                    $dupUser = $pdo->prepare('SELECT id FROM users WHERE phone = ? AND id <> ? LIMIT 1');
                    $dupUser->execute([$newPhone, (int) $ex['user_id']]);
                    if ($dupUser->fetch()) {
                        throw new HttpException(409, "Another user account already uses phone {$newPhone}.", 'DUPLICATE_PHONE');
                    }
                    $dupStudent = $pdo->prepare('SELECT id FROM students WHERE phone_number = ? AND id <> ? LIMIT 1');
                    $dupStudent->execute([$newPhone, $id]);
                    if ($dupStudent->fetch()) {
                        throw new HttpException(409, "Another student already uses phone {$newPhone}.", 'DUPLICATE_PHONE');
                    }
                    $phone = $newPhone;
                }
            }

            $fatherMobile = (string) $ex['father_mobile_no'];
            $fatherNorm = null;
            if (array_key_exists('father_mobile_no', $b)) {
                $fParsed = PhoneNormalizer::normalize((string) $b['father_mobile_no']);
                $fatherMobile = $fParsed['normalized'] ?? trim((string) $b['father_mobile_no']);
                $fatherNorm = $fParsed['normalized'];
            } else {
                $fatherNorm = PhoneNormalizer::normalize($fatherMobile)['normalized'];
            }

            $monthlyFee = isset($b['assigned_monthly_fee']) && is_numeric($b['assigned_monthly_fee'])
                ? max(0.0, round((float) $b['assigned_monthly_fee'], 2))
                : (float) $ex['assigned_monthly_fee'];
            $concession = isset($b['default_concession']) && is_numeric($b['default_concession'])
                ? max(0.0, round((float) $b['default_concession'], 2))
                : (float) $ex['default_concession'];

            $pdo->prepare(
                'UPDATE students SET full_name = ?, department = ?, address = ?,
                                     phone_number = ?, father_mobile_no = ?,
                                     assigned_monthly_fee = ?, default_concession = ?, admission_status = ?
                 WHERE id = ?'
            )->execute([
                $fullName,
                $department,
                $address,
                $phone,
                $fatherMobile,
                $monthlyFee,
                $concession,
                $status,
                $id,
            ]);

            // Keep users account synced with name, login phone, and APPROVED status
            $userId = (int) $ex['user_id'];
            $isActive = $status === 'APPROVED' ? 1 : 0;
            $pdo->prepare('UPDATE users SET display_name = ?, phone = ?, is_active = ? WHERE id = ?')
                ->execute([$fullName, $phone, $isActive, $userId]);

            // Revoke active sessions & push tokens immediately if suspended / left
            if ($isActive === 0) {
                $pdo->prepare('UPDATE refresh_tokens SET revoked_at = NOW() WHERE user_id = ? AND revoked_at IS NULL')
                    ->execute([$userId]);
                $pdo->prepare('UPDATE user_fcm_tokens SET is_active = 0 WHERE user_id = ?')
                    ->execute([$userId]);
            }

            // Keep linked admission application summary in sync
            $pdo->prepare(
                'UPDATE admission_applications
                 SET full_name = ?, department = ?, address = ?,
                     phone_number = ?, phone_normalized = ?,
                     father_mobile_no = ?, father_mobile_normalized = ?
                 WHERE id = ?'
            )->execute([
                $fullName,
                $department,
                $address,
                $phone,
                $phone,
                $fatherMobile,
                $fatherNorm,
                (int) $ex['application_id'],
            ]);

            AuditLogger::log(
                $adminUserId,
                'STUDENT_UPDATED',
                'student',
                $id,
                [
                    'full_name'            => $ex['full_name'],
                    'phone_number'         => $ex['phone_number'],
                    'admission_status'     => $ex['admission_status'],
                    'assigned_monthly_fee' => (float) $ex['assigned_monthly_fee'],
                ],
                [
                    'full_name'            => $fullName,
                    'phone_number'         => $phone,
                    'admission_status'     => $status,
                    'assigned_monthly_fee' => $monthlyFee,
                ],
                $ip
            );
        });

        Response::json(null, 200, 'Student updated');
    }

    /**
     * Permanently deletes a student and revokes their login credentials.
     * The old admission application is marked REJECTED so it cannot be re-approved — the student
     * must submit a fresh form from the admission link and be approved again to log in.
     *
     * By default returns 409 STUDENT_HAS_PAYMENTS when fee history exists so the Admin can
     * choose to Mark Inactive (preserves accounting) or confirm permanent deletion (?force=1).
     */
    public function delete(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $force = $request->queryParam('force') === '1';
        $adminUserId = (int) $request->auth['user_id'];
        $ip = $request->clientIp();

        $deletedInfo = Database::transaction(function (\PDO $pdo) use ($id, $force, $adminUserId, $ip): array {
            $stmt = $pdo->prepare(
                'SELECT id, user_id, application_id, student_code, full_name, phone_number, photo_path, admission_status
                 FROM students WHERE id = ? LIMIT 1 FOR UPDATE'
            );
            $stmt->execute([$id]);
            $st = $stmt->fetch();
            if (!$st) {
                throw new HttpException(404, 'Approved student not found.', 'NOT_FOUND');
            }

            $payStmt = $pdo->prepare(
                "SELECT COUNT(*) AS cnt,
                        COALESCE(SUM(CASE WHEN status = 'POSTED' AND entry_kind = 'PAYMENT' THEN amount ELSE 0 END), 0) AS total_paid
                 FROM fee_payments WHERE student_id = ?"
            );
            $payStmt->execute([$id]);
            $payInfo = $payStmt->fetch() ?: ['cnt' => 0, 'total_paid' => 0];
            $payCount = (int) $payInfo['cnt'];
            $totalPaid = round((float) $payInfo['total_paid'], 2);

            $adjStmt = $pdo->prepare('SELECT COUNT(*) FROM fee_adjustments WHERE student_id = ?');
            $adjStmt->execute([$id]);
            $adjCount = (int) $adjStmt->fetchColumn();

            if (($payCount > 0 || $adjCount > 0) && !$force) {
                throw new HttpException(
                    409,
                    "{$st['full_name']} has {$payCount} fee payment(s) (₹" . number_format($totalPaid, 0) . " paid) and {$adjCount} adjustment(s). Mark as Inactive to hide from Fee Entry while keeping fee records, or confirm permanent deletion to remove all records.",
                    'STUDENT_HAS_PAYMENTS',
                    [
                        'payment_count'    => $payCount,
                        'adjustment_count' => $adjCount,
                        'total_paid'       => $totalPaid,
                    ]
                );
            }

            $userId = (int) $st['user_id'];
            $appId = (int) $st['application_id'];

            // Remove fee history (when force=1 or empty) & trip assignments before deleting student (RESTRICT FKs)
            $pdo->prepare('DELETE FROM fee_payments WHERE student_id = ?')->execute([$id]);
            $pdo->prepare('DELETE FROM fee_adjustments WHERE student_id = ?')->execute([$id]);
            $pdo->prepare('DELETE FROM fee_dues WHERE student_id = ?')->execute([$id]);
            $pdo->prepare('DELETE FROM student_trip_assignments WHERE student_id = ?')->execute([$id]);

            // Remove student row before users row (RESTRICT FK on students.user_id)
            $pdo->prepare('DELETE FROM students WHERE id = ?')->execute([$id]);

            // Explicitly clear sessions/tokens and delete login user (cascades notifications too)
            $pdo->prepare('DELETE FROM refresh_tokens WHERE user_id = ?')->execute([$userId]);
            $pdo->prepare('DELETE FROM user_fcm_tokens WHERE user_id = ?')->execute([$userId]);
            $pdo->prepare('DELETE FROM users WHERE id = ?')->execute([$userId]);

            // Lock old application as REJECTED so student must fill a NEW form from the link
            $pdo->prepare(
                "UPDATE admission_applications
                 SET status = 'REJECTED',
                     matched_stop_id = NULL,
                     matched_trip_id = NULL,
                     rejection_reason = 'Approval deleted and login revoked by Admin. Submit a new admission form from the link to reapply.',
                     reviewed_by = ?,
                     reviewed_at = NOW()
                 WHERE id = ?"
            )->execute([$adminUserId, $appId]);

            $hadHistory = ($payCount > 0 || $adjCount > 0);
            AuditLogger::log(
                $adminUserId,
                $hadHistory ? 'STUDENT_FORCE_DELETED' : 'STUDENT_REVOKED_DELETED',
                'student',
                $id,
                [
                    'student_code'     => (string) $st['student_code'],
                    'full_name'        => (string) $st['full_name'],
                    'phone_number'     => (string) $st['phone_number'],
                    'application_id'   => $appId,
                    'payment_count'    => $payCount,
                    'adjustment_count' => $adjCount,
                    'total_paid'       => $totalPaid,
                ],
                ['status' => $hadHistory ? 'FORCE_DELETED_WITH_HISTORY' : 'DELETED_AND_REVOKED'],
                $ip
            );

            return [
                'student_id'      => $id,
                'student_code'    => (string) $st['student_code'],
                'full_name'       => (string) $st['full_name'],
                'deleted_history' => $hadHistory,
                'photo_path'      => $st['photo_path'] !== null ? (string) $st['photo_path'] : null,
            ];
        });

        // Clean up stored profile photo after successful DB commit (best effort)
        $photoRel = $deletedInfo['photo_path'];
        if ($photoRel !== null && $photoRel !== '') {
            $storageRoot = dirname(__DIR__, 3) . '/' . trim(Env::get('STORAGE_PATH', 'storage'), '/\\');
            $realRoot = realpath($storageRoot);
            $realFile = realpath($storageRoot . '/' . ltrim($photoRel, '/\\'));
            if ($realRoot !== false && $realFile !== false && str_starts_with($realFile, $realRoot) && is_file($realFile)) {
                @unlink($realFile);
            }
        }
        unset($deletedInfo['photo_path']);

        $msg = !empty($deletedInfo['deleted_history'])
            ? 'Student and linked fee history deleted. Login credentials revoked.'
            : 'Student deleted and login credentials revoked. They must submit a new form to reapply.';
        Response::json($deletedInfo, 200, $msg);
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
