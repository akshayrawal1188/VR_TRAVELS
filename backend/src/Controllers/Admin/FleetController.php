<?php
declare(strict_types=1);

namespace VRTravels\Controllers\Admin;

use VRTravels\Config\AdmissionCatalog;
use VRTravels\Config\Database;
use VRTravels\Services\NotificationService;
use VRTravels\Support\HttpException;
use VRTravels\Support\Request;
use VRTravels\Support\Response;
use VRTravels\Support\Validator;

final class FleetController
{
    public function __construct(private readonly NotificationService $notifications = new NotificationService()) {}

    /**
     * Unified overview of buses, routes, ordered stops (A–S), trips (1, 2) with occupancy & ETAs.
     */
    public function overview(Request $request): never
    {
        $pdo = Database::connection();

        $buses = $pdo->query('SELECT * FROM buses ORDER BY is_active DESC, bus_code ASC')->fetchAll();
        $routes = $pdo->query('SELECT * FROM routes WHERE is_active = 1 ORDER BY route_code ASC')->fetchAll();
        $stops = $pdo->query('SELECT * FROM route_stops WHERE is_active = 1 ORDER BY route_id ASC, stop_order ASC')->fetchAll();
        $trips = $pdo->query(
            "SELECT t.*, r.route_code, r.route_name, b.bus_code, b.registration_no, b.capacity AS bus_capacity,
                    b.driver_name, b.driver_phone,
                    (SELECT COUNT(*) FROM student_trip_assignments sta
                     INNER JOIN students s ON s.id = sta.student_id
                     WHERE sta.trip_id = t.id AND sta.is_active = 1 AND s.admission_status = 'APPROVED') AS assigned_count
             FROM trips t
             INNER JOIN routes r ON r.id = t.route_id
             LEFT JOIN buses b ON b.id = t.bus_id
             WHERE t.is_active = 1 AND r.is_active = 1
             ORDER BY r.route_code ASC, t.trip_number ASC"
        )->fetchAll();

        $stopTimes = $pdo->query('SELECT * FROM trip_stop_times')->fetchAll();
        $etaByTrip = [];
        foreach ($stopTimes as $st) {
            $etaByTrip[(int) $st['trip_id']][(int) $st['route_stop_id']] = [
                'pickup_eta_time' => $st['pickup_eta_time'],
                'drop_eta_time'   => $st['drop_eta_time'],
            ];
        }

        foreach ($buses as &$bus) {
            $bus['id'] = (int) $bus['id'];
            $bus['capacity'] = (int) $bus['capacity'];
            $bus['is_active'] = (int) $bus['is_active'];
        }
        unset($bus);

        foreach ($routes as &$route) {
            $route['id'] = (int) $route['id'];
            $route['distance_km'] = $route['distance_km'] !== null ? (float) $route['distance_km'] : null;
            $route['is_active'] = (int) $route['is_active'];
        }
        unset($route);

        foreach ($stops as &$stop) {
            $stop['id'] = (int) $stop['id'];
            $stop['route_id'] = (int) $stop['route_id'];
            $stop['stop_order'] = (int) $stop['stop_order'];
            $stop['default_monthly_fee'] = (float) $stop['default_monthly_fee'];
            $stop['is_active'] = (int) $stop['is_active'];
        }
        unset($stop);

        foreach ($trips as &$trip) {
            $tid = (int) $trip['id'];
            $trip['id'] = $tid;
            $trip['route_id'] = (int) $trip['route_id'];
            $trip['bus_id'] = $trip['bus_id'] !== null ? (int) $trip['bus_id'] : null;
            $trip['assigned_count'] = (int) $trip['assigned_count'];
            $trip['effective_capacity'] = $trip['capacity_override'] !== null
                ? (int) $trip['capacity_override']
                : ($trip['bus_capacity'] !== null ? (int) $trip['bus_capacity'] : null);
            $trip['stop_times'] = $etaByTrip[$tid] ?? new \stdClass();
        }
        unset($trip);

        Response::json([
            'buses'  => $buses,
            'routes' => $routes,
            'stops'  => $stops,
            'trips'  => $trips,
        ]);
    }

    public function createBus(Request $request): never
    {
        $b = $request->json();
        $code = Validator::requireString($b, 'bus_code', 'Bus code', 1, 30);
        $reg = Validator::requireString($b, 'registration_no', 'Registration number', 2, 40);
        $cap = Validator::requirePositiveInt($b, 'capacity', 'Capacity');

        $pdo = Database::connection();
        $pdo->prepare(
            'INSERT INTO buses (bus_code, registration_no, capacity, driver_name, driver_phone, conductor_name, conductor_phone, notes)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
        )->execute([
            $code,
            $reg,
            $cap,
            Validator::optionalString($b, 'driver_name', 120),
            Validator::optionalString($b, 'driver_phone', 20),
            Validator::optionalString($b, 'conductor_name', 120),
            Validator::optionalString($b, 'conductor_phone', 20),
            Validator::optionalString($b, 'notes', 500),
        ]);
        Response::json(['id' => (int) $pdo->lastInsertId()], 201, 'Bus added');
    }

    public function updateBus(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $b = $request->json();
        $pdo = Database::connection();
        $stmt = $pdo->prepare('SELECT * FROM buses WHERE id = ? LIMIT 1');
        $stmt->execute([$id]);
        $ex = $stmt->fetch();
        if (!$ex) {
            throw new HttpException(404, 'Bus not found.', 'NOT_FOUND');
        }

        $pdo->prepare(
            'UPDATE buses SET bus_code = ?, registration_no = ?, capacity = ?, driver_name = ?, driver_phone = ?,
                              conductor_name = ?, conductor_phone = ?, notes = ?, is_active = ?
             WHERE id = ?'
        )->execute([
            trim((string) ($b['bus_code'] ?? $ex['bus_code'])),
            trim((string) ($b['registration_no'] ?? $ex['registration_no'])),
            isset($b['capacity']) ? (int) $b['capacity'] : (int) $ex['capacity'],
            $b['driver_name'] ?? $ex['driver_name'],
            $b['driver_phone'] ?? $ex['driver_phone'],
            $b['conductor_name'] ?? $ex['conductor_name'],
            $b['conductor_phone'] ?? $ex['conductor_phone'],
            $b['notes'] ?? $ex['notes'],
            isset($b['is_active']) ? ((int) (bool) $b['is_active']) : (int) $ex['is_active'],
            $id,
        ]);
        Response::json(null, 200, 'Bus updated');
    }

