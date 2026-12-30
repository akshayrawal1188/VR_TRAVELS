<?php
declare(strict_types=1);

$bootstrap = is_file(__DIR__ . '/backend/src/bootstrap.php')
    ? __DIR__ . '/backend/src/bootstrap.php'
    : dirname(__DIR__) . '/src/bootstrap.php';
require_once $bootstrap;

use VRTravels\Config\Env;
use VRTravels\Controllers\Admin\AccountingController;
use VRTravels\Controllers\Admin\AdmissionController;
use VRTravels\Controllers\Admin\AdmissionFormController;
use VRTravels\Controllers\Admin\AnnouncementController;
use VRTravels\Controllers\Admin\DashboardController;
use VRTravels\Controllers\Admin\ExpenseController;
use VRTravels\Controllers\Admin\FeeController;
use VRTravels\Controllers\Admin\FleetController;
use VRTravels\Controllers\Admin\OtherIncomeController;
use VRTravels\Controllers\Admin\ReminderController;
use VRTravels\Controllers\Admin\StudentController;
use VRTravels\Controllers\AuthController;
use VRTravels\Controllers\FileController;
use VRTravels\Controllers\HealthController;
use VRTravels\Controllers\NotificationController;
use VRTravels\Controllers\PublicAdmissionController;
use VRTravels\Controllers\Student\StudentPortalController;
use VRTravels\Middleware\ApprovedStudentMiddleware;
use VRTravels\Middleware\AuthMiddleware;
use VRTravels\Middleware\RoleMiddleware;
use VRTravels\Support\HttpException;
use VRTravels\Support\Request;
use VRTravels\Support\Response;
use VRTravels\Support\Router;

// CORS headers
$allowedOrigins = Env::get('CORS_ALLOWED_ORIGINS', '*');
$origin = $_SERVER['HTTP_ORIGIN'] ?? '*';
if ($allowedOrigins === '*') {
    header('Access-Control-Allow-Origin: *');
} else {
    $list = array_map('trim', explode(',', $allowedOrigins));
    if (in_array($origin, $list, true)) {
        header("Access-Control-Allow-Origin: {$origin}");
        header('Vary: Origin');
    }
}
header('Access-Control-Allow-Methods: GET, POST, PUT, PATCH, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization, Idempotency-Key, X-VR-Timestamp, X-VR-Signature');
header('Access-Control-Expose-Headers: Content-Disposition');

