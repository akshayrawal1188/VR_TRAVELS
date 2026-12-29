<?php
declare(strict_types=1);

namespace VRTravels\Controllers\Admin;

use VRTravels\Config\AdmissionCatalog;
use VRTravels\Config\Database;
use VRTravels\Support\HttpException;
use VRTravels\Support\Request;
use VRTravels\Support\Response;
use VRTravels\Support\Validator;

/**
 * Google Form-style Admission Form Builder.
 *
 * Simple 1-to-1 model:
 *   1 Admission Form  =  1 Route  +  its editable Trip options  +  its editable Pickup Stop options
 *
 * Creating or editing a form automatically creates/updates the matching entries in
 * `routes`, `trips`, `route_stops`, and `trip_stop_times`, so changes immediately appear
 * in the Trips & Stops sections AND on the live public web form.
 */
final class AdmissionFormController
{
    private const RESERVED_SLUGS = ['options', 'submit', 'api', 'new', 'edit'];

    public function list(Request $request): never
    {
        $pdo = Database::connection();
        $defaultRouteId = $this->findDefaultRouteId($pdo);

        $rows = $pdo->query(
            "SELECT f.*, r.route_code, r.route_name,
                    (SELECT COUNT(*) FROM admission_applications a WHERE a.form_id = f.id) AS submission_count,
                    (SELECT COUNT(*) FROM admission_applications a WHERE a.form_id = f.id AND a.status = 'PENDING') AS pending_count
             FROM admission_forms f
             LEFT JOIN routes r ON r.id = f.route_id
             ORDER BY (f.slug = 'default') DESC, f.created_at DESC, f.id DESC"
        )->fetchAll();

        $allStops = $pdo->query(
            'SELECT id, route_id, stop_code, form_option_label, display_name, stop_order
             FROM route_stops
             WHERE is_active = 1
             ORDER BY route_id ASC, stop_order ASC, id ASC'
        )->fetchAll();
        $stopsByRoute = [];
        foreach ($allStops as $s) {
            $stopsByRoute[(int) $s['route_id']][] = [
                'id'           => (int) $s['id'],
                'stop_code'    => (string) $s['stop_code'],
                'label'        => (string) $s['form_option_label'],
                'display_name' => (string) $s['display_name'],
                'stop_order'   => (int) $s['stop_order'],
            ];
        }

        $allTrips = $pdo->query(
            'SELECT id, route_id, trip_number, trip_name
             FROM trips
             WHERE is_active = 1
             ORDER BY route_id ASC, trip_number ASC, id ASC'
        )->fetchAll();
        $tripsByRoute = [];
        foreach ($allTrips as $t) {
            $tripsByRoute[(int) $t['route_id']][] = [
                'id'          => (int) $t['id'],
                'trip_number' => (string) $t['trip_number'],
                'trip_name'   => (string) $t['trip_name'],
                'route_id'    => (int) $t['route_id'],
            ];
        }

        $items = [];
        foreach ($rows as $r) {
            $slug = (string) $r['slug'];
            $routeId = $r['route_id'] !== null ? (int) $r['route_id'] : $defaultRouteId;
            $routeStops = $routeId !== null ? ($stopsByRoute[$routeId] ?? []) : [];
            $routeTrips = $routeId !== null ? ($tripsByRoute[$routeId] ?? []) : [];

            $items[] = [
                'id'               => (int) $r['id'],
                'slug'             => $slug,
                'title'            => (string) $r['title'],
                'subtitle'         => $r['subtitle'],
                'route_id'         => $routeId,
                'route_code'       => $r['route_code'],
                'route_name'       => $r['route_name'],
                'stops'            => $routeStops,
                'trips'            => $routeTrips,
                'trip_ids'         => array_map(static fn(array $t): int => (int) $t['id'], $routeTrips),
                'is_active'        => (int) $r['is_active'] === 1,
                'is_default'       => $slug === 'default',
                'submission_count' => (int) ($r['submission_count'] ?? 0),
                'pending_count'    => (int) ($r['pending_count'] ?? 0),
                'form_url'         => AdmissionCatalog::resolveFormUrl($slug),
                'created_at'       => (string) $r['created_at'],
            ];
        }

        Response::json(['items' => $items]);
    }