    public function createRoute(Request $request): never
    {
        $b = $request->json();
        $code = strtoupper(Validator::requireString($b, 'route_code', 'Route code', 1, 30));
        $name = Validator::requireString($b, 'route_name', 'Route name', 2, 150);

        $pdo = Database::connection();
        $dup = $pdo->prepare('SELECT id FROM routes WHERE UPPER(route_code) = UPPER(?) LIMIT 1');
        $dup->execute([$code]);
        if ($dup->fetch()) {
            throw new HttpException(409, "Route code \"{$code}\" already exists. Choose a different code.", 'DUPLICATE_ROUTE_CODE');
        }

        $pdo->prepare(
            'INSERT INTO routes (route_code, route_name, start_point, end_point, distance_km) VALUES (?, ?, ?, ?, ?)'
        )->execute([
            $code,
            $name,
            Validator::optionalString($b, 'start_point', 150),
            Validator::optionalString($b, 'end_point', 150),
            isset($b['distance_km']) && is_numeric($b['distance_km']) ? (float) $b['distance_km'] : null,
        ]);
        Response::json([
            'id'         => (int) $pdo->lastInsertId(),
            'route_code' => $code,
            'route_name' => $name,
        ], 201, 'Route created');
    }

    public function updateRoute(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $b = $request->json();
        $pdo = Database::connection();
        $stmt = $pdo->prepare('SELECT * FROM routes WHERE id = ? LIMIT 1');
        $stmt->execute([$id]);
        $ex = $stmt->fetch();
        if (!$ex) {
            throw new HttpException(404, 'Route not found.', 'NOT_FOUND');
        }

        $pdo->prepare(
            'UPDATE routes SET route_code = ?, route_name = ?, start_point = ?, end_point = ?, distance_km = ?, is_active = ?
             WHERE id = ?'
        )->execute([
            trim((string) ($b['route_code'] ?? $ex['route_code'])),
            trim((string) ($b['route_name'] ?? $ex['route_name'])),
            array_key_exists('start_point', $b) ? (trim((string) ($b['start_point'] ?? '')) ?: null) : $ex['start_point'],
            array_key_exists('end_point', $b) ? (trim((string) ($b['end_point'] ?? '')) ?: null) : $ex['end_point'],
            array_key_exists('distance_km', $b) && is_numeric($b['distance_km']) ? (float) $b['distance_km'] : $ex['distance_km'],
            isset($b['is_active']) ? ((int) (bool) $b['is_active']) : (int) $ex['is_active'],
            $id,
        ]);
        Response::json(null, 200, 'Route updated');
    }

    public function deleteRoute(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $pdo = Database::connection();

        $chk = $pdo->prepare('SELECT id, route_name FROM routes WHERE id = ? LIMIT 1');
        $chk->execute([$id]);
        $route = $chk->fetch();
        if (!$route) {
            throw new HttpException(404, 'Route not found.', 'NOT_FOUND');
        }

        $activeStmt = $pdo->prepare(
            "SELECT COUNT(*) FROM student_trip_assignments sta
             INNER JOIN trips t ON t.id = sta.trip_id
             INNER JOIN students s ON s.id = sta.student_id
             WHERE t.route_id = ? AND sta.is_active = 1 AND s.admission_status = 'APPROVED'"
        );
        $activeStmt->execute([$id]);
        $activeCount = (int) $activeStmt->fetchColumn();
        if ($activeCount > 0) {
            throw new HttpException(
                409,
                "Cannot delete \"{$route['route_name']}\" because {$activeCount} active student(s) are assigned to its trips. Reassign students first (or delete only the individual empty trip).",
                'ROUTE_IN_USE'
            );
        }

        $histStmt = $pdo->prepare(
            'SELECT COUNT(*) FROM student_trip_assignments sta
             INNER JOIN trips t ON t.id = sta.trip_id
             WHERE t.route_id = ?'
        );
        $histStmt->execute([$id]);
        if ((int) $histStmt->fetchColumn() > 0) {
            Database::transaction(static function (\PDO $pdo) use ($id): void {
                $pdo->prepare('UPDATE routes SET is_active = 0 WHERE id = ?')->execute([$id]);
                $pdo->prepare('UPDATE trips SET is_active = 0 WHERE route_id = ?')->execute([$id]);
                $pdo->prepare('UPDATE route_stops SET is_active = 0 WHERE route_id = ?')->execute([$id]);
            });
            Response::json(null, 200, 'Route archived (past history preserved)');
        }

        $pdo->prepare('DELETE FROM routes WHERE id = ?')->execute([$id]);
        Response::json(null, 200, 'Route deleted');
    }

    /**
     * Returns all VR Travels admission form stops (A–S + any distinct stops received in admission_applications)
     * that are NOT already added to this route, so Admin can only select via checkboxes.
     */
    public function availableStops(Request $request): never
    {
        $routeId = (int) ($request->params['id'] ?? 0);
        $pdo = Database::connection();

        $rChk = $pdo->prepare('SELECT id FROM routes WHERE id = ? LIMIT 1');
        $rChk->execute([$routeId]);
        if (!$rChk->fetch()) {
            throw new HttpException(404, 'Route not found.', 'NOT_FOUND');
        }

        $catalog = $this->admissionFormStopCatalog($pdo);

        $existingStmt = $pdo->prepare('SELECT UPPER(form_option_label) FROM route_stops WHERE route_id = ?');
        $existingStmt->execute([$routeId]);
        $existingSet = array_flip(array_map('strval', $existingStmt->fetchAll(\PDO::FETCH_COLUMN)));

        $available = [];
        foreach ($catalog as $upperKey => $item) {
            if (!isset($existingSet[$upperKey])) {
                $available[] = $item;
            }
        }

        Response::json(['items' => $available]);
    }

