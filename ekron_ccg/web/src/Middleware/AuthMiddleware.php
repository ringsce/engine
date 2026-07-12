<?php
namespace App\Middleware;

use App\Services\JWTService;

class AuthMiddleware {
    public static function handle(): ?object {
        $headers = getallheaders();
        $authHeader = $headers['Authorization'] ?? '';
        
        if (!$authHeader || !str_starts_with($authHeader, 'Bearer ')) {
            http_response_code(401);
            echo json_encode(['success' => false, 'message' => 'Authorization required']);
            exit;
        }
        
        $token = substr($authHeader, 7);
        $payload = JWTService::decode($token);
        
        if (!$payload) {
            http_response_code(401);
            echo json_encode(['success' => false, 'message' => 'Invalid or expired token']);
            exit;
        }
        
        return $payload;
    }

    public static function requireRole(object $auth, array $roles): void {
        if (!in_array($auth->role ?? 'user', $roles, true)) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Insufficient permissions']);
            exit;
        }
    }
}