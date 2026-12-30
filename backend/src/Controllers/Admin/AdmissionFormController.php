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
 * Standalone Admission Form Builder (Decoupled from live Fleet Operations).
 *
 * Forms own their own plain-text pickup stop & trip preference options
 * (`stop_options_json` & `trip_options_json`). Creating, editing, closing,
 * or deleting a form NEVER creates, modifies, or deletes live routes,
 * route_stops, trips, or student assignments.
 *
 * Admin maps each PENDING application to a live Route -> Trip -> Stop
 * exclusively during the Approval step.
 */
final class AdmissionFormController
{
    private const RESERVED_SLUGS = ['options', 'submit', 'api', 'new', 'edit'];

    public function list(Request $request): never
    {
        $pdo = Database::connection();
        $hasStandaloneCols = $this->hasStandaloneColumns($pdo);

        $rows = $pdo->query(
            "SELECT f.*, r.route_code, r.route_name,
                    (SELECT COUNT(*) FROM admission_applications a WHERE a.form_id = f.id) AS submission_count,
                    (SELECT COUNT(*) FROM admission_applications a WHERE a.form_id = f.id AND a.status = 'PENDING') AS pending_count
             FROM admission_forms f
             LEFT JOIN routes r ON r.id = f.route_id
             ORDER BY (f.slug = 'default') DESC, f.created_at DESC, f.id DESC"
        )->fetchAll();

        // Fallback read-only lookup for legacy forms that haven't saved standalone JSON options yet
        $stopsByRoute = [];
        $tripsByRoute = [];
        $allStops = $pdo->query(
            'SELECT id, route_id, stop_code, form_option_label, display_name, stop_order
             FROM route_stops
             WHERE is_active = 1
             ORDER BY route_id ASC, stop_order ASC, id ASC'
        )->fetchAll();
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
            $routeId = $r['route_id'] !== null ? (int) $r['route_id'] : null;

            $formStops = [];
            if ($hasStandaloneCols && !empty($r['stop_options_json'])) {
                $decoded = json_decode((string) $r['stop_options_json'], true);
                if (is_array($decoded)) {
                    $idx = 1;
                    foreach ($decoded as $label) {
                        $lbl = trim(is_array($label) ? (string) ($label['label'] ?? '') : (string) $label);
                        if ($lbl === '') {
                            continue;
                        }
                        $formStops[] = [
                            'id'           => $idx,
                            'stop_code'    => FleetController::indexToStopCode($idx - 1),
                            'label'        => $lbl,
                            'display_name' => $lbl,
                            'stop_order'   => $idx,
                        ];
                        $idx++;
                    }
                }
            }
            if ($formStops === []) {
                if ($routeId !== null && isset($stopsByRoute[$routeId])) {
                    $formStops = $stopsByRoute[$routeId];
                } else {
                    $idx = 1;
                    foreach (AdmissionCatalog::STOPS as $code => $lbl) {
                        $formStops[] = [
                            'id'           => $idx,
                            'stop_code'    => $code,
                            'label'        => $lbl,
                            'display_name' => $lbl,
                            'stop_order'   => $idx,
                        ];
                        $idx++;
                    }
                }
            }

            $formTrips = [];
            if ($hasStandaloneCols && !empty($r['trip_options_json'])) {
                $decoded = json_decode((string) $r['trip_options_json'], true);
                if (is_array($decoded)) {
                    $idx = 1;
                    foreach ($decoded as $tn) {
                        $name = trim(is_array($tn) ? (string) ($tn['trip_name'] ?? $tn['name'] ?? '') : (string) $tn);
                        if ($name === '') {
                            continue;
                        }
                        $formTrips[] = [
                            'id'          => $idx,
                            'trip_number' => (string) $idx,
                            'trip_name'   => $name,
                            'route_id'    => 0,
                        ];
                        $idx++;
                    }
                }
            }
            if ($formTrips === []) {
                if ($routeId !== null && isset($tripsByRoute[$routeId])) {
                    $formTrips = $tripsByRoute[$routeId];
                } else {
                    $idx = 1;
                    foreach (AdmissionCatalog::DEFAULT_TRIPS as $num) {
                        $formTrips[] = [
                            'id'          => $idx,
                            'trip_number' => $num,
                            'trip_name'   => "Trip {$num}",
                            'route_id'    => 0,
                        ];
                        $idx++;
                    }
                }
            }

            $items[] = [
                'id'               => (int) $r['id'],
                'slug'             => $slug,
                'title'            => (string) $r['title'],
                'subtitle'         => $r['subtitle'],
                'route_id'         => $routeId,
                'route_code'       => $r['route_code'],
                'route_name'       => $r['route_name'],
                'stops'            => $formStops,
                'trips'            => $formTrips,
                'trip_ids'         => [],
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

        $stopLabels = $this->parseLabelsInput($b['stops'] ?? [], 'pickup stop');
        if ($stopLabels === []) {
            throw new HttpException(422, 'Add at least one pickup stop option to the form.', 'VALIDATION_ERROR');
        }

        $tripNames = $this->parseTripNamesInput($b['trips'] ?? []);
        if ($tripNames === []) {
            $tripNames = ['Trip 1'];
        }

        $pdo = Database::connection();
        $this->ensureStandaloneColumnsOrFail($pdo);

        $rawSlug = trim((string) ($b['slug'] ?? ''));
        $baseSlug = self::slugify($rawSlug !== '' ? $rawSlug : $title);
        if ($baseSlug === '' || $baseSlug === 'default' || in_array($baseSlug, self::RESERVED_SLUGS, true)) {
            $baseSlug = 'form-' . time();
        }
        $slug = $this->ensureUniqueSlug($pdo, $baseSlug);

        $pdo->prepare(
            'INSERT INTO admission_forms (slug, title, subtitle, route_id, trip_ids_json, stop_options_json, trip_options_json, is_active, created_by)
             VALUES (?, ?, ?, NULL, NULL, ?, ?, ?, ?)'
        )->execute([
            $slug,
            $title,
            $subtitle,
            json_encode($stopLabels, JSON_UNESCAPED_UNICODE),
            json_encode($tripNames, JSON_UNESCAPED_UNICODE),
            $isActive,
            (int) $request->auth['user_id'],
        ]);
        $formId = (int) $pdo->lastInsertId();

        Response::json([
            'id'          => $formId,
            'slug'        => $slug,
            'title'       => $title,
            'stops_count' => count($stopLabels),
            'trips_count' => count($tripNames),
            'form_url'    => AdmissionCatalog::resolveFormUrl($slug),
        ], 201, 'Standalone admission form created! Live routes and trips were not modified.');
    }

    public function update(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $b = $request->json();
        $pdo = Database::connection();
        $this->ensureStandaloneColumnsOrFail($pdo);

        $chk = $pdo->prepare('SELECT * FROM admission_forms WHERE id = ? LIMIT 1');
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

        $stopOptionsJson = $ex['stop_options_json'] ?? null;
        if (array_key_exists('stops', $b)) {
            $stopLabels = $this->parseLabelsInput($b['stops'], 'pickup stop');
            if ($stopLabels === []) {
                throw new HttpException(422, 'Keep at least one pickup stop option on the form.', 'VALIDATION_ERROR');
            }
            $stopOptionsJson = json_encode($stopLabels, JSON_UNESCAPED_UNICODE);
        }

        $tripOptionsJson = $ex['trip_options_json'] ?? null;
        if (array_key_exists('trips', $b)) {
            $tripNames = $this->parseTripNamesInput($b['trips']);
            if ($tripNames === []) {
                throw new HttpException(422, 'Keep at least one trip option on the form.', 'VALIDATION_ERROR');
            }
            $tripOptionsJson = json_encode($tripNames, JSON_UNESCAPED_UNICODE);
        }

        $pdo->prepare(
            'UPDATE admission_forms
             SET slug = ?, title = ?, subtitle = ?, stop_options_json = ?, trip_options_json = ?, is_active = ?
             WHERE id = ?'
        )->execute([$slug, $title, $subtitle, $stopOptionsJson, $tripOptionsJson, $isActive, $id]);

        Response::json([
            'id'       => $id,
            'slug'     => $slug,
            'form_url' => AdmissionCatalog::resolveFormUrl($slug),
        ], 200, 'Admission form updated! Live routes and trips remain unchanged.');
    }

    public function delete(Request $request): never
    {
        $id = (int) ($request->params['id'] ?? 0);
        $pdo = Database::connection();

        $chk = $pdo->prepare('SELECT id, slug FROM admission_forms WHERE id = ? LIMIT 1');
        $chk->execute([$id]);
        $row = $chk->fetch();
        if (!$row) {
            throw new HttpException(404, 'Admission form not found.', 'NOT_FOUND');
        }
        if ((string) $row['slug'] === 'default') {
            throw new HttpException(409, 'The default admission form cannot be deleted. You can close it instead.', 'CANNOT_DELETE_DEFAULT');
        }

        // Delete ONLY the form itself — live routes, stops, trips, and students are never touched!
        $pdo->prepare('DELETE FROM admission_forms WHERE id = ?')->execute([$id]);
        Response::json(null, 200, 'Admission form deleted. Live bus routes and students were not affected.');
    }

    /**
     * @param mixed $raw
     * @return list<string>
     */
    private function parseLabelsInput(mixed $raw, string $kind): array
    {
        if (!is_array($raw)) {
            return [];
        }
        $out = [];
        $seen = [];
        foreach ($raw as $item) {
            $label = is_string($item)
                ? trim($item)
                : (is_array($item) ? trim((string) ($item['label'] ?? $item['form_option_label'] ?? '')) : '');
            if ($label === '') {
                continue;
            }
            $upper = strtoupper($label);
            if (isset($seen[$upper])) {
                throw new HttpException(422, "Duplicate {$kind}: \"{$label}\".", 'DUPLICATE_OPTION');
            }
            $seen[$upper] = true;
            $out[] = substr($label, 0, 150);
        }
        return $out;
    }

    /**
     * @param mixed $raw
     * @return list<string>
     */
    private function parseTripNamesInput(mixed $raw): array
    {
        if (!is_array($raw)) {
            return [];
        }
        $out = [];
        $seen = [];
        foreach ($raw as $item) {
            $name = is_string($item)
                ? trim($item)
                : (is_array($item) ? trim((string) ($item['trip_name'] ?? $item['name'] ?? '')) : '');
            if ($name === '') {
                continue;
            }
            $upper = strtoupper($name);
            if (isset($seen[$upper])) {
                throw new HttpException(422, "Duplicate trip option: \"{$name}\".", 'DUPLICATE_TRIP_NAME');
            }
            $seen[$upper] = true;
            $out[] = substr($name, 0, 100);
        }
        return $out;
    }

    private function hasStandaloneColumns(\PDO $pdo): bool
    {
        try {
            $stmt = $pdo->query("SHOW COLUMNS FROM admission_forms LIKE 'stop_options_json'");
            return $stmt !== false && $stmt->fetchColumn() !== false;
        } catch (\Throwable) {
            return false;
        }
    }

    private function ensureStandaloneColumnsOrFail(\PDO $pdo): void
    {
        if (!$this->hasStandaloneColumns($pdo)) {
            throw new HttpException(
                500,
                'Database migration 006_standalone_forms.sql has not been imported yet.',
                'MIGRATION_REQUIRED'
            );
        }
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

    public static function slugify(string $raw): string
    {
        $lower = strtolower(trim($raw));
        $clean = preg_replace('/[^a-z0-9]+/', '-', $lower) ?? '';
        return substr(trim($clean, '-'), 0, 64);
    }
}