    public function create(Request $request): never
    {
        $b = $request->json();
        $title = Validator::requireString($b, 'title', 'Form title', 2, 150);
        $subtitle = Validator::optionalString($b, 'subtitle', 255);
        $isActive = array_key_exists('is_active', $b) ? ((int) (bool) $b['is_active']) : 1;

        $stopsInput = $this->parseStopsInput($b['stops'] ?? []);
        if ($stopsInput === []) {
            throw new HttpException(422, 'Add at least one pickup stop to the form.', 'VALIDATION_ERROR');
        }

        $tripsInput = $this->parseTripsInput($b['trips'] ?? []);
        if ($tripsInput === []) {
            $tripsInput = [['id' => null, 'trip_name' => $title]];
        }

        $adminUserId = (int) $request->auth['user_id'];

        $result = Database::transaction(function (\PDO $pdo) use ($b, $title, $subtitle, $isActive, $stopsInput, $tripsInput, $adminUserId): array {
            $rawSlug = trim((string) ($b['slug'] ?? ''));
            $baseSlug = self::slugify($rawSlug !== '' ? $rawSlug : $title);
            if ($baseSlug === '' || $baseSlug === 'default' || in_array($baseSlug, self::RESERVED_SLUGS, true)) {
                $baseSlug = 'form-' . time();
            }
            $slug = $this->ensureUniqueSlug($pdo, $baseSlug);

            // 1. Auto-create a new Route named after the form
            $routeCode = $this->nextRouteCode($pdo);
            $pdo->prepare(
                'INSERT INTO routes (route_code, route_name, start_point, end_point, is_active)
                 VALUES (?, ?, ?, ?, 1)'
            )->execute([
                $routeCode,
                $title,
                substr($stopsInput[0]['label'], 0, 150),
                'College Campus',
            ]);
            $routeId = (int) $pdo->lastInsertId();

            // 2. Sync all Pickup Stops into route_stops
            $stopIds = $this->syncStops($pdo, $routeId, $stopsInput)['stop_ids'];

            // 3. Sync all Trip options into trips
            $tripIds = $this->syncTrips($pdo, $routeId, $tripsInput)['trip_ids'];

            // 4. Seed trip_stop_times for every trip x stop pair
            $this->seedTripStopTimes($pdo, $tripIds, $stopIds);

            // 5. Create the admission_forms row linked to this route & its trips
            $pdo->prepare(
                'INSERT INTO admission_forms (slug, title, subtitle, route_id, trip_ids_json, is_active, created_by)
                 VALUES (?, ?, ?, ?, ?, ?, ?)'
            )->execute([
                $slug,
                $title,
                $subtitle,
                $routeId,
                json_encode($tripIds),
                $isActive,
                $adminUserId,
            ]);
            $formId = (int) $pdo->lastInsertId();

            return [
                'id'          => $formId,
                'slug'        => $slug,
                'title'       => $title,
                'route_id'    => $routeId,
                'route_code'  => $routeCode,
                'stops_count' => count($stopIds),
                'trips_count' => count($tripIds),
                'form_url'    => AdmissionCatalog::resolveFormUrl($slug),
            ];
        });

        Response::json($result, 201, 'Form created! Trips and stops added automatically.');
    }

