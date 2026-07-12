<?php
namespace App\Controllers;

use App\Models\User;
use App\Models\UserProfile;
use App\Models\LoginFailure;
use App\Services\{PasswordService, EmailService, JWTService, SecurityLogger};
use PDO;

class AuthController {
    private PDO $db;

    // After this many failed attempts of a given type (password, or 2FA
    // code) for the same email within the window below, further attempts
    // of that type are rejected outright - both to stop credential/2FA
    // brute-forcing directly, and because every rejection here also gets
    // logged to auth.log for fail2ban to ban the source IP (see
    // web/fail2ban/).
    private const MAX_ATTEMPTS = 3;
    private const LOCKOUT_WINDOW_MINUTES = 15;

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
        $ip = SecurityLogger::clientIp();
        $loginFailure = new LoginFailure($this->db);

        // Checked before even looking the account up, and against the raw
        // submitted email either way - so this can't be used to fingerprint
        // which emails are registered, and a locked-out account can't be
        // brute-forced no matter which IP the requests come from.
        if ($loginFailure->countRecent($email, 'password', self::LOCKOUT_WINDOW_MINUTES) >= self::MAX_ATTEMPTS) {
            SecurityLogger::authFailure($ip, $email, 'password');
            http_response_code(429);
            echo json_encode(['success' => false, 'message' => 'Too many failed login attempts. Try again in 15 minutes.']);
            return;
        }

        $user = new User($this->db);

        if (!$user->findByEmail($email) || !PasswordService::verify($password, $user->passwordHash)) {
            $loginFailure->record($email, $ip, 'password');
            SecurityLogger::authFailure($ip, $email, 'password');
            http_response_code(401);
            echo json_encode(['success' => false, 'message' => 'Invalid credentials']);
            return;
        }

        // 2FA check
        if ($user->twoFactorEnabled) {
            // Applies to both requesting a fresh code and verifying one -
            // otherwise an attacker locked out of guessing one code could
            // just ask for a new one and get three more free guesses.
            if ($loginFailure->countRecent($email, '2fa', self::LOCKOUT_WINDOW_MINUTES) >= self::MAX_ATTEMPTS) {
                SecurityLogger::authFailure($ip, $email, '2fa');
                http_response_code(429);
                echo json_encode(['success' => false, 'message' => 'Too many failed 2FA attempts. Try again in 15 minutes.']);
                return;
            }

            if (!$code) {
                // Send 2FA code
                $twoFACode = PasswordService::generate2FACode();

                // expires_at is computed by MySQL's own NOW(), not PHP's
                // date()/strtotime() - the two can run in different
                // timezones (this app runs PHP in UTC against a MySQL
                // server on local time), which previously made every code
                // expire before it was even checked.
                $stmt = $this->db->prepare(
                    "INSERT INTO two_factor_codes (user_id, code, expires_at)
                     VALUES (?, ?, DATE_ADD(NOW(), INTERVAL 10 MINUTE))"
                );
                $stmt->execute([$user->id, $twoFACode]);
                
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
                $loginFailure->record($email, $ip, '2fa');
                SecurityLogger::authFailure($ip, $email, '2fa');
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
        $token = JWTService::encode(['userId' => $user->id, 'email' => $user->email, 'role' => $user->role]);
        
        // Store session
        $stmt = $this->db->prepare(
            "INSERT INTO sessions (user_id, token, expires_at)
             VALUES (?, ?, DATE_ADD(NOW(), INTERVAL 24 HOUR))"
        );
        $stmt->execute([$user->id, $token]);
        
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

            $stmt = $this->db->prepare(
                "INSERT INTO password_reset_tokens (user_id, token, expires_at)
                 VALUES (?, ?, DATE_ADD(NOW(), INTERVAL 1 HOUR))"
            );
            $stmt->execute([$user->id, $token]);
            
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