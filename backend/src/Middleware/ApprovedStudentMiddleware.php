<?php
declare(strict_types=1);

namespace VRTravels\Middleware;

use VRTravels\Config\Database;
use VRTravels\Support\HttpException;
use VRTravels\Support\Request;

/**
 * Enforces the core business rule:
 * Fee details and trip details are inaccessible until the student's admission is APPROVED.
 */
final class ApprovedStudentMiddleware
{
    public static function handle(Request $request): void
    {
        if ($request->auth === null) {
            throw new HttpException(401, 'Unauthorized.', 'TOKEN_MISSING');
        }
        if ($request->auth['role'] !== 'STUDENT') {
            throw new HttpException(403, 'Student access required.', 'FORBIDDEN');
        }

        $stmt = Database::connection()->prepare(
            "SELECT id, user_id, application_id, student_code, full_name, department, address,
                    phone_number, father_mobile_no, photo_path, admission_status, join_date,
                    assigned_monthly_fee, default_concession, approved_at
             FROM students
             WHERE user_id = ?
             LIMIT 1"
        );
        $stmt->execute([$request->auth['user_id']]);
        $student = $stmt->fetch();

        if (!$student || $student['admission_status'] !== 'APPROVED') {
            throw new HttpException(
                403,
                'Your admission is not currently active/approved. Please contact VR Travels.',
                'ADMISSION_NOT_APPROVED'
            );
        }

        $request->student = $student;
    }
}