    public function update(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $b = $request->json();

        $result = Database::transaction(function (\PDO $pdo) use ($id, $b): array {
            $chk = $pdo->prepare('SELECT * FROM admission_forms WHERE id = ? FOR UPDATE');
            $chk->execute([$id]);
            $ex = $chk->fetch();
            if (!$ex) {
                throw new HttpException(404, 'Admission form not found.', 'NOT_FOUND');
            }

            $isDefault = (string) $ex['slug'] === 'default';
            $title = array_key_exists('title', $b)
                ? Validator::requireString($b, 'title', 'Form title', 2, 150)
                : (string) $ex['title'];
            $subtitle = array_key_exists('subtitle', $b)
                ? (trim((string) ($b['subtitle'] ?? '')) ?: null)
                : $ex['subtitle'];
            $isActive = array_key_exists('is_active', $b) ? ((int) (bool) $b['is_active']) : (int) $ex['is_active'];

            $slug = (string) $ex['slug'];
            if (!$isDefault && array_key_exists('slug', $b) && trim((string) $b['slug']) !== '') {
                $candidate = self::slugify((string) $b['slug']);
                if ($candidate === '' || $candidate === 'default' || in_array($candidate, self::RESERVED_SLUGS, true)) {
                    throw new HttpException(422, 'Invalid custom link slug.', 'INVALID_SLUG');
                }
                if ($candidate !== $slug) {
                    $dup = $pdo->prepare('SELECT id FROM admission_forms WHERE slug = ? AND id <> ? LIMIT 1');
                    $dup->execute([$candidate, $id]);
                    if ($dup->fetch()) {
                        throw new HttpException(409, "Slug \"{$candidate}\" is already used by another form.", 'DUPLICATE_SLUG');
                    }
                    $slug = $candidate;
                }
            }

            // Ensure form is linked to a concrete route
            $routeId = $ex['route_id'] !== null ? (int) $ex['route_id'] : $this->findDefaultRouteId($pdo);
            if ($routeId === null) {
                $routeCode = $this->nextRouteCode($pdo);
                $pdo->prepare("INSERT INTO routes (route_code, route_name, start_point, end_point, is_active) VALUES (?, ?, 'First Stop', 'College Campus', 1)")
                    ->execute([$routeCode, $title]);
                $routeId = (int) $pdo->lastInsertId();
            }

            // Keep custom route name aligned with form title
            if (!$isDefault) {
                $pdo->prepare('UPDATE routes SET route_name = ?, is_active = 1 WHERE id = ?')->execute([$title, $routeId]);
            }

            $warnings = [];
            $stopIds = null;
            if (array_key_exists('stops', $b)) {
                $stopsInput = $this->parseStopsInput($b['stops']);
                if ($stopsInput === []) {
                    throw new HttpException(422, 'Keep at least one pickup stop on the form.', 'VALIDATION_ERROR');
                }
                $stopRes = $this->syncStops($pdo, $routeId, $stopsInput);
                $stopIds = $stopRes['stop_ids'];
                if ($stopRes['deactivated'] > 0) {
                    $warnings[] = "{$stopRes['deactivated']} removed stop(s) had assigned students so they were hidden instead of deleted.";
                }
            } else {
                $sStmt = $pdo->prepare('SELECT id FROM route_stops WHERE route_id = ? AND is_active = 1 ORDER BY stop_order ASC');
                $sStmt->execute([$routeId]);
                $stopIds = array_map('intval', $sStmt->fetchAll(\PDO::FETCH_COLUMN));
            }

            $tripIds = null;
            if (array_key_exists('trips', $b)) {
                $tripsInput = $this->parseTripsInput($b['trips']);
                if ($tripsInput === []) {
                    $tripsInput = [['id' => null, 'trip_name' => $title]];
                }
                $tripRes = $this->syncTrips($pdo, $routeId, $tripsInput);
                $tripIds = $tripRes['trip_ids'];
                if ($tripRes['deactivated'] > 0) {
                    $warnings[] = "{$tripRes['deactivated']} removed trip(s) had assigned students so they were hidden instead of deleted.";
                }
            } else {
                $tStmt = $pdo->prepare('SELECT id FROM trips WHERE route_id = ? AND is_active = 1 ORDER BY trip_number ASC, id ASC');
                $tStmt->execute([$routeId]);
                $tripIds = array_map('intval', $tStmt->fetchAll(\PDO::FETCH_COLUMN));
            }

            // Ensure every active trip x active stop has a trip_stop_times row
            $this->seedTripStopTimes($pdo, $tripIds, $stopIds);

            $tripIdsJson = $isDefault ? null : json_encode($tripIds);
            $pdo->prepare(
                'UPDATE admission_forms
                 SET slug = ?, title = ?, subtitle = ?, route_id = ?, trip_ids_json = ?, is_active = ?
                 WHERE id = ?'
            )->execute([$slug, $title, $subtitle, $routeId, $tripIdsJson, $isActive, $id]);

            return [
                'id'       => $id,
                'slug'     => $slug,
                'route_id' => $routeId,
                'form_url' => AdmissionCatalog::resolveFormUrl($slug),
                'warnings' => $warnings,
            ];
        });

        $msg = 'Form updated! Trips and stops synced.';
        if (!empty($result['warnings'])) {
            $msg .= ' ' . implode(' ', $result['warnings']);
        }
        Response::json($result, 200, $msg);
    }

