<?php
namespace App\Controllers;

use App\Models\User;
use App\Models\UserProfile;
use App\Services\{PasswordService, EmailService, JWTService};
use PDO;

class AuthController {
    private PDO $db;
    
    public function __construct(PDO $db) {
        $this->db = $db;
    }
    
    public function register(): void {
        $data = json_decode(file_get_contents('php://input'), true);
        $email = $data['email'] ?? '';
        $password = $data['password'] ?? '';
        $username = $data['username'] ?? '';
        
        if (!$email || !$password || !$username) {
            http_response_code(400);
            echo json_encode(['success' => false, 'message' => 'All fields required']);
            return;
        }
        
        $user = new User($this->db);
        
        if ($user->findByEmail($email)) {
            http_response_code(409);
            echo json_encode(['success' => false, 'message' => 'Email already registered']);
            return;
        }
        
        $user->email = $email;
        $user->passwordHash = PasswordService::hash($password);
        
        if ($user->create()) {
            // Create profile
            $profile = new UserProfile($this->db);
            $profile->userId = $user->id;
            $profile->username = $username;
            $profile->displayName = $username;
            $profile->create();
            
            // Update stats
            $stmt = $this->db->prepare(
                "UPDATE server_statistics SET stat_value = stat_value + 1 WHERE stat_key = 'total_users'"
            );
            $stmt->execute();
            
            http_response_code(201);
            echo json_encode([
                'success' => true,
                'message' => 'User registered successfully',
                'user' => $user->toArray()
            ]);
        } else {
            http_response_code(500);
            echo json_encode(['success' => false, 'message' => 'Registration failed']);
        }
    }
    
    public function login(): void {
        $data = json_decode(file_get_contents('php://input'), true);
        $email = $data['email'] ?? '';
        $password = $data['password'] ?? '';
        $code = $data['code'] ?? '';
        
        $user = new User($this->db);
        
        if (!$user->findByEmail($email)) {
            http_response_code(401);
            echo json_encode(['success' => false, 'message' => 'Invalid credentials']);
            return;
        }
        
        if (!PasswordService::verify($password, $user->passwordHash)) {
            http_response_code(401);
            echo json_encode(['success' => false, 'message' => 'Invalid credentials']);
            return;
        }
        
        // 2FA check
        if ($user->twoFactorEnabled) {
            if (!$code) {
                // Send 2FA code
                $twoFACode = PasswordService::generate2FACode();
                $expiresAt = date('Y-m-d H:i:s', strtotime('+10 minutes'));
                
                $stmt = $this->db->prepare(
                    "INSERT INTO two_factor_codes (user_id, code, expires_at) VALUES (?, ?, ?)"
                );
                $stmt->execute([$user->id, $twoFACode, $expiresAt]);
                
                $emailService = new EmailService();
                $emailService->send2FACode($email, $twoFACode);
                
                echo json_encode([
                    'success' => false,
                    'requires2FA' => true,
                    'message' => '2FA code sent to your email'
                ]);
                return;
            }
            
            // Verify 2FA code
            $stmt = $this->db->prepare(
                "SELECT id FROM two_factor_codes 
                 WHERE user_id = ? AND code = ? AND expires_at > NOW() AND used = FALSE
                 LIMIT 1"
            );
            $stmt->execute([$user->id, $code]);
            
            if (!$stmt->fetch()) {
                http_response_code(401);
                echo json_encode(['success' => false, 'message' => 'Invalid 2FA code']);
                return;
            }
            
            // Mark code as used
            $stmt = $this->db->prepare(
                "UPDATE two_factor_codes SET used = TRUE WHERE user_id = ? AND code = ?"
            );
            $stmt->execute([$user->id, $code]);
        }
        
        // Generate JWT
        $token = JWTService::encode(['userId' => $user->id, 'email' => $user->email]);
        
        // Store session
        $expiresAt = date('Y-m-d H:i:s', strtotime('+24 hours'));
        $stmt = $this->db->prepare(
            "INSERT INTO sessions (user_id, token, expires_at) VALUES (?, ?, ?)"
        );
        $stmt->execute([$user->id, $token, $expiresAt]);
        
        echo json_encode([
            'success' => true,
            'message' => 'Login successful',
            'token' => $token,
            'user' => $user->toArray()
        ]);
    }
    
    public function requestPasswordReset(): void {
        $data = json_decode(file_get_contents('php://input'), true);
        $email = $data['email'] ?? '';
        
        $user = new User($this->db);
        
        if ($user->findByEmail($email)) {
            $token = PasswordService::generateToken();
            $expiresAt = date('Y-m-d H:i:s', strtotime('+1 hour'));
            
            $stmt = $this->db->prepare(
                "INSERT INTO password_reset_tokens (user_id, token, expires_at) VALUES (?, ?, ?)"
            );
            $stmt->execute([$user->id, $token, $expiresAt]);
            
            $emailService = new EmailService();
            $emailService->sendPasswordReset($email, $token);
        }
        
        echo json_encode([
            'success' => true,
            'message' => 'If email exists, reset link has been sent'
        ]);
    }
    
    public function resetPassword(): void {
        $data = json_decode(file_get_contents('php://input'), true);
        $token = $data['token'] ?? '';
        $newPassword = $data['password'] ?? '';
        
        $stmt = $this->db->prepare(
            "SELECT user_id FROM password_reset_tokens 
             WHERE token = ? AND expires_at > NOW() AND used = FALSE
             LIMIT 1"
        );
        $stmt->execute([$token]);
        $result = $stmt->fetch();
        
        if (!$result) {
            http_response_code(400);
            echo json_encode(['success' => false, 'message' => 'Invalid or expired token']);
            return;
        }
        
        $user = new User($this->db);
        $user->findById($result['user_id']);
        $user->updatePassword(PasswordService::hash($newPassword));
        
        $stmt = $this->db->prepare("UPDATE password_reset_tokens SET used = TRUE WHERE token = ?");
        $stmt->execute([$token]);
        
        echo json_encode(['success' => true, 'message' => 'Password reset successful']);
    }
}