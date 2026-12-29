<?php
declare(strict_types=1);

namespace VRTravels\Support;

use VRTravels\Config\Env;

final class FileStorage
{
    /** @var array<string, string> */
    private const ALLOWED_MIMES = [
        'image/jpeg'      => 'jpg',
        'image/png'       => 'png',
        'image/webp'      => 'webp',
        'application/pdf' => 'pdf',
    ];

    public static function baseDir(): string
    {
        $configured = Env::get('STORAGE_PATH', 'storage');
        if (str_starts_with($configured, '/') || preg_match('/^[A-Za-z]:[\\\\\/]/', $configured)) {
            return rtrim($configured, '/\\');
        }
        return Env::basePath($configured);
    }

    /**
     * Validates and stores an uploaded file inside private storage.
     * Returns relative storage path (e.g., 'bills/uuid.jpg').
     */
    public static function storeUpload(array $file, string $subDir, bool $imagesOnly = false): string
    {
        if (($file['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK) {
            throw new HttpException(400, 'File upload failed or no file provided.', 'UPLOAD_ERROR');
        }

        $maxBytes = Env::int('MAX_UPLOAD_MB', 5) * 1024 * 1024;
        $size = (int) ($file['size'] ?? 0);
        if ($size <= 0 || $size > $maxBytes) {
            throw new HttpException(422, 'File size exceeds maximum limit of ' . Env::int('MAX_UPLOAD_MB', 5) . ' MB.', 'FILE_TOO_LARGE');
        }

        $tmpPath = (string) ($file['tmp_name'] ?? '');
        if ($tmpPath === '' || !is_uploaded_file($tmpPath)) {
            throw new HttpException(400, 'Invalid uploaded file.', 'UPLOAD_INVALID');
        }

        $finfo = new \finfo(FILEINFO_MIME_TYPE);
        $mime = (string) $finfo->file($tmpPath);
        if (!isset(self::ALLOWED_MIMES[$mime])) {
            throw new HttpException(422, 'Unsupported file type. Allowed: JPG, PNG, WEBP, PDF.', 'FILE_TYPE_INVALID');
        }
        if ($imagesOnly && !str_starts_with($mime, 'image/')) {
            throw new HttpException(422, 'Only image files (JPG, PNG, WEBP) are allowed.', 'IMAGE_ONLY');
        }

        $ext = self::ALLOWED_MIMES[$mime];
        $safeSub = trim(preg_replace('/[^a-z0-9_-]/i', '', $subDir) ?: 'misc', '/');
        $targetDir = self::baseDir() . DIRECTORY_SEPARATOR . 'uploads' . DIRECTORY_SEPARATOR . $safeSub;
        if (!is_dir($targetDir) && !mkdir($targetDir, 0750, true) && !is_dir($targetDir)) {
            throw new HttpException(500, 'Unable to create storage directory.', 'STORAGE_ERROR');
        }

        $filename = bin2hex(random_bytes(16)) . '.' . $ext;
        $destination = $targetDir . DIRECTORY_SEPARATOR . $filename;
        if (!move_uploaded_file($tmpPath, $destination)) {
            throw new HttpException(500, 'Failed to persist uploaded file.', 'STORAGE_ERROR');
        }

        return "uploads/{$safeSub}/{$filename}";
    }

    public static function absolutePath(string $relativePath): string
    {
        $clean = ltrim(str_replace(['..', '\\'], ['', '/'], $relativePath), '/');
        $full = self::baseDir() . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $clean);
        $realBase = realpath(self::baseDir());
        $realFull = realpath($full);
        if ($realBase === false || $realFull === false || !str_starts_with($realFull, $realBase)) {
            throw new HttpException(404, 'File not found.', 'FILE_NOT_FOUND');
        }
        return $realFull;
    }

    public static function mimeType(string $absolutePath): string
    {
        $finfo = new \finfo(FILEINFO_MIME_TYPE);
        return (string) ($finfo->file($absolutePath) ?: 'application/octet-stream');
    }
}