    public function delete(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        Database::transaction(function (\PDO $pdo) use ($id): void {
            $chk = $pdo->prepare('SELECT id, slug, route_id FROM admission_forms WHERE id = ? FOR UPDATE');
            $chk->execute([$id]);
            $row = $chk->fetch();
            if (!$row) {
                throw new HttpException(404, 'Admission form not found.', 'NOT_FOUND');
            }
            if ((string) $row['slug'] === 'default') {
                throw new HttpException(409, 'The default admission form cannot be deleted. You can close it instead.', 'CANNOT_DELETE_DEFAULT');
            }

            $routeId = $row['route_id'] !== null ? (int) $row['route_id'] : null;
            $pdo->prepare('DELETE FROM admission_forms WHERE id = ?')->execute([$id]);

            if ($routeId !== null) {
                // Only clean up route if no other form references it
                $otherStmt = $pdo->prepare('SELECT COUNT(*) FROM admission_forms WHERE route_id = ?');
                $otherStmt->execute([$routeId]);
                if ((int) $otherStmt->fetchColumn() === 0) {
                    $usedStmt = $pdo->prepare(
                        'SELECT COUNT(*) FROM student_trip_assignments sta
                         INNER JOIN trips t ON t.id = sta.trip_id
                         WHERE t.route_id = ?'
                    );
                    $usedStmt->execute([$routeId]);
                    if ((int) $usedStmt->fetchColumn() === 0) {
                        $pdo->prepare('DELETE FROM routes WHERE id = ?')->execute([$routeId]);
                    } else {
                        $pdo->prepare('UPDATE routes SET is_active = 0 WHERE id = ?')->execute([$routeId]);
                        $pdo->prepare('UPDATE trips SET is_active = 0 WHERE route_id = ?')->execute([$routeId]);
                        $pdo->prepare('UPDATE route_stops SET is_active = 0 WHERE route_id = ?')->execute([$routeId]);
                    }
                }
            }
        });

        Response::json(null, 200, 'Admission form deleted');
    }

    /**
     * @param mixed $raw
     * @return list<array{id: ?int, label: string}>
     */
    private function parseStopsInput(mixed $raw): array
    {
        if (!is_array($raw)) {
            return [];
        }
        $out = [];
        $seen = [];
        foreach ($raw as $item) {
            if (is_string($item)) {
                $id = null;
                $label = trim($item);
            } elseif (is_array($item)) {
                $id = isset($item['id']) && is_numeric($item['id']) && (int) $item['id'] > 0 ? (int) $item['id'] : null;
                $label = trim((string) ($item['label'] ?? $item['form_option_label'] ?? ''));
            } else {
                continue;
            }
            if ($label === '') {
                continue;
            }
            $upper = strtoupper($label);
            if (isset($seen[$upper])) {
                throw new HttpException(422, "Duplicate stop name: \"{$label}\".", 'DUPLICATE_STOP_LABEL');
            }
            $seen[$upper] = true;
            $out[] = ['id' => $id, 'label' => substr($label, 0, 150)];
        }
        return $out;
    }

    /**
     * @param mixed $raw
     * @return list<array{id: ?int, trip_name: string}>
     */
    private function parseTripsInput(mixed $raw): array
    {
        if (!is_array($raw)) {
            return [];
        }
        $out = [];
        $seen = [];
        foreach ($raw as $item) {
            if (is_string($item)) {
                $id = null;
                $name = trim($item);
            } elseif (is_array($item)) {
                $id = isset($item['id']) && is_numeric($item['id']) && (int) $item['id'] > 0 ? (int) $item['id'] : null;
                $name = trim((string) ($item['trip_name'] ?? $item['name'] ?? ''));
            } else {
                continue;
            }
            if ($name === '') {
                continue;
            }
            $upper = strtoupper($name);
            if (isset($seen[$upper])) {
                throw new HttpException(422, "Duplicate trip name: \"{$name}\".", 'DUPLICATE_TRIP_NAME');
            }
            $seen[$upper] = true;
            $out[] = ['id' => $id, 'trip_name' => substr($name, 0, 100)];
        }
        return $out;
    }