    /**
     * Adds one or more stops strictly selected from the VR Travels admission form catalog (no manual typing allowed).
     */
    public function addStopsFromForm(Request $request): never
    {
        $routeId = (int) ($request->params['id'] ?? 0);
        $labels = $request->json()['form_option_labels'] ?? [];
        if (!is_array($labels) || $labels === []) {
            throw new HttpException(422, 'Select at least one stop from the admission form list.', 'VALIDATION_ERROR');
        }

        $pdo = Database::connection();
        $rChk = $pdo->prepare('SELECT id FROM routes WHERE id = ? LIMIT 1');
        $rChk->execute([$routeId]);
        if (!$rChk->fetch()) {
            throw new HttpException(404, 'Route not found.', 'NOT_FOUND');
        }

        $catalog = $this->admissionFormStopCatalog($pdo);

        // Strictly reject any label that isn't from the admission form catalog
        $validatedItems = [];
        foreach ($labels as $raw) {
            $upper = strtoupper(trim((string) $raw));
            if ($upper === '') {
                continue;
            }
            if (!isset($catalog[$upper])) {
                throw new HttpException(
                    422,
                    "Stop \"{$raw}\" is not in the admission form stop list. Manual stop entry is disabled.",
                    'INVALID_FORM_STOP'
                );
            }
            $validatedItems[$upper] = $catalog[$upper];
        }

        if ($validatedItems === []) {
            throw new HttpException(422, 'Select at least one valid admission form stop.', 'VALIDATION_ERROR');
        }

        $result = Database::transaction(function (\PDO $pdo) use ($routeId, $validatedItems): array {
            $existingStmt = $pdo->prepare('SELECT UPPER(form_option_label) FROM route_stops WHERE route_id = ?');
            $existingStmt->execute([$routeId]);
            $existingSet = array_flip(array_map('strval', $existingStmt->fetchAll(\PDO::FETCH_COLUMN)));

            $existingCodesStmt = $pdo->prepare('SELECT UPPER(stop_code) FROM route_stops WHERE route_id = ?');
            $existingCodesStmt->execute([$routeId]);
            $usedCodes = array_flip(array_map('strval', $existingCodesStmt->fetchAll(\PDO::FETCH_COLUMN)));

            $orderStmt = $pdo->prepare('SELECT COALESCE(MAX(stop_order), 0) FROM route_stops WHERE route_id = ?');
            $orderStmt->execute([$routeId]);
            $nextOrder = ((int) $orderStmt->fetchColumn()) + 1;

            $feeStmt = $pdo->prepare(
                'SELECT default_monthly_fee FROM route_stops WHERE route_id = ? AND default_monthly_fee > 0 ORDER BY stop_order ASC LIMIT 1'
            );
            $feeStmt->execute([$routeId]);
            $feeVal = $feeStmt->fetchColumn();
            $defaultFee = $feeVal !== false ? (float) $feeVal : 1500.00;

            $tripsStmt = $pdo->prepare('SELECT id FROM trips WHERE route_id = ? AND is_active = 1');
            $tripsStmt->execute([$routeId]);
            $tripIds = array_map('intval', $tripsStmt->fetchAll(\PDO::FETCH_COLUMN));

            $insStop = $pdo->prepare(
                'INSERT INTO route_stops (route_id, stop_code, form_option_label, display_name, stop_order, default_monthly_fee, is_active)
                 VALUES (?, ?, ?, ?, ?, ?, 1)'
            );
            $insEta = $pdo->prepare(
                'INSERT IGNORE INTO trip_stop_times (trip_id, route_stop_id, pickup_eta_time, drop_eta_time) VALUES (?, ?, NULL, NULL)'
            );

            $added = 0;
            $skipped = 0;
            foreach ($validatedItems as $upper => $item) {
                if (isset($existingSet[$upper])) {
                    $skipped++;
                    continue;
                }

                $code = strtoupper($item['stop_code']);
                if ($code === '' || isset($usedCodes[$code])) {
                    $code = 'S' . $nextOrder;
                    $suffix = 1;
                    while (isset($usedCodes[$code])) {
                        $code = 'S' . $nextOrder . '_' . $suffix++;
                    }
                }
                $usedCodes[$code] = true;

                $insStop->execute([
                    $routeId,
                    substr($code, 0, 10),
                    substr($item['form_option_label'], 0, 150),
                    substr($item['display_name'], 0, 150),
                    $nextOrder++,
                    $defaultFee,
                ]);
                $newStopId = (int) $pdo->lastInsertId();
                foreach ($tripIds as $tid) {
                    $insEta->execute([$tid, $newStopId]);
                }
                $added++;
            }

            return ['added' => $added, 'skipped' => $skipped];
        });

        Response::json($result, 201, "Added {$result['added']} stop(s) from admission form");
    }

    /**
     * Builds the canonical stop catalog from AdmissionCatalog::STOPS + admission_applications submissions.
     *
     * @return array<string, array{stop_code: string, form_option_label: string, display_name: string, source: string}>
     */
    private function admissionFormStopCatalog(\PDO $pdo): array
    {
        $catalog = [];

        // 1. Canonical 19 stops (A–S)
        foreach (AdmissionCatalog::STOPS as $code => $label) {
            $clean = preg_replace('/^[A-Z0-9]{1,4}\.\s*/i', '', $label) ?? $label;
            $display = mb_convert_case($clean, MB_CASE_TITLE, 'UTF-8');
            $catalog[strtoupper($label)] = [
                'stop_code'         => (string) $code,
                'form_option_label' => (string) $label,
                'display_name'      => $display,
                'source'            => 'ADMISSION_FORM',
            ];
        }

        // 2. Any extra active stops added by Admin on the Stops tab (keeps all routes + Admission Form synced)
        $routeStopRows = $pdo->query(
            "SELECT DISTINCT stop_code, form_option_label, display_name
             FROM route_stops
             WHERE is_active = 1 AND TRIM(form_option_label) <> ''
             ORDER BY stop_order ASC, id ASC"
        )->fetchAll();
        foreach ($routeStopRows as $rs) {
            $label = trim((string) $rs['form_option_label']);
            $upper = strtoupper($label);
            if ($label === '' || isset($catalog[$upper])) {
                continue;
            }
            $catalog[$upper] = [
                'stop_code'         => strtoupper((string) $rs['stop_code']),
                'form_option_label' => $label,
                'display_name'      => trim((string) $rs['display_name']) ?: $label,
                'source'            => 'ADMIN_ADDED',
            ];
        }

        // 3. Any extra distinct stops submitted via the admission form
        $rows = $pdo->query(
            "SELECT DISTINCT TRIM(pickup_stop_raw) AS lbl FROM admission_applications WHERE TRIM(pickup_stop_raw) <> '' ORDER BY lbl ASC"
        )->fetchAll(\PDO::FETCH_COLUMN);

        $extraIdx = 1;
        foreach ($rows as $rawLabel) {
            $label = trim((string) $rawLabel);
            $upper = strtoupper($label);
            if ($label === '' || isset($catalog[$upper])) {
                continue;
            }
            $code = AdmissionCatalog::extractStopCode($label);
            if ($code === null && preg_match('/^([A-Z0-9]{1,4})\.\s*/i', $label, $m)) {
                $code = strtoupper($m[1]);
            }
            if ($code === null) {
                $code = 'F' . $extraIdx++;
            }
            $clean = preg_replace('/^[A-Z0-9]{1,4}\.\s*/i', '', $label) ?? $label;
            $catalog[$upper] = [
                'stop_code'         => $code,
                'form_option_label' => $label,
                'display_name'      => mb_convert_case($clean !== '' ? $clean : $label, MB_CASE_TITLE, 'UTF-8'),
                'source'            => 'FORM_SUBMISSION',
            ];
        }

        return $catalog;
    }

