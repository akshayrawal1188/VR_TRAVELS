<?php
declare(strict_types=1);

namespace VRTravels\Services;

use VRTravels\Config\AdmissionCatalog;
use VRTravels\Config\Database;
use VRTravels\Support\HttpException;
use VRTravels\Support\PhoneNormalizer;
use VRTravels\Support\Validator;

/**
 * Handles direct admissions submitted through the self-hosted VR Travels Admission Form
 * website (/admission-form) as well as Admin manual/walk-in entries.
 */
final class AdmissionIntakeService
{
    public function __construct(
        private readonly NotificationService $notifications = new NotificationService()
    ) {}

    /**
     * Returns live stops, trips, form metadata, and agency branding for rendering the public form website.
     * Supports custom forms by slug (or 'default' for the combined form).
     *
     * @return array<string, mixed>
     */
    public function publicFormOptions(?string $slug = null, ?string $routeCode = null): array
    {
        $pdo = Database::connection();

        $settingsRows = $pdo->query('SELECT setting_key, setting_value FROM app_settings')->fetchAll();
        $settings = [];
        foreach ($settingsRows as $row) {
            $settings[(string) $row['setting_key']] = (string) ($row['setting_value'] ?? '');
        }

        // Resolve form metadata (graceful if migration 004 hasn't run yet)
        $cleanSlug = ($slug !== null && trim($slug) !== '') ? strtolower(trim($slug)) : 'default';
        $form = $this->findFormBySlug($pdo, $cleanSlug);
        if ($form === null && $cleanSlug !== 'default') {
            throw new HttpException(404, 'Admission form not found.', 'FORM_NOT_FOUND');
        }

        $formId = $form !== null ? (int) $form['id'] : null;
        $formSlug = $form !== null ? (string) $form['slug'] : 'default';
        $formTitle = $form !== null ? (string) $form['title'] : 'STUDENT INFORMATION';
        $formSubtitle = $form !== null ? (string) ($form['subtitle'] ?? '') : '';
        $isOpen = $form !== null ? ((int) $form['is_active'] === 1) : true;
        $formRouteId = ($form !== null && $form['route_id'] !== null) ? (int) $form['route_id'] : null;
        $allowedTripIds = [];
        if ($form !== null && !empty($form['trip_ids_json'])) {
            $decoded = json_decode((string) $form['trip_ids_json'], true);
            if (is_array($decoded)) {
                $allowedTripIds = array_values(array_unique(array_filter(array_map('intval', $decoded), static fn(int $v): bool => $v > 0)));
            }
        }

        // Optional ?route=R2 override on default form
        if ($formRouteId === null && $routeCode !== null && trim($routeCode) !== '') {
            $rStmt = $pdo->prepare('SELECT id FROM routes WHERE UPPER(route_code) = UPPER(?) LIMIT 1');
            $rStmt->execute([trim($routeCode)]);
            $foundRouteId = $rStmt->fetchColumn();
            if ($foundRouteId !== false) {
                $formRouteId = (int) $foundRouteId;
            }
        }

        $routeMeta = null;
        if ($formRouteId !== null) {
            $rmStmt = $pdo->prepare('SELECT id, route_code, route_name FROM routes WHERE id = ? LIMIT 1');
            $rmStmt->execute([$formRouteId]);
            $routeMeta = $rmStmt->fetch() ?: null;
        }

        // Standalone form options take priority (decoupled from live Fleet Operations)
        $hasStandaloneStops = false;
        $stopOptions = [];
        $stopRouteIds = [];
        if ($form !== null && !empty($form['stop_options_json'])) {
            $decodedStops = json_decode((string) $form['stop_options_json'], true);
            if (is_array($decodedStops) && $decodedStops !== []) {
                $idx = 1;
                foreach ($decodedStops as $rawLbl) {
                    $label = trim(is_array($rawLbl) ? (string) ($rawLbl['label'] ?? '') : (string) $rawLbl);
                    if ($label === '') {
                        continue;
                    }
                    $code = AdmissionCatalog::extractStopCode($label) ?? chr(64 + (($idx - 1) % 26) + 1);
                    $stopOptions[] = [
                        'id'                => null,
                        'route_id'          => null,
                        'route_code'        => '',
                        'route_name'        => '',
                        'stop_code'         => $code,
                        'form_option_label' => $label,
                        'display_name'      => $label,
                    ];
                    $idx++;
                }
                $hasStandaloneStops = $stopOptions !== [];
            }
        }

        // Legacy fallback: read active route stops when standalone options aren't saved yet
        if (!$hasStandaloneStops) {
            if ($formRouteId !== null) {
                $stopStmt = $pdo->prepare(
                    'SELECT rs.id, rs.route_id, rs.stop_code, rs.form_option_label, rs.display_name, rs.stop_order,
                            r.route_code, r.route_name
                     FROM route_stops rs
                     INNER JOIN routes r ON r.id = rs.route_id
                     WHERE rs.is_active = 1 AND rs.route_id = ?
                     ORDER BY rs.stop_order ASC, rs.id ASC'
                );
                $stopStmt->execute([$formRouteId]);
                $stops = $stopStmt->fetchAll();
            } else {
                $stops = $pdo->query(
                    'SELECT rs.id, rs.route_id, rs.stop_code, rs.form_option_label, rs.display_name, rs.stop_order,
                            r.route_code, r.route_name
                     FROM route_stops rs
                     INNER JOIN routes r ON r.id = rs.route_id
                     WHERE rs.is_active = 1 AND r.is_active = 1
                     ORDER BY r.route_code ASC, rs.stop_order ASC, rs.id ASC'
                )->fetchAll();
            }

            $seenLabels = [];
            foreach ($stops as $s) {
                $label = (string) $s['form_option_label'];
                $key = $formRouteId !== null ? strtoupper($label) : ($s['route_id'] . '|' . strtoupper($label));
                if (isset($seenLabels[$key])) {
                    continue;
                }
                $seenLabels[$key] = true;
                $stopRouteIds[(int) $s['route_id']] = true;
                $stopOptions[] = [
                    'id'                => (int) $s['id'],
                    'route_id'          => (int) $s['route_id'],
                    'route_code'        => (string) $s['route_code'],
                    'route_name'        => (string) $s['route_name'],
                    'stop_code'         => (string) $s['stop_code'],
                    'form_option_label' => $label,
                    'display_name'      => (string) $s['display_name'],
                ];
            }
            if ($stopOptions === [] && $formRouteId === null) {
                foreach (AdmissionCatalog::STOPS as $code => $label) {
                    $stopOptions[] = [
                        'id'                => null,
                        'route_id'          => null,
                        'route_code'        => '',
                        'route_name'        => '',
                        'stop_code'         => $code,
                        'form_option_label' => $label,
                        'display_name'      => $label,
                    ];
                }
            }
        }

        // Standalone trip options take priority (decoupled from live Fleet Operations)
        $hasStandaloneTrips = false;
        $tripOptions = [];
        $multiRoute = false;
        if ($form !== null && !empty($form['trip_options_json'])) {
            $decodedTrips = json_decode((string) $form['trip_options_json'], true);
            if (is_array($decodedTrips) && $decodedTrips !== []) {
                $idx = 1;
                foreach ($decodedTrips as $rawTrip) {
                    $tripName = trim(is_array($rawTrip) ? (string) ($rawTrip['trip_name'] ?? $rawTrip['name'] ?? '') : (string) $rawTrip);
                    if ($tripName === '') {
                        continue;
                    }
                    $tripOptions[] = [
                        'id'             => null,
                        'route_id'       => null,
                        'route_code'     => '',
                        'route_name'     => '',
                        'trip_number'    => (string) $idx,
                        'trip_name'      => $tripName,
                        'display_label'  => $tripName,
                        'departure_time' => null,
                        'arrival_time'   => null,
                    ];
                    $idx++;
                }
                $hasStandaloneTrips = $tripOptions !== [];
            }
        }

        if (!$hasStandaloneTrips) {
            $tripSql = 'SELECT t.id, t.route_id, t.trip_number, t.trip_name, t.departure_time, t.arrival_time,
                               r.route_code, r.route_name
                        FROM trips t
                        INNER JOIN routes r ON r.id = t.route_id
                        WHERE t.is_active = 1 AND r.is_active = 1';
            $tripParams = [];
            if ($formRouteId !== null) {
                $tripSql .= ' AND t.route_id = ?';
                $tripParams[] = $formRouteId;
            }
            if ($allowedTripIds !== []) {
                $tripSql .= ' AND t.id IN (' . implode(',', array_fill(0, count($allowedTripIds), '?')) . ')';
                $tripParams = array_merge($tripParams, $allowedTripIds);
            }
            $tripSql .= ' ORDER BY r.route_code ASC, t.trip_number ASC, t.id ASC';
            $tripStmt = $pdo->prepare($tripSql);
            $tripStmt->execute($tripParams);
            $trips = $tripStmt->fetchAll();

            $distinctTripRoutes = [];
            foreach ($trips as $t) {
                $distinctTripRoutes[(int) $t['route_id']] = true;
            }
            $multiRoute = !$hasStandaloneStops && $formRouteId === null && (count($distinctTripRoutes) > 1 || count($stopRouteIds) > 1);

            foreach ($trips as $t) {
                $tripName = (string) $t['trip_name'];
                $displayLabel = $multiRoute
                    ? "{$tripName} ({$t['route_code']} — {$t['route_name']})"
                    : $tripName;
                $tripOptions[] = [
                    'id'             => (int) $t['id'],
                    'route_id'       => (int) $t['route_id'],
                    'route_code'     => (string) $t['route_code'],
                    'route_name'     => (string) $t['route_name'],
                    'trip_number'    => (string) $t['trip_number'],
                    'trip_name'      => $tripName,
                    'display_label'  => $displayLabel,
                    'departure_time' => $t['departure_time'],
                    'arrival_time'   => $t['arrival_time'],
                ];
            }
            if ($tripOptions === [] && $formRouteId === null && $allowedTripIds === []) {
                foreach (AdmissionCatalog::DEFAULT_TRIPS as $num) {
                    $tripOptions[] = [
                        'id'             => null,
                        'route_id'       => null,
                        'route_code'     => '',
                        'route_name'     => '',
                        'trip_number'    => $num,
                        'trip_name'      => "Trip {$num}",
                        'display_label'  => "Trip {$num}",
                        'departure_time' => null,
                        'arrival_time'   => null,
                    ];
                }
            }
        }

        // Prefix stop labels with route code when multiple routes appear in the combined form
        if ($multiRoute) {
            foreach ($stopOptions as &$so) {
                $so['display_option'] = $so['route_code'] !== ''
                    ? "[{$so['route_code']}] {$so['form_option_label']}"
                    : $so['form_option_label'];
            }
            unset($so);
        } else {
            foreach ($stopOptions as &$so) {
                $so['display_option'] = $so['form_option_label'];
            }
            unset($so);
        }

        return [
            'agency_name'    => $settings['agency_name'] ?? 'VR Travels',
            'agency_tagline' => $settings['agency_tagline'] ?? 'Safe & Reliable College Bus Service',
            'agency_phone'   => $settings['agency_phone'] ?? '',
            'form_id'        => $formId,
            'form_slug'      => $formSlug,
            'form_title'     => $formTitle,
            'form_subtitle'  => $formSubtitle,
            'is_open'        => $isOpen,
            'route_id'       => $formRouteId,
            'route_code'     => $routeMeta ? (string) $routeMeta['route_code'] : null,
            'route_name'     => $routeMeta ? (string) $routeMeta['route_name'] : null,
            'multi_route'    => $multiRoute,
            'form_url'       => AdmissionCatalog::resolveFormUrl($formSlug),
            'stops'          => $stopOptions,
            'trips'          => $tripOptions,
        ];
    }

