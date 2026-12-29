<?php
declare(strict_types=1);

namespace VRTravels\Services;

use VRTravels\Config\Database;
use VRTravels\Config\Env;
use VRTravels\Support\AuditLogger;
use VRTravels\Support\HttpException;
use VRTravels\Support\PhoneNormalizer;

final class ApprovalService
{
    public function __construct(
        private readonly NotificationService $notifications = new NotificationService()
    ) {}

    /**
     * Atomically approves a PENDING Google Form admission application:
     *   1. Locks application row FOR UPDATE
     *   2. Validates phone uniqueness + trip seat capacity
     *   3. Creates users row (role=STUDENT, phone login, temp password)
     *   4. Creates students row (copies 5 student/form identity fields)
     *   5. Creates student_trip_assignments (Trip 1/2 + stop A–S)
     *   6. Optionally generates initial monthly fee_dues row
     *   7. Marks application APPROVED + writes audit log + welcome notification
     *
     * @param array<string, mixed> $input
     * @return array<string, mixed>
     */
    public function approve(int $applicationId, int $adminUserId, array $input, string $ip): array
    {
        return Database::transaction(function (\PDO $pdo) use ($applicationId, $adminUserId, $input, $ip): array {
            $appStmt = $pdo->prepare('SELECT * FROM admission_applications WHERE id = ? FOR UPDATE');
            $appStmt->execute([$applicationId]);
            $app = $appStmt->fetch();

            if (!$app) {
                throw new HttpException(404, 'Admission application not found.', 'NOT_FOUND');
            }
            if ($app['status'] !== 'PENDING') {
                throw new HttpException(409, "Application has already been {$app['status']}.", 'ALREADY_PROCESSED');
            }

            $tripId = (int) ($input['trip_id'] ?? $app['matched_trip_id'] ?? 0);
            $stopId = (int) ($input['route_stop_id'] ?? $app['matched_stop_id'] ?? 0);
            if ($tripId <= 0 || $stopId <= 0) {
                throw new HttpException(422, 'Please select both a valid Trip and Pick Up Stop before approving.', 'VALIDATION_ERROR');
            }

            // Verify trip + bus capacity
            $tripStmt = $pdo->prepare(
                'SELECT t.id, t.route_id, t.trip_name, t.capacity_override, b.capacity AS bus_capacity,
                        (SELECT COUNT(*) FROM student_trip_assignments sta
                         INNER JOIN students s ON s.id = sta.student_id
                         WHERE sta.trip_id = t.id AND sta.is_active = 1 AND s.admission_status = \'APPROVED\') AS assigned_count
                 FROM trips t
                 LEFT JOIN buses b ON b.id = t.bus_id
                 WHERE t.id = ? AND t.is_active = 1
                 FOR UPDATE'
            );
            $tripStmt->execute([$tripId]);
            $trip = $tripStmt->fetch();
            if (!$trip) {
                throw new HttpException(422, 'Selected trip does not exist or is inactive.', 'INVALID_TRIP');
            }
            $effectiveCapacity = $trip['capacity_override'] !== null
                ? (int) $trip['capacity_override']
                : ($trip['bus_capacity'] !== null ? (int) $trip['bus_capacity'] : null);
            if ($effectiveCapacity !== null && (int) $trip['assigned_count'] >= $effectiveCapacity) {
                throw new HttpException(409, "{$trip['trip_name']} is full ({$trip['assigned_count']}/{$effectiveCapacity} seats).", 'TRIP_FULL');
            }

            // Verify stop belongs to trip's route
            $stopStmt = $pdo->prepare(
                'SELECT id, route_id, display_name, form_option_label, default_monthly_fee
                 FROM route_stops WHERE id = ? AND route_id = ? AND is_active = 1 LIMIT 1'
            );
            $stopStmt->execute([$stopId, (int) $trip['route_id']]);
            $stop = $stopStmt->fetch();
            if (!$stop) {
                throw new HttpException(422, 'Selected pickup stop does not belong to the selected trip route.', 'INVALID_STOP');
            }

            $phone = PhoneNormalizer::requireTenDigits(
                (string) ($input['phone_number'] ?? $app['phone_normalized'] ?? $app['phone_number']),
                'Student phone number'
            );
            $fatherPhone = PhoneNormalizer::requireTenDigits(
                (string) ($input['father_mobile_no'] ?? $app['father_mobile_normalized'] ?? $app['father_mobile_no']),
                'Father mobile number'
            );

            // Prevent duplicate accounts
            $dupUser = $pdo->prepare('SELECT id FROM users WHERE phone = ? LIMIT 1');
            $dupUser->execute([$phone]);
            if ($dupUser->fetch()) {
                throw new HttpException(409, "A user account already exists with phone {$phone}.", 'DUPLICATE_PHONE');
            }

            $fullName = trim((string) ($input['full_name'] ?? $app['full_name']));
            $department = trim((string) ($input['department'] ?? $app['department']));
            $address = trim((string) ($input['address'] ?? $app['address']));
            if ($fullName === '' || $department === '' || $address === '') {
                throw new HttpException(422, 'Name, Department, and Address are required.', 'VALIDATION_ERROR');
            }

            $monthlyFee = isset($input['assigned_monthly_fee']) && is_numeric($input['assigned_monthly_fee'])
                ? round((float) $input['assigned_monthly_fee'], 2)
                : (float) $stop['default_monthly_fee'];
            $concession = isset($input['default_concession']) && is_numeric($input['default_concession'])
                ? max(0.0, round((float) $input['default_concession'], 2))
                : 0.0;
            $joinDate = !empty($input['join_date']) ? (string) $input['join_date'] : date('Y-m-d');
            $generateInitialDue = !array_key_exists('generate_initial_due', $input) || (bool) $input['generate_initial_due'];

            // Generate temporary password (or admin-supplied password)
            $tempPassword = !empty($input['temp_password']) && strlen((string) $input['temp_password']) >= 6
                ? (string) $input['temp_password']
                : 'VRT' . substr($phone, -4) . random_int(10, 99);
            $algo = defined('PASSWORD_ARGON2ID') ? PASSWORD_ARGON2ID : PASSWORD_BCRYPT;
            $passwordHash = password_hash($tempPassword, $algo);

            // 1. Insert user
            $pdo->prepare(
                "INSERT INTO users (role, phone, password_hash, display_name, is_active, must_change_password)
                 VALUES ('STUDENT', ?, ?, ?, 1, 1)"
            )->execute([$phone, $passwordHash, $fullName]);
            $newUserId = (int) $pdo->lastInsertId();

            // 2. Generate sequential student code VRT-YYYY-NNNN
            $year = date('Y');
            $seqStmt = $pdo->query("SELECT COALESCE(MAX(id), 0) + 1 AS next_num FROM students");
            $nextNum = (int) ($seqStmt->fetchColumn() ?: 1);
            $studentCode = sprintf('VRT-%s-%04d', $year, $nextNum);

            // 3. Insert student
            $pdo->prepare(
                "INSERT INTO students (
                    user_id, application_id, student_code, full_name, department, address,
                    phone_number, father_mobile_no, admission_status, join_date,
                    assigned_monthly_fee, default_concession, approved_by, approved_at
                 ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'APPROVED', ?, ?, ?, ?, NOW())"
            )->execute([
                $newUserId,
                $applicationId,
                $studentCode,
                $fullName,
                $department,
                $address,
                $phone,
                $fatherPhone,
                $joinDate,
                $monthlyFee,
                $concession,
                $adminUserId,
            ]);
            $studentId = (int) $pdo->lastInsertId();

            // 4. Assign Trip & Stop
            $pdo->prepare(
                "INSERT INTO student_trip_assignments (student_id, trip_id, route_stop_id, trip_slot, effective_from, is_active, assigned_by)
                 VALUES (?, ?, ?, 'BOTH', ?, 1, ?)"
            )->execute([$studentId, $tripId, $stopId, $joinDate, $adminUserId]);

            // 5. Optional initial monthly due
            if ($generateInitialDue && $monthlyFee > 0) {
                $billingMonth = date('Y-m-01', strtotime($joinDate) ?: time());
                $dueDay = 10;
                $settingStmt = $pdo->query("SELECT setting_value FROM app_settings WHERE setting_key = 'default_due_day' LIMIT 1");
                $val = $settingStmt->fetchColumn();
                if ($val !== false && is_numeric($val)) {
                    $dueDay = max(1, min(28, (int) $val));
                }
                $dueDate = date('Y-m-', strtotime($billingMonth)) . sprintf('%02d', $dueDay);
                $status = ($monthlyFee - $concession) <= 0 ? 'WAIVED' : 'UNPAID';
                $pdo->prepare(
                    'INSERT IGNORE INTO fee_dues (student_id, billing_month, base_amount, additions_amount, deductions_amount, paid_amount, due_date, status, notes)
                     VALUES (?, ?, ?, 0.00, ?, 0.00, ?, ?, ?)'
                )->execute([$studentId, $billingMonth, $monthlyFee, $concession, $dueDate, $status, 'Initial month due on admission approval']);
            }

            // 6. Mark application approved
            $adminNotes = isset($input['admin_notes']) ? trim((string) $input['admin_notes']) : $app['admin_notes'];
            $pdo->prepare(
                "UPDATE admission_applications
                 SET status = 'APPROVED', matched_stop_id = ?, matched_trip_id = ?,
                     full_name = ?, department = ?, address = ?, phone_number = ?, phone_normalized = ?,
                     father_mobile_no = ?, father_mobile_normalized = ?, admin_notes = ?,
                     reviewed_by = ?, reviewed_at = NOW()
                 WHERE id = ?"
            )->execute([
                $stopId,
                $tripId,
                $fullName,
                $department,
                $address,
                $phone,
                $phone,
                $fatherPhone,
                $fatherPhone,
                $adminNotes,
                $adminUserId,
                $applicationId,
            ]);

            AuditLogger::log(
                $adminUserId,
                'ADMISSION_APPROVED',
                'admission_application',
                $applicationId,
                ['status' => 'PENDING'],
                [
                    'status'       => 'APPROVED',
                    'student_id'   => $studentId,
                    'student_code' => $studentCode,
                    'trip_id'      => $tripId,
                    'stop_id'      => $stopId,
                    'monthly_fee'  => $monthlyFee,
                ],
                $ip
            );

            // Welcome notification (in-app; push won't deliver until student logs in & registers token)
            $agency = Env::get('AGENCY_NAME', 'VR Travels');
            $this->notifications->createNotification(
                $newUserId,
                'ADMISSION_APPROVED',
                "Welcome to {$agency}!",
                "Your admission ({$studentCode}) is approved for {$trip['trip_name']} from {$stop['form_option_label']}.",
                ['route' => '/student/route'],
                $adminUserId,
                null,
                false
            );

            return [
                'student_id'      => $studentId,
                'user_id'         => $newUserId,
                'student_code'    => $studentCode,
                'full_name'       => $fullName,
                'phone_number'    => $phone,
                'temp_password'   => $tempPassword,
                'trip_name'       => (string) $trip['trip_name'],
                'stop_label'      => (string) $stop['form_option_label'],
                'monthly_fee'     => $monthlyFee,
                'whatsapp_text'   => "Hello {$fullName}, your {$agency} bus admission ({$studentCode}) is APPROVED!\nRoute Stop: {$stop['form_option_label']}\nTrip: {$trip['trip_name']}\nLogin Phone: {$phone}\nTemporary Password: {$tempPassword}\nPlease change your password after first login.",
            ];
        });
    }

