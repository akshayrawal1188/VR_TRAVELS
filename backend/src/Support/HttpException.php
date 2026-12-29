<?php
declare(strict_types=1);

namespace VRTravels\Support;

use RuntimeException;

final class HttpException extends RuntimeException
{
    public function __construct(
        public readonly int $statusCode,
        string $message,
        public readonly string $errorCode = 'ERROR',
        public readonly array $details = []
    ) {
        parent::__construct($message, $statusCode);
    }
}