    public function createStop(Request $request): never
    {
        $routeId = (int) ($request->params['id'] ?? 0);
        $b = $request->json();
        $stopCode = strtoupper(Validator::requireString($b, 'stop_code', 'Stop code', 1, 10));
        $formLabel = Validator::requireString($b, 'form_option_label', 'Form option label', 2, 150);
        $displayName = Validator::optionalString($b, 'display_name', 150) ?? $formLabel;
        $order = Validator::requirePositiveInt($b, 'stop_order', 'Stop order');
        $fee = Validator::requireAmount($b, 'default_monthly_fee', 'Default monthly fee', true);

        $pdo = Database::connection();

        // Friendly duplicate guards on same route
        $dupCode = $pdo->prepare('SELECT id FROM route_stops WHERE route_id = ? AND UPPER(stop_code) = UPPER(?) LIMIT 1');
        $dupCode->execute([$routeId, $stopCode]);
        if ($dupCode->fetch()) {
            throw new HttpException(409, "Stop code \"{$stopCode}\" already exists on this route. Choose another code.", 'DUPLICATE_STOP_CODE');
        }
        $dupLabel = $pdo->prepare('SELECT id FROM route_stops WHERE route_id = ? AND UPPER(form_option_label) = UPPER(?) LIMIT 1');
        $dupLabel->execute([$routeId, $formLabel]);
        if ($dupLabel->fetch()) {
            throw new HttpException(409, "Stop \"{$formLabel}\" already exists on this route.", 'DUPLICATE_STOP_LABEL');
        }

        $pdo->prepare(
            'INSERT INTO route_stops (route_id, stop_code, form_option_label, display_name, stop_order, default_monthly_fee, is_active)
             VALUES (?, ?, ?, ?, ?, ?, 1)'
        )->execute([$routeId, $stopCode, $formLabel, $displayName, $order, $fee]);
        $stopId = (int) $pdo->lastInsertId();

        // Ensure every active trip on this route gets a trip_stop_times row immediately
        $tripRows = $pdo->prepare('SELECT id FROM trips WHERE route_id = ? AND is_active = 1');
        $tripRows->execute([$routeId]);
        $insEta = $pdo->prepare(
            'INSERT IGNORE INTO trip_stop_times (trip_id, route_stop_id, pickup_eta_time, drop_eta_time) VALUES (?, ?, NULL, NULL)'
        );
        foreach ($tripRows->fetchAll(\PDO::FETCH_COLUMN) as $tid) {
            $insEta->execute([(int) $tid, $stopId]);
        }

        // Optionally seed stop ETA for a specific trip right away
        $pickupEta = self::normalizeTimeInput($b['pickup_eta_time'] ?? null);
        $dropEta = self::normalizeTimeInput($b['drop_eta_time'] ?? null);
        if (!empty($b['trip_id']) && is_numeric($b['trip_id']) && ($pickupEta !== null || $dropEta !== null)) {
            $pdo->prepare(
                'INSERT INTO trip_stop_times (trip_id, route_stop_id, pickup_eta_time, drop_eta_time)
                 VALUES (?, ?, ?, ?)
                 ON DUPLICATE KEY UPDATE pickup_eta_time = VALUES(pickup_eta_time), drop_eta_time = VALUES(drop_eta_time)'
            )->execute([(int) $b['trip_id'], $stopId, $pickupEta, $dropEta]);
        }

        Response::json([
            'id'                => $stopId,
            'stop_code'         => $stopCode,
            'form_option_label' => $formLabel,
            'display_name'      => $displayName,
        ], 201, 'Stop added to route');
    }

    /**
     * Converts 0-based stop index into Excel-style stop codes: 0->A, 25->Z, 26->AA, 27->AB...
     */
    public static function indexToStopCode(int $index): string
    {
        $n = max(0, $index);
        $code = '';
        do {
            $code = chr(65 + ($n % 26)) . $code;
            $n = intdiv($n, 26) - 1;
        } while ($n >= 0);
        return $code;
    }