    public function reject(int $applicationId, int $adminUserId, string $reason, string $ip): void
    {
        $reason = trim($reason);
        if ($reason === '') {
            throw new HttpException(422, 'Rejection reason is required.', 'VALIDATION_ERROR');
        }

        Database::transaction(function (\PDO $pdo) use ($applicationId, $adminUserId, $reason, $ip): void {
            $stmt = $pdo->prepare('SELECT status FROM admission_applications WHERE id = ? FOR UPDATE');
            $stmt->execute([$applicationId]);
            $app = $stmt->fetch();
            if (!$app) {
                throw new HttpException(404, 'Admission application not found.', 'NOT_FOUND');
            }
            if ($app['status'] !== 'PENDING') {
                throw new HttpException(409, "Application has already been {$app['status']}.", 'ALREADY_PROCESSED');
            }

            $pdo->prepare(
                "UPDATE admission_applications
                 SET status = 'REJECTED', rejection_reason = ?, reviewed_by = ?, reviewed_at = NOW()
                 WHERE id = ?"
            )->execute([$reason, $adminUserId, $applicationId]);

            AuditLogger::log(
                $adminUserId,
                'ADMISSION_REJECTED',
                'admission_application',
                $applicationId,
                ['status' => 'PENDING'],
                ['status' => 'REJECTED', 'rejection_reason' => $reason],
                $ip
            );
        });
    }
}
