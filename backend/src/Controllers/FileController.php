<?php
declare(strict_types=1);

namespace VRTravels\Controllers;

use VRTravels\Config\Database;
use VRTravels\Support\FileStorage;
use VRTravels\Support\HttpException;
use VRTravels\Support\Request;
use VRTravels\Support\Response;

final class FileController
{
    public function serve(Request $request): never
    {
        $type = (string) ($request->params['type'] ?? '');
        $id = (int) ($request->params['id'] ?? 0);
        $role = (string) $request->auth['role'];
        $userId = (int) $request->auth['user_id'];
        $pdo = Database::connection();

        if ($type === 'expense-bill') {
            if ($role !== 'ADMIN') {
                throw new HttpException(403, 'Admin access required.', 'FORBIDDEN');
            }
            $stmt = $pdo->prepare('SELECT bill_attachment_path FROM expenses WHERE id = ? LIMIT 1');
            $stmt->execute([$id]);
            $relPath = $stmt->fetchColumn();
            if (!$relPath) {
                throw new HttpException(404, 'Bill attachment not found.', 'FILE_NOT_FOUND');
            }
            $abs = FileStorage::absolutePath((string) $relPath);
            Response::file($abs, basename($abs), FileStorage::mimeType($abs), true);
        }

        if ($type === 'student-photo') {
            $stmt = $pdo->prepare('SELECT user_id, photo_path FROM students WHERE id = ? LIMIT 1');
            $stmt->execute([$id]);
            $row = $stmt->fetch();
            if (!$row || empty($row['photo_path'])) {
                throw new HttpException(404, 'Student photo not found.', 'FILE_NOT_FOUND');
            }
            if ($role !== 'ADMIN' && (int) $row['user_id'] !== $userId) {
                throw new HttpException(403, 'Forbidden.', 'FORBIDDEN');
            }
            $abs = FileStorage::absolutePath((string) $row['photo_path']);
            Response::file($abs, basename($abs), FileStorage::mimeType($abs), true);
        }

        throw new HttpException(404, 'Unknown file category.', 'NOT_FOUND');
    }
}