    /**
     * Reorders all active stops on a route using drag-and-drop sequence,
     * automatically re-lettering stop_code & form_option_label prefix to A, B, C...
     * Safely avoids UNIQUE constraint collisions using a two-phase temporary rename.
     */
    public function reorderStops(Request $request): never
    {
        $routeId = (int) ($request->params['id'] ?? 0);
        $b = $request->json();
        $stopIds = $b['stop_ids'] ?? [];
        $notifyStudents = !array_key_exists('notify_students', $b) || (bool) $b['notify_students'];
        $adminUserId = (int) $request->auth['user_id'];

        if (!is_array($stopIds) || $stopIds === []) {
            throw new HttpException(422, 'Provide ordered stop_ids.', 'VALIDATION_ERROR');
        }

        $pdo = Database::connection();
        $changes = Database::transaction(function (\PDO $pdo) use ($routeId, $stopIds): array {
            $rChk = $pdo->prepare('SELECT id, route_name FROM routes WHERE id = ? LIMIT 1');
            $rChk->execute([$routeId]);
            $route = $rChk->fetch();
            if (!$route) {
                throw new HttpException(404, 'Route not found.', 'NOT_FOUND');
            }

            $allStmt = $pdo->prepare(
                'SELECT id, stop_code, form_option_label, display_name, stop_order
                 FROM route_stops WHERE route_id = ? AND is_active = 1
                 ORDER BY stop_order ASC, id ASC FOR UPDATE'
            );
            $allStmt->execute([$routeId]);
            $existingRows = $allStmt->fetchAll();
            $existingById = [];
            foreach ($existingRows as $row) {
                $existingById[(int) $row['id']] = $row;
            }
            if ($existingById === []) {
                return ['updated' => 0, 'changed_stops' => [], 'route_name' => (string) $route['route_name']];
            }

            // Build final ordered list (any omitted active stops stay appended in old order)
            $orderedIds = [];
            $seen = [];
            foreach ($stopIds as $rawId) {
                $sid = (int) $rawId;
                if ($sid > 0 && isset($existingById[$sid]) && !isset($seen[$sid])) {
                    $orderedIds[] = $sid;
                    $seen[$sid] = true;
                }
            }
            foreach ($existingRows as $row) {
                $sid = (int) $row['id'];
                if (!isset($seen[$sid])) {
                    $orderedIds[] = $sid;
                }
            }

            // Check inactive rows' codes so we don't collide with archived stops
            $inactiveStmt = $pdo->prepare('SELECT UPPER(stop_code), UPPER(form_option_label) FROM route_stops WHERE route_id = ? AND is_active = 0');
            $inactiveStmt->execute([$routeId]);
            $reservedCodes = [];
            $reservedLabels = [];
            foreach ($inactiveStmt->fetchAll(\PDO::FETCH_NUM) as $pair) {
                $reservedCodes[(string) $pair[0]] = true;
                $reservedLabels[(string) $pair[1]] = true;
            }

            // Phase 1: assign collision-free temporary stop_code & form_option_label
            $tmpStmt = $pdo->prepare('UPDATE route_stops SET stop_code = ?, form_option_label = ? WHERE id = ?');
            foreach ($orderedIds as $sid) {
                $tok = bin2hex(random_bytes(2));
                $tmpStmt->execute(["_T{$sid}", "__TMP_{$sid}_{$tok}", $sid]);
            }

            // Phase 2: write final sequential stop_order + auto A, B, C... codes & prefixes
            $updStmt = $pdo->prepare(
                'UPDATE route_stops SET stop_code = ?, form_option_label = ?, stop_order = ? WHERE id = ?'
            );
            $changedStops = [];
            foreach ($orderedIds as $idx => $sid) {
                $old = $existingById[$sid];
                $newCode = self::indexToStopCode($idx);
                $suffixNum = 1;
                while (isset($reservedCodes[strtoupper($newCode)])) {
                    $newCode = self::indexToStopCode($idx) . $suffixNum++;
                }
                $reservedCodes[strtoupper($newCode)] = true;

                $oldLabel = (string) $old['form_option_label'];
                $baseName = trim((string) (preg_replace('/^[A-Z0-9]{1,5}\.\s*/i', '', $oldLabel) ?? $oldLabel));
                if ($baseName === '') {
                    $baseName = trim((string) $old['display_name']);
                }
                $newLabel = substr("{$newCode}. {$baseName}", 0, 150);
                if (isset($reservedLabels[strtoupper($newLabel)])) {
                    $newLabel = substr("{$newCode}. {$baseName} ({$sid})", 0, 150);
                }
                $reservedLabels[strtoupper($newLabel)] = true;

                $updStmt->execute([$newCode, $newLabel, $idx + 1, $sid]);

                if ((string) $old['stop_code'] !== $newCode || $oldLabel !== $newLabel) {
                    $changedStops[$sid] = [
                        'old_label' => $oldLabel,
                        'new_label' => $newLabel,
                        'new_code'  => $newCode,
                    ];
                }
            }

            return [
                'updated'       => count($orderedIds),
                'changed_stops' => $changedStops,
                'route_name'    => (string) $route['route_name'],
            ];
        });

        $notified = 0;
        if ($notifyStudents && !empty($changes['changed_stops'])) {
            $changedIds = array_keys($changes['changed_stops']);
            $ph = implode(',', array_fill(0, count($changedIds), '?'));
            $stStmt = $pdo->prepare(
                "SELECT DISTINCT s.user_id, sta.route_stop_id
                 FROM student_trip_assignments sta
                 INNER JOIN students s ON s.id = sta.student_id
                 WHERE sta.is_active = 1 AND s.admission_status = 'APPROVED'
                   AND sta.route_stop_id IN ({$ph})"
            );
            $stStmt->execute($changedIds);
            $specs = [];
            foreach ($stStmt->fetchAll() as $row) {
                $info = $changes['changed_stops'][(int) $row['route_stop_id']];
                $specs[] = [
                    'user_id'    => (int) $row['user_id'],
                    'type'       => 'ROUTE_CHANGED',
                    'title'      => 'Bus Route Updated',
                    'body'       => "Your stop label on {$changes['route_name']} is now {$info['new_label']} (was {$info['old_label']}).",
                    'data'       => ['route' => '/student/route'],
                    'created_by' => $adminUserId,
                ];
            }
            if ($specs !== []) {
                $this->notifications->sendBatchNotifications($specs, true, false);
                $notified = count($specs);
            }
        }

        Response::json([
            'updated'  => $changes['updated'],
            'notified' => $notified,
        ], 200, "Stops reordered (A–" . self::indexToStopCode(max(0, $changes['updated'] - 1)) . ")" . ($notified > 0 ? " · {$notified} student(s) notified" : ''));
    }

    public function updateStop(Request $request): never
    {
        $stopId = (int) ($request->params['id'] ?? 0);
        $b = $request->json();
        $notifyStudents = !array_key_exists('notify_students', $b) || (bool) $b['notify_students'];
        $adminUserId = (int) $request->auth['user_id'];
        $pdo = Database::connection();
        $stmt = $pdo->prepare('SELECT * FROM route_stops WHERE id = ? LIMIT 1');
        $stmt->execute([$stopId]);
        $ex = $stmt->fetch();
        if (!$ex) {
            throw new HttpException(404, 'Stop not found.', 'NOT_FOUND');
        }

        $newDisplay = trim((string) ($b['display_name'] ?? $ex['display_name']));
        $newLabel = trim((string) ($b['form_option_label'] ?? $ex['form_option_label']));
        $oldLabel = (string) $ex['form_option_label'];

        $pdo->prepare(
            'UPDATE route_stops SET display_name = ?, form_option_label = ?, stop_order = ?, default_monthly_fee = ?, is_active = ? WHERE id = ?'
        )->execute([
            $newDisplay,
            $newLabel,
            isset($b['stop_order']) ? (int) $b['stop_order'] : (int) $ex['stop_order'],
            isset($b['default_monthly_fee']) && is_numeric($b['default_monthly_fee']) ? round((float) $b['default_monthly_fee'], 2) : (float) $ex['default_monthly_fee'],
            isset($b['is_active']) ? ((int) (bool) $b['is_active']) : (int) $ex['is_active'],
            $stopId,
        ]);

        $notified = 0;
        if ($notifyStudents && ($newLabel !== $oldLabel || $newDisplay !== (string) $ex['display_name'])) {
            $stStmt = $pdo->prepare(
                "SELECT DISTINCT s.user_id
                 FROM student_trip_assignments sta
                 INNER JOIN students s ON s.id = sta.student_id
                 WHERE sta.route_stop_id = ? AND sta.is_active = 1 AND s.admission_status = 'APPROVED'"
            );
            $stStmt->execute([$stopId]);
            $specs = [];
            foreach ($stStmt->fetchAll(\PDO::FETCH_COLUMN) as $uid) {
                $specs[] = [
                    'user_id'    => (int) $uid,
                    'type'       => 'ROUTE_CHANGED',
                    'title'      => 'Pickup Stop Updated',
                    'body'       => "Your pickup stop has been updated from {$oldLabel} to {$newLabel}.",
                    'data'       => ['route' => '/student/route'],
                    'created_by' => $adminUserId,
                ];
            }
            if ($specs !== []) {
                $this->notifications->sendBatchNotifications($specs, true, false);
                $notified = count($specs);
            }
        }

        Response::json(['notified' => $notified], 200, $notified > 0 ? "Stop updated · {$notified} student(s) notified" : 'Stop updated');
    }

