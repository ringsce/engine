<?php
namespace App\Services;

use PHPMailer\PHPMailer\PHPMailer;
use PHPMailer\PHPMailer\Exception;

class EmailService {
    private PHPMailer $mailer;
    
    public function __construct() {
        $this->mailer = new PHPMailer(true);
        $this->mailer->isSMTP();
        $this->mailer->Host = $_ENV['SMTP_HOST'];
        $this->mailer->SMTPAuth = true;
        $this->mailer->Username = $_ENV['SMTP_USER'];
        $this->mailer->Password = $_ENV['SMTP_PASS'];
        $this->mailer->SMTPSecure = PHPMailer::ENCRYPTION_STARTTLS;
        $this->mailer->Port = (int)$_ENV['SMTP_PORT'];
        $this->mailer->setFrom($_ENV['SMTP_FROM'], $_ENV['SMTP_NAME']);
    }
    
    public function send2FACode(string $email, string $code): bool {
        try {
            $this->mailer->addAddress($email);
            $this->mailer->isHTML(true);
            $this->mailer->Subject = 'Your Ekron Game 2FA Code';
            $this->mailer->Body = "
                <h2>Two-Factor Authentication</h2>
                <p>Your verification code is:</p>
                <h1 style='color: #007bff; font-size: 32px; letter-spacing: 5px;'>{$code}</h1>
                <p>This code will expire in 10 minutes.</p>
            ";
            
            return $this->mailer->send();
        } catch (Exception $e) {
            error_log("Email error: " . $e->getMessage());
            return false;
        }
    }
    
    public function sendPasswordReset(string $email, string $token): bool {
        try {
            $resetUrl = $_ENV['APP_URL'] . "/reset-password?token={$token}";
            
            $this->mailer->addAddress($email);
            $this->mailer->isHTML(true);
            $this->mailer->Subject = 'Reset Your Ekron Game Password';
            $this->mailer->Body = "
                <h2>Password Reset Request</h2>
                <p>Click the link below to reset your password:</p>
                <p><a href='{$resetUrl}' style='color: #007bff;'>Reset Password</a></p>
                <p>This link will expire in 1 hour.</p>
            ";
            
            return $this->mailer->send();
        } catch (Exception $e) {
            return false;
        }
    }
}