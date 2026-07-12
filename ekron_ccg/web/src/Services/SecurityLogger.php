<?php
namespace App\Services;

class SecurityLogger {
    // Dedicated log file (not PHP's general error_log, which mixes in
    // unrelated noise) so fail2ban's filter (see web/fail2ban/) has a
    // stable, single-purpose format to match against.
    private const LOG_PATH = __DIR__ . '/../../logs/auth.log';

    public static function authFailure(string $ip, string $email, string $attemptType): void {
        $line = sprintf(
            "%s AUTH_FAILURE ip=%s email=%s type=%s\n",
            date('Y-m-d H:i:s'),
            $ip,
            $email,
            $attemptType
        );

        $logDir = dirname(self::LOG_PATH);
        if (!is_dir($logDir)) {
            mkdir($logDir, 0755, true);
        }

        file_put_contents(self::LOG_PATH, $line, FILE_APPEND | LOCK_EX);
    }

    public static function clientIp(): string {
        // Deliberately just REMOTE_ADDR, not X-Forwarded-For/X-Real-IP:
        // those headers are client-supplied and trivially spoofable unless
        // this app sits behind a proxy that's configured to strip and
        // re-set them itself. Trusting them here would let an attacker
        // fake a different IP on every request and dodge both the
        // per-email lockout logging and fail2ban's ban.
        return $_SERVER['REMOTE_ADDR'] ?? 'unknown';
    }
}
