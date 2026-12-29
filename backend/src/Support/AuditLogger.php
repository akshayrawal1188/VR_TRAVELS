<?php
declare(strict_types=1);

namespace VRTravels\Support;

use VRTravels\Config\Database;

final class AuditLogger
{
    public static function log(
        ?int $actorUserId,
        string $action,
        string $entityType,
        int|string $entityId,
        ?array $oldValues = null,
        ?array $newValues = null,
        ?string $ipAddress = null
    ): void {
        try {
            $stmt = Database::connection()->prepare(
                'INSERT INTO audit_logs (actor_user_id, action, entity_type, entity_id, old_values_json, new_values_json, ip_address)
                 VALUES (?, ?, ?, ?, ?, ?, ?)'
            );
            $stmt->execute([
                $actorUserId,
                $action,
                $entityType,
                (string) $entityId,
                $oldValues !== null ? json_encode($oldValues, JSON_UNESCAPED_UNICODE) : null,
                $newValues !== null ? json_encode($newValues, JSON_UNESCAPED_UNICODE) : null,
                $ipAddress,
            ]);
        } catch (\Throwable $e) {
            error_log('[VRTravels Audit] Failed to write audit log: ' . $e->getMessage());
        }
    }
}