if (strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

try {
    $request = Request::capture();
    $router = new Router();

    $authOnly = [[AuthMiddleware::class, 'requireAuth']];
    $adminOnly = [[AuthMiddleware::class, 'requireAuth'], RoleMiddleware::requireRole('ADMIN')];
    $studentApproved = [[AuthMiddleware::class, 'requireAuth'], [ApprovedStudentMiddleware::class, 'handle']];

    // Controllers
    $health = new HealthController();
    $auth = new AuthController();
    $publicForm = new PublicAdmissionController();
    $notifications = new NotificationController();
    $files = new FileController();

    $adminDash = new DashboardController();
    $adminAdmissions = new AdmissionController();
    $adminForms = new AdmissionFormController();
    $adminFleet = new FleetController();
    $adminStudents = new StudentController();
    $adminFees = new FeeController();
    $adminOtherIncome = new OtherIncomeController();
    $adminExpenses = new ExpenseController();
    $adminAccounting = new AccountingController();
    $adminReminders = new ReminderController();
    $adminAnnouncements = new AnnouncementController();
    $studentPortal = new StudentPortalController();

    // Health
    $router->get('/', [$health, 'index']);
    $router->get('/api/v1/health', [$health, 'index']);

    // Auth
    $router->post('/api/v1/auth/login', [$auth, 'login']);
    $router->post('/api/v1/auth/refresh', [$auth, 'refresh']);
    $router->post('/api/v1/auth/logout', [$auth, 'logout'], $authOnly);
    $router->post('/api/v1/auth/change-password', [$auth, 'changePassword'], $authOnly);
    $router->post('/api/v1/auth/fcm-token', [$auth, 'registerFcmToken'], $authOnly);
    $router->delete('/api/v1/auth/fcm-token', [$auth, 'unregisterFcmToken'], $authOnly);

    // Self-Hosted Public Student Admission Form Website (no login required)
    $router->get('/admission-form', [$publicForm, 'showForm']);
    $router->get('/admission-form/{slug}', [$publicForm, 'showForm']);
    $router->get('/apply', [$publicForm, 'showForm']);
    $router->get('/api/v1/public/admission-form/options', [$publicForm, 'options']);
    $router->post('/api/v1/public/admission-form', [$publicForm, 'submit']);

    // Admin Dashboard
    $router->get('/api/v1/admin/dashboard', [$adminDash, 'index'], $adminOnly);

    // Admin Admissions (Self-hosted form review, copy link, edit, approve, reject)
    $router->get('/api/v1/admin/admissions', [$adminAdmissions, 'list'], $adminOnly);
    $router->get('/api/v1/admin/admissions/form-link', [$adminAdmissions, 'formLink'], $adminOnly);
    $router->post('/api/v1/admin/admissions/manual', [$adminAdmissions, 'createManual'], $adminOnly);
    $router->get('/api/v1/admin/admissions/{id}', [$adminAdmissions, 'show'], $adminOnly);
    $router->patch('/api/v1/admin/admissions/{id}', [$adminAdmissions, 'update'], $adminOnly);
    $router->post('/api/v1/admin/admissions/{id}/approve', [$adminAdmissions, 'approve'], $adminOnly);
    $router->post('/api/v1/admin/admissions/{id}/reject', [$adminAdmissions, 'reject'], $adminOnly);

    // Admin Custom Admission Forms (create totally new shareable forms per route/trips)
    $router->get('/api/v1/admin/forms', [$adminForms, 'list'], $adminOnly);
    $router->post('/api/v1/admin/forms', [$adminForms, 'create'], $adminOnly);
    $router->patch('/api/v1/admin/forms/{id}', [$adminForms, 'update'], $adminOnly);
    $router->delete('/api/v1/admin/forms/{id}', [$adminForms, 'delete'], $adminOnly);

    // Admin Fleet, Routes, Stops (A–S), Trips (1 & 2), Student Assignments
    $router->get('/api/v1/admin/fleet', [$adminFleet, 'overview'], $adminOnly);
    $router->post('/api/v1/admin/buses', [$adminFleet, 'createBus'], $adminOnly);
    $router->patch('/api/v1/admin/buses/{id}', [$adminFleet, 'updateBus'], $adminOnly);
    $router->post('/api/v1/admin/routes', [$adminFleet, 'createRoute'], $adminOnly);
    $router->patch('/api/v1/admin/routes/{id}', [$adminFleet, 'updateRoute'], $adminOnly);
    $router->delete('/api/v1/admin/routes/{id}', [$adminFleet, 'deleteRoute'], $adminOnly);
    $router->get('/api/v1/admin/routes/{id}/available-stops', [$adminFleet, 'availableStops'], $adminOnly);
    $router->post('/api/v1/admin/routes/{id}/stops', [$adminFleet, 'createStop'], $adminOnly);
    $router->put('/api/v1/admin/routes/{id}/stops/reorder', [$adminFleet, 'reorderStops'], $adminOnly);
    $router->post('/api/v1/admin/routes/{id}/stops/bulk', [$adminFleet, 'addStopsFromForm'], $adminOnly);
    $router->patch('/api/v1/admin/stops/{id}', [$adminFleet, 'updateStop'], $adminOnly);
    $router->delete('/api/v1/admin/stops/{id}', [$adminFleet, 'deleteStop'], $adminOnly);
    $router->post('/api/v1/admin/stops/{id}/reassign-delete', [$adminFleet, 'reassignAndDeleteStop'], $adminOnly);
    $router->post('/api/v1/admin/trips', [$adminFleet, 'createTrip'], $adminOnly);
    $router->patch('/api/v1/admin/trips/{id}', [$adminFleet, 'updateTrip'], $adminOnly);
    $router->delete('/api/v1/admin/trips/{id}', [$adminFleet, 'deleteTrip'], $adminOnly);
    $router->put('/api/v1/admin/trips/{id}/stop-times', [$adminFleet, 'updateTripStopTimes'], $adminOnly);
    $router->put('/api/v1/admin/students/{id}/assignment', [$adminFleet, 'assignStudent'], $adminOnly);

    // Admin Students (Approved only)
    $router->get('/api/v1/admin/students', [$adminStudents, 'list'], $adminOnly);
    $router->patch('/api/v1/admin/students/{id}', [$adminStudents, 'update'], $adminOnly);
    $router->delete('/api/v1/admin/students/{id}', [$adminStudents, 'delete'], $adminOnly);
    $router->post('/api/v1/admin/students/{id}/reset-password', [$adminStudents, 'resetPassword'], $adminOnly);

    // Admin Fees & Receipts
    $router->post('/api/v1/admin/fees/dues/generate', [$adminFees, 'generateDues'], $adminOnly);
    $router->get('/api/v1/admin/fees/payments', [$adminFees, 'recentPayments'], $adminOnly);
    $router->post('/api/v1/admin/fees/payments', [$adminFees, 'recordPayment'], $adminOnly);
    $router->post('/api/v1/admin/fees/payments/{id}/void', [$adminFees, 'voidPayment'], $adminOnly);
    $router->post('/api/v1/admin/fees/adjustments', [$adminFees, 'createAdjustment'], $adminOnly);
    $router->get('/api/v1/admin/fees/students/{id}', [$adminFees, 'studentFees'], $adminOnly);
    $router->get('/api/v1/admin/fees/receipts/{paymentId}/pdf', [$adminFees, 'receiptPdf'], $adminOnly);

    // Admin Other Income (extra / private trips)
    $router->get('/api/v1/admin/other-income', [$adminOtherIncome, 'list'], $adminOnly);
    $router->post('/api/v1/admin/other-income', [$adminOtherIncome, 'create'], $adminOnly);
    $router->post('/api/v1/admin/other-income/{id}/void', [$adminOtherIncome, 'void'], $adminOnly);

    // Admin Expenses
    $router->get('/api/v1/admin/expense-categories', [$adminExpenses, 'categories'], $adminOnly);
    $router->post('/api/v1/admin/expense-categories', [$adminExpenses, 'createCategory'], $adminOnly);
    $router->get('/api/v1/admin/expenses', [$adminExpenses, 'list'], $adminOnly);
    $router->post('/api/v1/admin/expenses', [$adminExpenses, 'create'], $adminOnly);
    $router->post('/api/v1/admin/expenses/{id}/void', [$adminExpenses, 'void'], $adminOnly);
    $router->post('/api/v1/admin/expenses/{id}/attachment', [$adminExpenses, 'uploadAttachment'], $adminOnly);

    // Admin Accounting
    $router->get('/api/v1/admin/accounting/summary', [$adminAccounting, 'summary'], $adminOnly);
    $router->get('/api/v1/admin/accounting/ledger', [$adminAccounting, 'ledger'], $adminOnly);
    $router->get('/api/v1/admin/accounting/charts', [$adminAccounting, 'charts'], $adminOnly);
    $router->get('/api/v1/admin/accounting/export', [$adminAccounting, 'exportCsv'], $adminOnly);

    // Admin Fee Reminders
    $router->get('/api/v1/admin/reminders/students', [$adminReminders, 'students'], $adminOnly);
    $router->post('/api/v1/admin/reminders/send', [$adminReminders, 'send'], $adminOnly);
    $router->get('/api/v1/admin/reminders/history', [$adminReminders, 'history'], $adminOnly);

    // Admin Announcements (broadcast push + in-app alert to all approved students)
    $router->get('/api/v1/admin/announcements', [$adminAnnouncements, 'list'], $adminOnly);
    $router->post('/api/v1/admin/announcements', [$adminAnnouncements, 'send'], $adminOnly);

    // Student Module (Strictly APPROVED students + scoped to JWT sub)
    $router->get('/api/v1/student/profile', [$studentPortal, 'profile'], $studentApproved);
    $router->post('/api/v1/student/profile/photo', [$studentPortal, 'uploadPhoto'], $studentApproved);
    $router->get('/api/v1/student/route', [$studentPortal, 'route'], $studentApproved);
    $router->get('/api/v1/student/fees', [$studentPortal, 'fees'], $studentApproved);
    $router->get('/api/v1/student/receipts/{paymentId}/pdf', [$studentPortal, 'receiptPdf'], $studentApproved);

    // Shared Notifications & Authenticated File Streaming
    $router->get('/api/v1/notifications', [$notifications, 'list'], $authOnly);
    $router->get('/api/v1/notifications/unread-count', [$notifications, 'unreadCount'], $authOnly);
    $router->post('/api/v1/notifications/{id}/read', [$notifications, 'markRead'], $authOnly);
    $router->post('/api/v1/notifications/read-all', [$notifications, 'markAllRead'], $authOnly);
    $router->get('/api/v1/files/{type}/{id}', [$files, 'serve'], $authOnly);

    $router->dispatch($request);
} catch (HttpException $e) {
    Response::error($e->statusCode, $e->getMessage(), $e->errorCode, $e->details);
} catch (\Throwable $e) {
    error_log('[VRTravels Error] ' . $e->getMessage() . ' in ' . $e->getFile() . ':' . $e->getLine());
    $debug = Env::bool('APP_DEBUG', false);
    Response::error(
        500,
        $debug ? $e->getMessage() : 'An unexpected server error occurred.',
        'INTERNAL_ERROR',
        $debug ? ['file' => basename($e->getFile()), 'line' => $e->getLine()] : []
    );
}
