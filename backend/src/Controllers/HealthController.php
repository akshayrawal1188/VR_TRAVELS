<?php
declare(strict_types=1);

namespace VRTravels\Controllers;

use VRTravels\Config\AdmissionCatalog;
use VRTravels\Config\Database;
use VRTravels\Support\Request;
use VRTravels\Support\Response;

final class HealthController
{
    public function index(Request $request): never
    {
        $dbOk = false;
        try {
            Database::connection()->query('SELECT 1');
            $dbOk = true;
        } catch (\Throwable) {
            $dbOk = false;
        }

        Response::json([
            'service'            => 'VR Travels API',
            'version'            => '1.0.0',
            'database_ok'        => $dbOk,
            'admission_form_url' => AdmissionCatalog::resolveFormUrl(),
            'timestamp'          => date('c'),
        ], $dbOk ? 200 : 503, $dbOk ? 'Healthy' : 'Database unavailable');
    }
}