    public function deleteStop(Request $request): never
    {
        $stopId = (int) ($request->params['id'] ?? 0);
        $pdo = Database::connection();

        $chk = $pdo->prepare('SELECT id, form_option_label FROM route_stops WHERE id = ? LIMIT 1');
        $chk->execute([$stopId]);
        $stop = $chk->fetch();
        if (!$stop) {
            throw new HttpException(404, 'Stop not found.', 'NOT_FOUND');
        }

        $activeStmt = $pdo->prepare(
            "SELECT COUNT(*) FROM student_trip_assignments sta
             INNER JOIN students s ON s.id = sta.student_id
             WHERE sta.route_stop_id = ? AND sta.is_active = 1 AND s.admission_status = 'APPROVED'"
        );
        $activeStmt->execute([$stopId]);
        $activeCount = (int) $activeStmt->fetchColumn();
        if ($activeCount > 0) {
            throw new HttpException(
                409,
                "Cannot delete \"{$stop['form_option_label']}\" because {$activeCount} active student(s) use this stop.",
                'STOP_IN_USE',
                ['active_student_count' => $activeCount]
            );
        }

        $histStmt = $pdo->prepare('SELECT COUNT(*) FROM student_trip_assignments WHERE route_stop_id = ?');
        $histStmt->execute([$stopId]);
        if ((int) $histStmt->fetchColumn() > 0) {
            $pdo->prepare('UPDATE route_stops SET is_active = 0 WHERE id = ?')->execute([$stopId]);
            Response::json(null, 200, 'Stop archived (past history preserved)');
        }

        $pdo->prepare('DELETE FROM route_stops WHERE id = ?')->execute([$stopId]);
        Response::json(null, 200, 'Stop deleted');
    }

    /**
     * Atomically moves all active students from one stop to a replacement stop,
     * sends ROUTE_CHANGED notifications to every affected student, and deletes/archives the old stop.
     */
    public function reassignAndDeleteStop(Request $request): never
    {
        $stopId = (int) ($request->params['id'] ?? 0);
        $b = $request->json();
        $replacementStopId = Validator::requirePositiveInt($b, 'replacement_stop_id', 'Replacement stop');
        $notifyStudents = !array_key_exists('notify_students', $b) || (bool) $b['notify_students'];
        $adminUserId = (int) $request->auth['user_id'];

        if ($replacementStopId === $stopId) {
            throw new HttpException(422, 'Replacement stop must be different from the stop being deleted.', 'VALIDATION_ERROR');
        }

        $result = Database::transaction(function (\PDO $pdo) use ($stopId, $replacementStopId): array {
            $oldStmt = $pdo->prepare('SELECT id, route_id, form_option_label FROM route_stops WHERE id = ? FOR UPDATE');
            $oldStmt->execute([$stopId]);
            $oldStop = $oldStmt->fetch();
            if (!$oldStop) {
                throw new HttpException(404, 'Stop not found.', 'NOT_FOUND');
            }

            $newStmt = $pdo->prepare('SELECT id, route_id, form_option_label FROM route_stops WHERE id = ? AND is_active = 1 FOR UPDATE');
            $newStmt->execute([$replacementStopId]);
            $newStop = $newStmt->fetch();
            if (!$newStop) {
                throw new HttpException(422, 'Replacement stop not found or inactive.', 'INVALID_STOP');
            }
            if ((int) $newStop['route_id'] !== (int) $oldStop['route_id']) {
                throw new HttpException(422, 'Replacement stop must belong to the same route.', 'ROUTE_MISMATCH');
            }

            $affectedStmt = $pdo->prepare(
                "SELECT sta.id AS assignment_id, s.user_id, s.full_name
                 FROM student_trip_assignments sta
                 INNER JOIN students s ON s.id = sta.student_id
                 WHERE sta.route_stop_id = ? AND sta.is_active = 1 AND s.admission_status = 'APPROVED'"
            );
            $affectedStmt->execute([$stopId]);
            $affected = $affectedStmt->fetchAll();

            if ($affected !== []) {
                $pdo->prepare('UPDATE student_trip_assignments SET route_stop_id = ? WHERE route_stop_id = ? AND is_active = 1')
                    ->execute([$replacementStopId, $stopId]);
            }

            $histStmt = $pdo->prepare('SELECT COUNT(*) FROM student_trip_assignments WHERE route_stop_id = ?');
            $histStmt->execute([$stopId]);
            if ((int) $histStmt->fetchColumn() > 0) {
                $pdo->prepare('UPDATE route_stops SET is_active = 0 WHERE id = ?')->execute([$stopId]);
            } else {
                $pdo->prepare('DELETE FROM route_stops WHERE id = ?')->execute([$stopId]);
            }

            return [
                'old_label' => (string) $oldStop['form_option_label'],
                'new_label' => (string) $newStop['form_option_label'],
                'affected'  => $affected,
            ];
        });

        $notified = 0;
        if ($notifyStudents && $result['affected'] !== []) {
            $specs = [];
            foreach ($result['affected'] as $row) {
                $specs[] = [
                    'user_id'    => (int) $row['user_id'],
                    'type'       => 'ROUTE_CHANGED',
                    'title'      => 'Pickup Stop Changed',
                    'body'       => "Your pickup stop has been moved from {$result['old_label']} to {$result['new_label']}.",
                    'data'       => ['route' => '/student/route'],
                    'created_by' => $adminUserId,
                ];
            }
            $this->notifications->sendBatchNotifications($specs, true, false);
            $notified = count($specs);
        }

        Response::json([
            'moved_students' => count($result['affected']),
            'notified'       => $notified,
        ], 200, "Moved " . count($result['affected']) . " student(s) to {$result['new_label']} and removed {$result['old_label']}");
    }

