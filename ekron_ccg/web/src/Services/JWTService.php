<?php
namespace App\Services;

use Firebase\JWT\JWT;
use Firebase\JWT\Key;

class JWTService {
    private static string $secret;
    private static int $expiry;
    
    public static function init(): void {
        self::$secret = $_ENV['JWT_SECRET'];
        self::$expiry = (int)$_ENV['JWT_EXPIRY'];
    }
    
    public static function encode(array $payload): string {
        $issuedAt = time();
        $expire = $issuedAt + self::$expiry;
        
        $payload['iat'] = $issuedAt;
        $payload['exp'] = $expire;
        
        return JWT::encode($payload, self::$secret, 'HS256');
    }
    
    public static function decode(string $token): ?object {
        try {
            return JWT::decode($token, new Key(self::$secret, 'HS256'));
        } catch (\Exception $e) {
            return null;
        }
    }
}