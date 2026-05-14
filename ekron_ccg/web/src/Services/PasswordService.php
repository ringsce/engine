<?php
namespace App\Services;

class PasswordService {
    public static function hash(string $password): string {
        return password_hash($password, PASSWORD_ARGON2ID);
    }
    
    public static function verify(string $password, string $hash): bool {
        return password_verify($password, $hash);
    }
    
    public static function generateToken(int $length = 32): string {
        return bin2hex(random_bytes($length));
    }
    
    public static function generate2FACode(): string {
        return str_pad((string)random_int(0, 999999), 6, '0', STR_PAD_LEFT);
    }
}