    public function createTrip(Request $request): never
    {
        $b = $request->json();
        $routeId = Validator::requirePositiveInt($b, 'route_id', 'Route');
        $tripNumber = Validator::requireString($b, 'trip_number', 'Trip number', 1, 20);
        $tripName = Validator::requireString($b, 'trip_name', 'Trip name', 2, 100);
        $direction = isset($b['direction'])
            ? Validator::requireEnum($b, 'direction', 'Direction', ['MORNING_PICKUP', 'EVENING_DROP', 'BOTH'])
            : 'BOTH';

        $pdo = Database::connection();
        $rChk = $pdo->prepare('SELECT id FROM routes WHERE id = ? LIMIT 1');
        $rChk->execute([$routeId]);
        if (!$rChk->fetch()) {
            throw new HttpException(404, 'Selected route not found.', 'NOT_FOUND');
        }

        $dup = $pdo->prepare('SELECT id FROM trips WHERE route_id = ? AND UPPER(trip_number) = UPPER(?) LIMIT 1');
        $dup->execute([$routeId, $tripNumber]);
        if ($dup->fetch()) {
            throw new HttpException(409, "Trip number \"{$tripNumber}\" already exists on this route.", 'DUPLICATE_TRIP_NUMBER');
        }

        $tripId = Database::transaction(function (\PDO $pdo) use ($b, $routeId, $tripNumber, $tripName, $direction): int {
            $pdo->prepare(
                'INSERT INTO trips (route_id, bus_id, trip_number, trip_name, direction, departure_time, arrival_time, capacity_override)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
            )->execute([
                $routeId,
                isset($b['bus_id']) && is_numeric($b['bus_id']) && (int) $b['bus_id'] > 0 ? (int) $b['bus_id'] : null,
                $tripNumber,
                $tripName,
                $direction,
                Validator::optionalString($b, 'departure_time', 10),
                Validator::optionalString($b, 'arrival_time', 10),
                isset($b['capacity_override']) && is_numeric($b['capacity_override']) ? (int) $b['capacity_override'] : null,
            ]);
            $newTripId = (int) $pdo->lastInsertId();

            // Auto-seed trip_stop_times rows for every active stop already on this route
            $stopsStmt = $pdo->prepare('SELECT id FROM route_stops WHERE route_id = ? AND is_active = 1 ORDER BY stop_order ASC');
            $stopsStmt->execute([$routeId]);
            $insEta = $pdo->prepare(
                'INSERT IGNORE INTO trip_stop_times (trip_id, route_stop_id, pickup_eta_time, drop_eta_time) VALUES (?, ?, NULL, NULL)'
            );
            foreach ($stopsStmt->fetchAll(\PDO::FETCH_COLUMN) as $sid) {
                $insEta->execute([$newTripId, (int) $sid]);
            }

            return $newTripId;
        });

        Response::json(['id' => $tripId], 201, 'Trip created');
    }

    public function updateTrip(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $b = $request->json();
        $pdo = Database::connection();
        $stmt = $pdo->prepare('SELECT * FROM trips WHERE id = ? LIMIT 1');
        $stmt->execute([$id]);
        $ex = $stmt->fetch();
        if (!$ex) {
            throw new HttpException(404, 'Trip not found.', 'NOT_FOUND');
        }

        $pdo->prepare(
            'UPDATE trips SET bus_id = ?, trip_name = ?, direction = ?, departure_time = ?, arrival_time = ?, capacity_override = ?, is_active = ? WHERE id = ?'
        )->execute([
            array_key_exists('bus_id', $b) ? ((int) $b['bus_id'] ?: null) : $ex['bus_id'],
            trim((string) ($b['trip_name'] ?? $ex['trip_name'])),
            isset($b['direction']) ? strtoupper((string) $b['direction']) : $ex['direction'],
            $b['departure_time'] ?? $ex['departure_time'],
            $b['arrival_time'] ?? $ex['arrival_time'],
            array_key_exists('capacity_override', $b) ? ((int) $b['capacity_override'] ?: null) : $ex['capacity_override'],
            isset($b['is_active']) ? ((int) (bool) $b['is_active']) : (int) $ex['is_active'],
            $id,
        ]);
        Response::json(null, 200, 'Trip updated');
    }

    /**
     * Deletes a single trip (safe even when OTHER trips on the same route have students).
     * Blocks only when active APPROVED students are assigned to THIS specific trip.
     */
    public function deleteTrip(Request $request): never
    {
        $tripId = (int) ($request->params['id'] ?? 0);
        $pdo = Database::connection();

        $chk = $pdo->prepare('SELECT id, trip_name FROM trips WHERE id = ? LIMIT 1');
        $chk->execute([$tripId]);
        $trip = $chk->fetch();
        if (!$trip) {
            throw new HttpException(404, 'Trip not found.', 'NOT_FOUND');
        }

        $activeStmt = $pdo->prepare(
            "SELECT COUNT(*) FROM student_trip_assignments sta
             INNER JOIN students s ON s.id = sta.student_id
             WHERE sta.trip_id = ? AND sta.is_active = 1 AND s.admission_status = 'APPROVED'"
        );
        $activeStmt->execute([$tripId]);
        $activeCount = (int) $activeStmt->fetchColumn();
        if ($activeCount > 0) {
            throw new HttpException(
                409,
                "Cannot delete \"{$trip['trip_name']}\" because {$activeCount} active student(s) are assigned to this trip. Reassign them first.",
                'TRIP_IN_USE',
                ['active_student_count' => $activeCount]
            );
        }

        $histStmt = $pdo->prepare('SELECT COUNT(*) FROM student_trip_assignments WHERE trip_id = ?');
        $histStmt->execute([$tripId]);
        if ((int) $histStmt->fetchColumn() > 0) {
            $pdo->prepare('UPDATE trips SET is_active = 0 WHERE id = ?')->execute([$tripId]);
            Response::json(null, 200, 'Trip archived (past history preserved)');
        }

        $pdo->prepare('DELETE FROM trips WHERE id = ?')->execute([$tripId]);
        Response::json(null, 200, 'Trip deleted');
    }