    /**
     * Validates and saves a new admission application into admission_applications (PENDING).
     * Student remains hidden from Fees & Trips until Admin explicitly approves.
     *
     * @param array<string, mixed> $input
     * @return array<string, mixed>
     */
    public function submit(array $input, string $source = 'WEB_FORM', bool $notifyAdmins = true): array
    {
        $source = strtoupper($source);
        if (!in_array($source, ['WEB_FORM', 'MANUAL'], true)) {
            $source = 'WEB_FORM';
        }

        $pdo = Database::connection();

        // Resolve optional custom form metadata & enforce open/route/trip scoping
        $formId = null;
        $formRouteId = null;
        $allowedTripIds = [];
        $hasFormsTable = $this->hasAdmissionFormsTable($pdo);
        $requestedSlug = isset($input['form_slug']) && trim((string) $input['form_slug']) !== ''
            ? strtolower(trim((string) $input['form_slug']))
            : null;
        if ($hasFormsTable) {
            $form = $requestedSlug !== null
                ? $this->findFormBySlug($pdo, $requestedSlug)
                : $this->findFormBySlug($pdo, 'default');
            if ($requestedSlug !== null && $form === null) {
                throw new HttpException(404, 'Admission form not found.', 'FORM_NOT_FOUND');
            }
            if ($form !== null) {
                if ((int) $form['is_active'] !== 1 && $source === 'WEB_FORM') {
                    throw new HttpException(403, 'This admission form is currently closed.', 'FORM_CLOSED');
                }
                $formId = (int) $form['id'];
                $formRouteId = $form['route_id'] !== null ? (int) $form['route_id'] : null;
                if (!empty($form['trip_ids_json'])) {
                    $decoded = json_decode((string) $form['trip_ids_json'], true);
                    if (is_array($decoded)) {
                        $allowedTripIds = array_values(array_unique(array_filter(array_map('intval', $decoded), static fn(int $v): bool => $v > 0)));
                    }
                }
            }
        }

        $pickupStopRaw = Validator::requireString($input, 'pickup_stop_raw', 'Pick Up (Stop)', 2, 150);
        $fullName = Validator::requireString($input, 'full_name', 'Full Name', 2, 150);
        $tripChoiceRaw = Validator::requireString($input, 'trip_choice', 'Trip', 1, 20);
        $tripChoice = trim(preg_replace('/^TRIP\s*/i', '', $tripChoiceRaw) ?? $tripChoiceRaw);
        $address = Validator::requireString($input, 'address', 'Address', 3, 1000);
        $phoneRaw = Validator::requireString($input, 'phone_number', 'Phone number', 10, 30);
        $fatherRaw = Validator::requireString($input, 'father_mobile_no', 'Father mobile number', 10, 30);
        $department = Validator::requireString($input, 'department', 'Department', 1, 120);

        $phoneNorm = PhoneNormalizer::requireTenDigits($phoneRaw, 'Phone number');
        $fatherNorm = PhoneNormalizer::requireTenDigits($fatherRaw, 'Father mobile number');

        $selectedStopId = isset($input['selected_stop_id']) && is_numeric($input['selected_stop_id']) && (int) $input['selected_stop_id'] > 0
            ? (int) $input['selected_stop_id']
            : null;
        $selectedTripId = isset($input['selected_trip_id']) && is_numeric($input['selected_trip_id']) && (int) $input['selected_trip_id'] > 0
            ? (int) $input['selected_trip_id']
            : null;

        $stopCode = AdmissionCatalog::extractStopCode($pickupStopRaw);
        $warnings = [];
        $autoCreatedStop = false;
        $autoCreatedTrip = false;

        // 1. Match stop: exact selected_stop_id first -> form-route-scoped label/code -> global fallback
        $matchedStopId = null;
        $matchedRouteId = $formRouteId;
        $stopRow = false;

        if ($selectedStopId !== null) {
            if ($formRouteId !== null) {
                $sById = $pdo->prepare(
                    'SELECT id, route_id, form_option_label FROM route_stops WHERE id = ? AND route_id = ? AND is_active = 1 LIMIT 1'
                );
                $sById->execute([$selectedStopId, $formRouteId]);
            } else {
                $sById = $pdo->prepare(
                    'SELECT id, route_id, form_option_label FROM route_stops WHERE id = ? AND is_active = 1 LIMIT 1'
                );
                $sById->execute([$selectedStopId]);
            }
            $stopRow = $sById->fetch();
        }

        if (!$stopRow) {
            if ($formRouteId !== null) {
                $stopStmt = $pdo->prepare(
                    'SELECT id, route_id, form_option_label FROM route_stops
                     WHERE route_id = ?
                       AND (UPPER(form_option_label) = UPPER(?)
                         OR UPPER(display_name) = UPPER(?)
                         OR (stop_code = ? AND ? IS NOT NULL))
                     ORDER BY is_active DESC, id ASC
                     LIMIT 1'
                );
                $stopStmt->execute([$formRouteId, $pickupStopRaw, $pickupStopRaw, $stopCode, $stopCode]);
            } else {
                $stopStmt = $pdo->prepare(
                    'SELECT id, route_id, form_option_label FROM route_stops
                     WHERE UPPER(form_option_label) = UPPER(?)
                        OR UPPER(display_name) = UPPER(?)
                        OR (stop_code = ? AND ? IS NOT NULL)
                     ORDER BY is_active DESC, id ASC
                     LIMIT 1'
                );
                $stopStmt->execute([$pickupStopRaw, $pickupStopRaw, $stopCode, $stopCode]);
            }
            $stopRow = $stopStmt->fetch();
        }

        if ($stopRow) {
            $matchedStopId = (int) $stopRow['id'];
            $matchedRouteId = (int) $stopRow['route_id'];
        } else {
            // Decoupled rule: NEVER auto-create route_stops from form submissions!
            // Store raw requested text; Admin assigns a real stop during Approval.
            $warnings[] = 'Requested stop not matched to an active route stop — select one on approval';
        }

        // 2. Read-only best-effort match for trip (NEVER auto-create trips!)
        $matchedTripId = null;
        $tripLabel = is_numeric($tripChoice) ? "Trip {$tripChoice}" : $tripChoiceRaw;
        $tripRow = false;

        if ($selectedTripId !== null) {
            $tSql = 'SELECT id, route_id, trip_number, trip_name FROM trips WHERE id = ? AND is_active = 1 LIMIT 1';
            $tById = $pdo->prepare($tSql);
            $tById->execute([$selectedTripId]);
            $tripRow = $tById->fetch();
        }

        if (!$tripRow) {
            $targetRouteFilter = $matchedRouteId;
            if ($targetRouteFilter !== null) {
                $tripStmt = $pdo->prepare(
                    'SELECT id, route_id, trip_number, trip_name FROM trips
                     WHERE route_id = ? AND (UPPER(trip_number) = UPPER(?) OR UPPER(trip_name) = UPPER(?)) AND is_active = 1
                     LIMIT 1'
                );
                $tripStmt->execute([$targetRouteFilter, $tripChoice, $tripChoiceRaw]);
            } else {
                $tripStmt = $pdo->prepare(
                    'SELECT id, route_id, trip_number, trip_name FROM trips
                     WHERE (UPPER(trip_number) = UPPER(?) OR UPPER(trip_name) = UPPER(?)) AND is_active = 1
                     LIMIT 1'
                );
                $tripStmt->execute([$tripChoice, $tripChoiceRaw]);
            }
            $tripRow = $tripStmt->fetch();
        }

        if ($tripRow) {
            $matchedTripId = (int) $tripRow['id'];
            $tripLabel = (string) $tripRow['trip_name'];
            $tripChoice = (string) $tripRow['trip_number'];
        } else {
            $warnings[] = 'Requested trip not matched to an active trip — select one on approval';
        }

        // Warn Admin about duplicate phone numbers (still save so nothing is silently lost)
        $dupStudent = $pdo->prepare('SELECT student_code FROM students WHERE phone_number = ? LIMIT 1');
        $dupStudent->execute([$phoneNorm]);
        if ($s = $dupStudent->fetch()) {
            $warnings[] = "Phone already registered to student {$s['student_code']}";
        }
        $dupPending = $pdo->prepare(
            "SELECT id FROM admission_applications WHERE phone_normalized = ? AND status = 'PENDING' LIMIT 1"
        );
        $dupPending->execute([$phoneNorm]);
        if ($dupPending->fetch()) {
            $warnings[] = 'Another PENDING application exists with this phone number';
        }

        $submissionUid = ($source === 'MANUAL' ? 'manual_' : 'web_') . bin2hex(random_bytes(12));
        $rawPayload = [
            'PICK UP (STOP)'  => $pickupStopRaw,
            'Name'            => $fullName,
            'TRIP'            => $tripChoice,
            'Address'         => $address,
            'Phone number'    => $phoneNorm,
            'FATHER MOB. NO.' => $fatherNorm,
            'Department'      => $department,
            'FORM_SLUG'       => $requestedSlug ?? 'default',
        ];

        if ($hasFormsTable) {
            $insert = $pdo->prepare(
                "INSERT INTO admission_applications (
                    submission_uid, form_id, source, submitted_at,
                    pickup_stop_raw, matched_stop_id,
                    full_name, trip_choice, matched_trip_id,
                    address, phone_number, phone_normalized,
                    father_mobile_no, father_mobile_normalized,
                    department, raw_payload, validation_warnings_json, status
                ) VALUES (?, ?, ?, NOW(), ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'PENDING')"
            );
            $insert->execute([
                $submissionUid,
                $formId,
                $source,
                $pickupStopRaw,
                $matchedStopId,
                $fullName,
                $tripChoice,
                $matchedTripId,
                $address,
                $phoneNorm,
                $phoneNorm,
                $fatherNorm,
                $fatherNorm,
                $department,
                json_encode($rawPayload, JSON_UNESCAPED_UNICODE),
                $warnings !== [] ? json_encode(array_values(array_unique($warnings)), JSON_UNESCAPED_UNICODE) : null,
            ]);
        } else {
            $insert = $pdo->prepare(
                "INSERT INTO admission_applications (
                    submission_uid, source, submitted_at,
                    pickup_stop_raw, matched_stop_id,
                    full_name, trip_choice, matched_trip_id,
                    address, phone_number, phone_normalized,
                    father_mobile_no, father_mobile_normalized,
                    department, raw_payload, validation_warnings_json, status
                ) VALUES (?, ?, NOW(), ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'PENDING')"
            );
            $insert->execute([
                $submissionUid,
                $source,
                $pickupStopRaw,
                $matchedStopId,
                $fullName,
                $tripChoice,
                $matchedTripId,
                $address,
                $phoneNorm,
                $phoneNorm,
                $fatherNorm,
                $fatherNorm,
                $department,
                json_encode($rawPayload, JSON_UNESCAPED_UNICODE),
                $warnings !== [] ? json_encode(array_values(array_unique($warnings)), JSON_UNESCAPED_UNICODE) : null,
            ]);
        }

        $newId = (int) $pdo->lastInsertId();
        $referenceNo = sprintf('ADM-%04d', $newId);

        if ($notifyAdmins) {
            $this->notifications->notifyAdmins(
                'ADMISSION_NEW',
                'New Admission Form Received',
                "{$fullName} applied from {$pickupStopRaw} — {$tripLabel}.",
                ['route' => '/admin/admissions', 'application_id' => $newId]
            );
        }

        return [
            'id'                => $newId,
            'reference_no'      => $referenceNo,
            'full_name'         => $fullName,
            'pickup_stop_raw'   => $pickupStopRaw,
            'trip_label'        => $tripLabel,
            'warnings'          => $warnings,
            'auto_created_stop' => $autoCreatedStop,
            'auto_created_trip' => $autoCreatedTrip,
            'inserted'          => true,
        ];
    }

    private function hasAdmissionFormsTable(\PDO $pdo): bool
    {
        try {
            $stmt = $pdo->query("SHOW TABLES LIKE 'admission_forms'");
            return $stmt !== false && $stmt->fetchColumn() !== false;
        } catch (\Throwable) {
            return false;
        }
    }

    /** @return array<string, mixed>|null */
    private function findFormBySlug(\PDO $pdo, string $slug): ?array
    {
        if (!$this->hasAdmissionFormsTable($pdo)) {
            return null;
        }
        $stmt = $pdo->prepare('SELECT * FROM admission_forms WHERE slug = ? LIMIT 1');
        $stmt->execute([$slug]);
        $row = $stmt->fetch();
        return $row ?: null;
    }
}
