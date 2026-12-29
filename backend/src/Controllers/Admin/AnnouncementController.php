<?php
declare(strict_types=1);

namespace VRTravels\Controllers\Admin;

use VRTravels\Config\Database;
use VRTravels\Config\Env;
use VRTravels\Services\NotificationService;
use VRTravels\Support\HttpException;
use VRTravels\Support\Request;
use VRTravels\Support\Response;
use VRTravels\Support\Validator;

final class AnnouncementController
{
    public function __construct(
        private readonly NotificationService $notifications = new NotificationService()
    ) {}

    public function list(Request $request): never
    {
        $pdo = Database::connection();

        $activeStudents = (int) $pdo->query(
            "SELECT COUNT(*) FROM students WHERE admission_status = 'APPROVED'"
        )->fetchColumn();

        $rows = $pdo->query(
            'SELECT a.id, a.title, a.message, a.total_targeted, a.total_push_sent,
                    a.total_failed, a.total_no_token, a.created_at,
                    u.display_name AS sent_by_name
             FROM announcements a
             LEFT JOIN users u ON u.id = a.sent_by
             ORDER BY a.created_at DESC, a.id DESC
             LIMIT 100'
        )->fetchAll();

        $items = array_map(static fn(array $r): array => [
            'id'              => (int) $r['id'],
            'title'           => (string) $r['title'],
            'message'         => (string) $r['message'],
            'total_targeted'  => (int) $r['total_targeted'],
            'total_push_sent' => (int) $r['total_push_sent'],
            'total_failed'    => (int) $r['total_failed'],
            'total_no_token'  => (int) $r['total_no_token'],
            'sent_by_name'    => (string) ($r['sent_by_name'] ?? 'Admin'),
            'created_at'      => (string) $r['created_at'],
        ], $rows);

        Response::json([
            'active_student_count' => $activeStudents,
            'items'                => $items,
        ]);
    }

    public function send(Request $request): never
    {
        $body = $request->json();
        $title = Validator::requireString($body, 'title', 'Title', 2, 180);
        $message = Validator::requireString($body, 'message', 'Message', 2, 1000);
        $adminUserId = (int) $request->auth['user_id'];

        $pdo = Database::connection();

        // Only APPROVED students receive announcements (preserves the approval gate)
        $targets = $pdo->query(
            "SELECT id, user_id FROM students WHERE admission_status = 'APPROVED'"
        )->fetchAll();

        if ($targets === []) {
            throw new HttpException(
                422,
                'No approved students found to send the announcement to.',
                'NO_TARGETS'
            );
        }

        $pdo->prepare(
            'INSERT INTO announcements (title, message, total_targeted, sent_by) VALUES (?, ?, ?, ?)'
        )->execute([$title, $message, count($targets), $adminUserId]);
        $announcementId = (int) $pdo->lastInsertId();

        $inlineLimit = Env::int('FCM_INLINE_BATCH_LIMIT', 25);
        $sendInline = count($targets) <= $inlineLimit;

        $specs = [];
        foreach ($targets as $t) {
            $specs[] = [
                'user_id'    => (int) $t['user_id'],
                'type'       => 'ANNOUNCEMENT',
                'title'      => $title,
                'body'       => $message,
                'data'       => ['route' => '/notifications', 'announcement_id' => $announcementId],
                'created_by' => $adminUserId,
            ];
        }

        $batchRes = $this->notifications->sendBatchNotifications($specs, $sendInline, !$sendInline);
        $pushSent = $batchRes['sent'];
        $pushFailed = $batchRes['failed'];
        $noToken = $batchRes['no_token'];

        $pdo->prepare(
            'UPDATE announcements SET total_push_sent = ?, total_failed = ?, total_no_token = ? WHERE id = ?'
        )->execute([$pushSent, $pushFailed, $noToken, $announcementId]);

        Response::json([
            'id'              => $announcementId,
            'title'           => $title,
            'message'         => $message,
            'mode'            => $sendInline ? 'INLINE' : 'QUEUED',
            'total_targeted'  => count($targets),
            'total_push_sent' => $pushSent,
            'total_failed'    => $pushFailed,
            'total_no_token'  => $noToken,
        ], 201, 'Announcement sent to ' . count($targets) . ' student(s)');
    }
}