    public function updateTripStopTimes(Request $request): never
    {
        $tripId = (int) ($request->params['id'] ?? 0);
        $b = $request->json();
        $items = $b['stop_times'] ?? [];
        $notifyStudents = !array_key_exists('notify_students', $b) || (bool) $b['notify_students'];
        $adminUserId = (int) $request->auth['user_id'];
        if (!is_array($items)) {
            throw new HttpException(422, 'stop_times array is required.', 'VALIDATION_ERROR');
        }

        $pdo = Database::connection();
        $oldStmt = $pdo->prepare('SELECT route_stop_id, pickup_eta_time, drop_eta_time FROM trip_stop_times WHERE trip_id = ?');
        $oldStmt->execute([$tripId]);
        $oldByStop = [];
        foreach ($oldStmt->fetchAll() as $r) {
            $oldByStop[(int) $r['route_stop_id']] = [
                'pickup' => $r['pickup_eta_time'],
                'drop'   => $r['drop_eta_time'],
            ];
        }

        $stmt = $pdo->prepare(
            'INSERT INTO trip_stop_times (trip_id, route_stop_id, pickup_eta_time, drop_eta_time)
             VALUES (?, ?, ?, ?)
             ON DUPLICATE KEY UPDATE pickup_eta_time = VALUES(pickup_eta_time), drop_eta_time = VALUES(drop_eta_time)'
        );
        $changedStopTimes = [];
        foreach ($items as $item) {
            $stopId = (int) ($item['route_stop_id'] ?? 0);
            if ($stopId <= 0) {
                continue;
            }
            $pickup = self::normalizeTimeInput($item['pickup_eta_time'] ?? null);
            $drop = self::normalizeTimeInput($item['drop_eta_time'] ?? null);
            $stmt->execute([$tripId, $stopId, $pickup, $drop]);

            $prev = $oldByStop[$stopId] ?? ['pickup' => null, 'drop' => null];
            if ($prev['pickup'] !== $pickup || $prev['drop'] !== $drop) {
                $changedStopTimes[$stopId] = ['pickup' => $pickup, 'drop' => $drop];
            }
        }

        $notified = 0;
        if ($notifyStudents && $changedStopTimes !== []) {
            $ids = array_keys($changedStopTimes);
            $ph = implode(',', array_fill(0, count($ids), '?'));
            $stStmt = $pdo->prepare(
                "SELECT DISTINCT s.user_id, sta.route_stop_id, rs.form_option_label, t.trip_name
                 FROM student_trip_assignments sta
                 INNER JOIN students s ON s.id = sta.student_id
                 INNER JOIN route_stops rs ON rs.id = sta.route_stop_id
                 INNER JOIN trips t ON t.id = sta.trip_id
                 WHERE sta.trip_id = ? AND sta.is_active = 1 AND s.admission_status = 'APPROVED'
                   AND sta.route_stop_id IN ({$ph})"
            );
            $stStmt->execute(array_merge([$tripId], $ids));
            $specs = [];
            foreach ($stStmt->fetchAll() as $row) {
                $tm = $changedStopTimes[(int) $row['route_stop_id']];
                $parts = [];
                if ($tm['pickup'] !== null) {
                    $parts[] = 'Pickup ' . date('h:i A', strtotime($tm['pickup']));
                }
                if ($tm['drop'] !== null) {
                    $parts[] = 'Drop ' . date('h:i A', strtotime($tm['drop']));
                }
                $timingText = $parts !== [] ? implode(', ', $parts) : 'cleared';
                $specs[] = [
                    'user_id'    => (int) $row['user_id'],
                    'type'       => 'ROUTE_CHANGED',
                    'title'      => 'Bus Timing Updated',
                    'body'       => "{$row['trip_name']} timing for {$row['form_option_label']} is now {$timingText}.",
                    'data'       => ['route' => '/student/route'],
                    'created_by' => $adminUserId,
                ];
            }
            if ($specs !== []) {
                $this->notifications->sendBatchNotifications($specs, true, false);
                $notified = count($specs);
            }
        }

        Response::json(['notified' => $notified], 200, $notified > 0 ? "Stop ETAs saved · {$notified} student(s) notified" : 'Stop ETAs saved');
    }

    private static function normalizeTimeInput(mixed $raw): ?string
    {
        $val = trim((string) ($raw ?? ''));
        if ($val === '') {
            return null;
        }
        if (preg_match('/^(\d{1,2}):(\d{2})$/', $val, $m)) {
            $h = (int) $m[1];
            $min = (int) $m[2];
            if ($h >= 0 && $h <= 23 && $min >= 0 && $min <= 59) {
                return sprintf('%02d:%02d:00', $h, $min);
            }
        }
        if (preg_match('/^(\d{1,2}):(\d{2}):(\d{2})$/', $val, $m)) {
            $h = (int) $m[1];
            $min = (int) $m[2];
            $s = (int) $m[3];
            if ($h >= 0 && $h <= 23 && $min >= 0 && $min <= 59 && $s >= 0 && $s <= 59) {
                return sprintf('%02d:%02d:%02d', $h, $min, $s);
            }
        }
        return null;
    }

    /**
     * Reassigns an APPROVED student to a new Trip & Stop with seat capacity check + push alert.
     */
    public function assignStudent(Request $request): never
    {
        $studentId = (int) ($request->params['id'] ?? 0);
        $b = $request->json();
        $tripId = Validator::requirePositiveInt($b, 'trip_id', 'Trip');
        $stopId = Validator::requirePositiveInt($b, 'route_stop_id', 'Pickup stop');

        $pdo = Database::connection();
        Database::transaction(function (\PDO $pdo) use ($studentId, $tripId, $stopId, $request): void {
            $stStmt = $pdo->prepare("SELECT id, user_id, full_name FROM students WHERE id = ? AND admission_status = 'APPROVED' LIMIT 1");
            $stStmt->execute([$studentId]);
            $student = $stStmt->fetch();
            if (!$student) {
                throw new HttpException(403, 'Cannot assign trip: student admission is not approved.', 'ADMISSION_NOT_APPROVED');
            }

            $tripStmt = $pdo->prepare(
                "SELECT t.id, t.route_id, t.trip_name, t.capacity_override, b.capacity AS bus_capacity,
                        (SELECT COUNT(*) FROM student_trip_assignments sta
                         INNER JOIN students s ON s.id = sta.student_id
                         WHERE sta.trip_id = t.id AND sta.is_active = 1 AND s.admission_status = 'APPROVED' AND sta.student_id <> ?) AS other_count
                 FROM trips t
                 LEFT JOIN buses b ON b.id = t.bus_id
                 WHERE t.id = ? AND t.is_active = 1
                 FOR UPDATE"
            );
            $tripStmt->execute([$studentId, $tripId]);
            $trip = $tripStmt->fetch();
            if (!$trip) {
                throw new HttpException(422, 'Trip not found or inactive.', 'INVALID_TRIP');
            }

            $cap = $trip['capacity_override'] !== null
                ? (int) $trip['capacity_override']
                : ($trip['bus_capacity'] !== null ? (int) $trip['bus_capacity'] : null);
            if ($cap !== null && (int) $trip['other_count'] >= $cap) {
                throw new HttpException(409, "{$trip['trip_name']} is full ({$trip['other_count']}/{$cap}).", 'TRIP_FULL');
            }

            $stopStmt = $pdo->prepare('SELECT id, form_option_label FROM route_stops WHERE id = ? AND route_id = ? LIMIT 1');
            $stopStmt->execute([$stopId, (int) $trip['route_id']]);
            $stop = $stopStmt->fetch();
            if (!$stop) {
                throw new HttpException(422, 'Pickup stop does not belong to this trip route.', 'INVALID_STOP');
            }

            $pdo->prepare('UPDATE student_trip_assignments SET is_active = 0, effective_to = CURDATE() WHERE student_id = ? AND is_active = 1')
                ->execute([$studentId]);

            $pdo->prepare(
                "INSERT INTO student_trip_assignments (student_id, trip_id, route_stop_id, trip_slot, effective_from, is_active, assigned_by)
                 VALUES (?, ?, ?, 'BOTH', CURDATE(), 1, ?)"
            )->execute([$studentId, $tripId, $stopId, (int) $request->auth['user_id']]);

            $this->notifications->createNotification(
                (int) $student['user_id'],
                'ROUTE_CHANGED',
                'Bus Route Updated',
                "Your assignment is now {$trip['trip_name']} from {$stop['form_option_label']}.",
                ['route' => '/student/route'],
                (int) $request->auth['user_id'],
                null,
                true
            );
        });

        Response::json(null, 200, 'Student trip assignment updated');
    }
}
