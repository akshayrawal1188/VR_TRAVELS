<?php
declare(strict_types=1);

namespace VRTravels\Controllers;

use VRTravels\Services\AuthService;
use VRTravels\Support\Request;
use VRTravels\Support\Response;
use VRTravels\Support\Validator;

final class AuthController
{
    public function __construct(private readonly AuthService $auth = new AuthService()) {}

    public function login(Request $request): never
    {
        $body = $request->json();
        $phone = Validator::requireString($body, 'phone', 'Phone number', 10, 20);
        $password = Validator::requireString($body, 'password', 'Password', 1, 128);
        $deviceId = Validator::optionalString($body, 'device_id', 120);

        $result = $this->auth->login($phone, $password, $deviceId);
        Response::json($result, 200, 'Login successful');
    }

    public function refresh(Request $request): never
    {
        $body = $request->json();
        $refreshToken = Validator::requireString($body, 'refresh_token', 'Refresh token', 20, 255);
        $deviceId = Validator::optionalString($body, 'device_id', 120);

        $result = $this->auth->refresh($refreshToken, $deviceId);
        Response::json($result, 200, 'Token refreshed');
    }

    public function logout(Request $request): never
    {
        $body = $request->json();
        $this->auth->logout(
            (int) $request->auth['user_id'],
            Validator::optionalString($body, 'refresh_token', 255),
            Validator::optionalString($body, 'fcm_token', 255)
        );
        Response::json(null, 200, 'Logged out successfully');
    }

    public function changePassword(Request $request): never
    {
        $body = $request->json();
        $current = Validator::requireString($body, 'current_password', 'Current password', 1, 128);
        $next = Validator::requireString($body, 'new_password', 'New password', 6, 128);

        $this->auth->changePassword((int) $request->auth['user_id'], $current, $next);
        Response::json(null, 200, 'Password updated successfully');
    }

    public function registerFcmToken(Request $request): never
    {
        $body = $request->json();
        $token = Validator::requireString($body, 'fcm_token', 'FCM token', 10, 255);
        $platform = Validator::optionalString($body, 'platform', 20) ?? 'ANDROID';
        $deviceId = Validator::optionalString($body, 'device_id', 120);

        $this->auth->registerFcmToken((int) $request->auth['user_id'], $token, $platform, $deviceId);
        Response::json(null, 200, 'FCM token registered');
    }

    public function unregisterFcmToken(Request $request): never
    {
        $body = $request->json();
        $token = Validator::requireString($body, 'fcm_token', 'FCM token', 10, 255);
        $this->auth->unregisterFcmToken((int) $request->auth['user_id'], $token);
        Response::json(null, 200, 'FCM token unregistered');
    }
}
