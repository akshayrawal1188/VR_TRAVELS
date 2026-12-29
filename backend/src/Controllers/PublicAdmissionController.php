<?php
declare(strict_types=1);

namespace VRTravels\Controllers;

use VRTravels\Services\AdmissionIntakeService;
use VRTravels\Support\HttpException;
use VRTravels\Support\Request;
use VRTravels\Support\Response;

/**
 * Public endpoints for the self-hosted VR Travels Student Admission Form website.
 * Supports both the default /admission-form and custom /admission-form/{slug} forms.
 */
final class PublicAdmissionController
{
    public function __construct(
        private readonly AdmissionIntakeService $intake = new AdmissionIntakeService()
    ) {}

    public function showForm(Request $request): never
    {
        $slug = trim((string) ($request->params['slug'] ?? $request->queryParam('form', '')));
        $routeCode = trim((string) $request->queryParam('route', ''));

        try {
            $options = $this->intake->publicFormOptions(
                $slug !== '' ? $slug : null,
                $routeCode !== '' ? $routeCode : null
            );
        } catch (HttpException $e) {
            if ($e->statusCode === 404) {
                header('Content-Type: text/html; charset=utf-8');
                http_response_code(404);
                echo '<!DOCTYPE html><html lang="en"><head><meta charset="UTF-8"><meta name="viewport" content="width=device-width,initial-scale=1.0"><title>Form Not Found</title></head>'
                    . '<body style="font-family:sans-serif;background:#F4EFE3;display:flex;align-items:center;justify-content:center;min-height:100vh;margin:0;padding:20px;">'
                    . '<div style="max-width:440px;background:#fff;border:1px solid #DFD8C8;border-radius:16px;padding:28px;text-align:center;">'
                    . '<h2 style="color:#234146;margin:0 0 8px;">Form Not Found</h2>'
                    . '<p style="color:#64748B;margin:0;">This admission form link is invalid or has been removed. Please contact VR Travels for the latest link.</p>'
                    . '</div></body></html>';
                exit;
            }
            throw $e;
        }

        $scriptDir = rtrim(str_replace('\\', '/', dirname($_SERVER['SCRIPT_NAME'] ?? '')), '/');
        if ($scriptDir === '/' || $scriptDir === '.') {
            $scriptDir = '';
        }
        $submitUrl = "{$scriptDir}/api/v1/public/admission-form";

        header('Content-Type: text/html; charset=utf-8');
        http_response_code(200);
        require dirname(__DIR__) . '/Views/admission_form.php';
        exit;
    }

    public function options(Request $request): never
    {
        $slug = trim((string) $request->queryParam('form', ''));
        $routeCode = trim((string) $request->queryParam('route', ''));
        Response::json($this->intake->publicFormOptions(
            $slug !== '' ? $slug : null,
            $routeCode !== '' ? $routeCode : null
        ));
    }

    public function submit(Request $request): never
    {
        $body = $request->json();
        if ($body === [] && $_POST !== []) {
            $body = $_POST;
        }

        // Silent honeypot check for automated spam bots
        if (!empty($body['website'])) {
            Response::json(['reference_no' => 'ADM-0000', 'inserted' => false], 200, 'Thank you for submitting!');
        }

        $res = $this->intake->submit($body, 'WEB_FORM', true);
        Response::json($res, 201, 'Your admission form has been submitted successfully!');
    }
}