    /**
     * @param list<array{id: ?int, label: string}> $stopsInput
     * @return array{stop_ids: list<int>, deactivated: int}
     */
    private function syncStops(\PDO $pdo, int $routeId, array $stopsInput): array
    {
        $existingStmt = $pdo->prepare('SELECT id, stop_code, form_option_label, is_active FROM route_stops WHERE route_id = ?');
        $existingStmt->execute([$routeId]);
        $existingById = [];
        $usedCodes = [];
        foreach ($existingStmt->fetchAll() as $row) {
            $existingById[(int) $row['id']] = $row;
            $usedCodes[strtoupper((string) $row['stop_code'])] = true;
        }

        // Default fee inherited from route's existing stops (or 1500)
        $feeStmt = $pdo->prepare('SELECT default_monthly_fee FROM route_stops WHERE route_id = ? AND default_monthly_fee > 0 ORDER BY stop_order ASC LIMIT 1');
        $feeStmt->execute([$routeId]);
        $feeVal = $feeStmt->fetchColumn();
        $defaultFee = $feeVal !== false ? (float) $feeVal : 1500.00;

        // Avoid uq_route_stop_form_label collisions during renames/swaps by giving existing rows a temp label first
        $keptIds = [];
        foreach ($stopsInput as $s) {
            if ($s['id'] !== null && isset($existingById[$s['id']])) {
                $keptIds[] = $s['id'];
            }
        }
        if ($keptIds !== []) {
            $tmpUpd = $pdo->prepare('UPDATE route_stops SET form_option_label = ? WHERE id = ?');
            foreach ($keptIds as $kid) {
                $tmpUpd->execute(["__TMP_STOP_{$kid}__" . bin2hex(random_bytes(3)), $kid]);
            }
        }

        $updStmt = $pdo->prepare(
            'UPDATE route_stops SET form_option_label = ?, display_name = ?, stop_order = ?, is_active = 1 WHERE id = ?'
        );
        $insStmt = $pdo->prepare(
            'INSERT INTO route_stops (route_id, stop_code, form_option_label, display_name, stop_order, default_monthly_fee, is_active)
             VALUES (?, ?, ?, ?, ?, ?, 1)'
        );

        $finalStopIds = [];
        $order = 1;
        foreach ($stopsInput as $s) {
            $label = $s['label'];
            $displayName = self::makeDisplayName($label);
            if ($s['id'] !== null && isset($existingById[$s['id']])) {
                $updStmt->execute([$label, $displayName, $order++, $s['id']]);
                $finalStopIds[] = $s['id'];
            } else {
                $code = $this->generateUniqueStopCode($label, $order, $usedCodes);
                $usedCodes[strtoupper($code)] = true;
                $insStmt->execute([$routeId, $code, $label, $displayName, $order++, $defaultFee]);
                $finalStopIds[] = (int) $pdo->lastInsertId();
            }
        }

        // Remove or deactivate active stops that were deleted from the form
        $deactivated = 0;
        $keptSet = array_flip($finalStopIds);
        $usedChk = $pdo->prepare('SELECT COUNT(*) FROM student_trip_assignments WHERE route_stop_id = ?');
        foreach ($existingById as $eid => $erow) {
            if (isset($keptSet[$eid]) || (int) $erow['is_active'] !== 1) {
                continue;
            }
            $usedChk->execute([$eid]);
            if ((int) $usedChk->fetchColumn() > 0) {
                $pdo->prepare('UPDATE route_stops SET is_active = 0 WHERE id = ?')->execute([$eid]);
                $deactivated++;
            } else {
                $pdo->prepare('DELETE FROM route_stops WHERE id = ?')->execute([$eid]);
            }
        }

        return ['stop_ids' => $finalStopIds, 'deactivated' => $deactivated];
    }

    /**
     * @param list<array{id: ?int, trip_name: string}> $tripsInput
     * @return array{trip_ids: list<int>, deactivated: int}
     */
    private function syncTrips(\PDO $pdo, int $routeId, array $tripsInput): array
    {
        $existingStmt = $pdo->prepare('SELECT id, trip_number, trip_name, is_active FROM trips WHERE route_id = ?');
        $existingStmt->execute([$routeId]);
        $existingById = [];
        $usedNumbers = [];
        foreach ($existingStmt->fetchAll() as $row) {
            $existingById[(int) $row['id']] = $row;
            $usedNumbers[strtoupper((string) $row['trip_number'])] = true;
        }

        $updStmt = $pdo->prepare('UPDATE trips SET trip_name = ?, is_active = 1 WHERE id = ?');
        $insStmt = $pdo->prepare(
            "INSERT INTO trips (route_id, bus_id, trip_number, trip_name, direction, departure_time, arrival_time, is_active)
             VALUES (?, NULL, ?, ?, 'BOTH', '07:00:00', '08:15:00', 1)"
        );

        $finalTripIds = [];
        $seq = 1;
        foreach ($tripsInput as $t) {
            if ($t['id'] !== null && isset($existingById[$t['id']])) {
                $updStmt->execute([$t['trip_name'], $t['id']]);
                $finalTripIds[] = $t['id'];
            } else {
                $tripNumber = $this->generateUniqueTripNumber($t['trip_name'], $seq, $usedNumbers);
                $usedNumbers[strtoupper($tripNumber)] = true;
                $insStmt->execute([$routeId, $tripNumber, $t['trip_name']]);
                $finalTripIds[] = (int) $pdo->lastInsertId();
            }
            $seq++;
        }

        // Remove or deactivate trips deleted from the form
        $deactivated = 0;
        $keptSet = array_flip($finalTripIds);
        $usedChk = $pdo->prepare('SELECT COUNT(*) FROM student_trip_assignments WHERE trip_id = ?');
        foreach ($existingById as $eid => $erow) {
            if (isset($keptSet[$eid]) || (int) $erow['is_active'] !== 1) {
                continue;
            }
            $usedChk->execute([$eid]);
            if ((int) $usedChk->fetchColumn() > 0) {
                $pdo->prepare('UPDATE trips SET is_active = 0 WHERE id = ?')->execute([$eid]);
                $deactivated++;
            } else {
                $pdo->prepare('DELETE FROM trips WHERE id = ?')->execute([$eid]);
            }
        }

        return ['trip_ids' => $finalTripIds, 'deactivated' => $deactivated];
    }

