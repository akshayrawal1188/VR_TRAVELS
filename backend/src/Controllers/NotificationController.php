<?php
declare(strict_types=1);

namespace VRTravels\Controllers;

use VRTravels\Services\NotificationService;
use VRTravels\Support\Request;
use VRTravels\Support\Response;

final class NotificationController
{
    public function __construct(private readonly NotificationService $notifications = new NotificationService()) {}

    public function list(Request $request): never
    {
        $limit = max(1, min(100, (int) ($request->queryParam('limit', '50'))));
        $offset = max(0, (int) ($request->queryParam('offset', '0')));
        $data = $this->notifications->listForUser((int) $request->auth['user_id'], $limit, $offset);
        Response::json($data);
    }

    public function unreadCount(Request $request): never
    {
        $count = $this->notifications->unreadCount((int) $request->auth['user_id']);
        Response::json(['unread_count' => $count]);
    }

    public function markRead(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $this->notifications->markRead((int) $request->auth['user_id'], $id);
        Response::json(null, 200, 'Marked as read');
    }

    public function markAllRead(Request $request): never
    {
        $this->notifications->markAllRead((int) $request->auth['user_id']);
        Response::json(null, 200, 'All notifications marked as read');
    }
}
