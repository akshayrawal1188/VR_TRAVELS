<?php
declare(strict_types=1);

namespace VRTravels\Support;

final class Response
{
    public static function json(mixed $data = null, int $status = 200, string $message = 'OK', array $meta = []): never
    {
        http_response_code($status);
        header('Content-Type: application/json; charset=utf-8');
        $payload = [
            'success' => $status >= 200 && $status < 300,
            'message' => $message,
            'data'    => $data,
        ];
        if ($meta !== []) {
            $payload['meta'] = $meta;
        }
        echo json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
        exit;
    }

    public static function error(int $status, string $message, string $errorCode = 'ERROR', array $details = []): never
    {
        http_response_code($status);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode([
            'success'    => false,
            'error_code' => $errorCode,
            'message'    => $message,
            'details'    => $details,
        ], JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
        exit;
    }

    public static function binary(string $content, string $contentType, string $filename, bool $inline = false): never
    {
        http_response_code(200);
        header('Content-Type: ' . $contentType);
        $disposition = $inline ? 'inline' : 'attachment';
        $safeName = preg_replace('/[^A-Za-z0-9._-]/', '_', $filename) ?: 'download';
        header("Content-Disposition: {$disposition}; filename=\"{$safeName}\"");
        header('Content-Length: ' . strlen($content));
        header('X-Content-Type-Options: nosniff');
        echo $content;
        exit;
    }

    public static function file(string $absolutePath, string $downloadName, string $mimeType, bool $inline = true): never
    {
        if (!is_file($absolutePath) || !is_readable($absolutePath)) {
            throw new HttpException(404, 'File not found.', 'FILE_NOT_FOUND');
        }
        http_response_code(200);
        header('Content-Type: ' . $mimeType);
        $disposition = $inline ? 'inline' : 'attachment';
        $safeName = preg_replace('/[^A-Za-z0-9._-]/', '_', $downloadName) ?: 'file';
        header("Content-Disposition: {$disposition}; filename=\"{$safeName}\"");
        header('Content-Length: ' . (string) filesize($absolutePath));
        header('X-Content-Type-Options: nosniff');
        readfile($absolutePath);
        exit;
    }
}