    /**
     * @param list<int> $tripIds
     * @param list<int> $stopIds
     */
    private function seedTripStopTimes(\PDO $pdo, array $tripIds, array $stopIds): void
    {
        if ($tripIds === [] || $stopIds === []) {
            return;
        }
        $ins = $pdo->prepare(
            'INSERT IGNORE INTO trip_stop_times (trip_id, route_stop_id, pickup_eta_time, drop_eta_time) VALUES (?, ?, NULL, NULL)'
        );
        foreach ($tripIds as $tid) {
            foreach ($stopIds as $sid) {
                $ins->execute([$tid, $sid]);
            }
        }
    }

    private function findDefaultRouteId(\PDO $pdo): ?int
    {
        $val = $pdo->query('SELECT id FROM routes WHERE is_active = 1 ORDER BY id ASC LIMIT 1')->fetchColumn();
        return $val !== false ? (int) $val : null;
    }

    private function nextRouteCode(\PDO $pdo): string
    {
        $rows = $pdo->query('SELECT UPPER(route_code) FROM routes')->fetchAll(\PDO::FETCH_COLUMN);
        $used = array_flip(array_map('strval', $rows));
        $n = 1;
        while (isset($used["R{$n}"])) {
            $n++;
        }
        return "R{$n}";
    }

    private function ensureUniqueSlug(\PDO $pdo, string $baseSlug): string
    {
        $stmt = $pdo->prepare('SELECT id FROM admission_forms WHERE slug = ? LIMIT 1');
        $candidate = substr($baseSlug, 0, 58);
        $n = 2;
        while (true) {
            $stmt->execute([$candidate]);
            if (!$stmt->fetch()) {
                return $candidate;
            }
            $candidate = substr($baseSlug, 0, 54) . '-' . $n++;
        }
    }

    /** @param array<string, bool> $usedCodes */
    private function generateUniqueStopCode(string $label, int $order, array $usedCodes): string
    {
        $code = '';
        if (preg_match('/^([A-Z0-9]{1,4})\.\s*/i', $label, $m)) {
            $code = strtoupper($m[1]);
        }
        if ($code === '' || isset($usedCodes[$code])) {
            $code = 'S' . $order;
            $suffix = 1;
            while (isset($usedCodes[strtoupper($code)])) {
                $code = 'S' . $order . '_' . $suffix++;
            }
        }
        return substr($code, 0, 10);
    }

    /** @param array<string, bool> $usedNumbers */
    private function generateUniqueTripNumber(string $tripName, int $seq, array $usedNumbers): string
    {
        $candidate = '';
        if (preg_match('/^TRIP\s*([A-Z0-9-]+)$/i', trim($tripName), $m)) {
            $candidate = strtoupper($m[1]);
        }
        if ($candidate === '' || isset($usedNumbers[$candidate])) {
            $n = $seq;
            while (isset($usedNumbers[(string) $n])) {
                $n++;
            }
            $candidate = (string) $n;
        }
        return substr($candidate, 0, 20);
    }

    private static function makeDisplayName(string $label): string
    {
        $clean = trim(preg_replace('/^[A-Z0-9]{1,4}\.\s*/i', '', $label) ?? $label);
        if ($clean === '') {
            $clean = $label;
        }
        return substr(mb_convert_case($clean, MB_CASE_TITLE, 'UTF-8'), 0, 150);
    }

    public static function slugify(string $raw): string
    {
        $lower = strtolower(trim($raw));
        $clean = preg_replace('/[^a-z0-9]+/', '-', $lower) ?? '';
        return substr(trim($clean, '-'), 0, 64);
    }
}
