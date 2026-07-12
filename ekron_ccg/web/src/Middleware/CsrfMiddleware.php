<?php
namespace App\Middleware;

use PDO;

class CsrfMiddleware {
    private PDO $db;
    
    public function __construct(PDO $db) {
        $this->db = $db;
    }
    
    public function validate(int $userId): bool {
        $headers = getallheaders();
        $csrfToken = $headers['X-Csrf-Token'] ?? $_POST['_csrf'] ?? '';
        
        if (!$csrfToken) {
            return false;
        }
        
        $stmt = $this->db->prepare(
            "SELECT id FROM csrf_tokens 
             WHERE user_id = ? AND token = ? AND expires_at > NOW() AND used = FALSE
             LIMIT 1"
        );
        $stmt->execute([$userId, $csrfToken]);
        $result = $stmt->fetch();
        
        if ($result) {
            // Mark as used
            $stmt = $this->db->prepare("UPDATE csrf_tokens SET used = TRUE WHERE token = ?");
            $stmt->execute([$csrfToken]);
            return true;
        }
        
        return false;
    }
    
    public function generate(int $userId): string {
        $token = bin2hex(random_bytes(32));

        // expires_at is computed by MySQL's own NOW(), not PHP's
        // date()/strtotime() - see the identical fix in AuthController for
        // why (PHP and MySQL can disagree on timezone).
        $stmt = $this->db->prepare(
            "INSERT INTO csrf_tokens (user_id, token, expires_at)
             VALUES (?, ?, DATE_ADD(NOW(), INTERVAL 2 HOUR))"
        );
        $stmt->execute([$userId, $token]);
        
        // Cleanup old tokens
        $stmt = $this->db->prepare(
            "DELETE FROM csrf_tokens 
             WHERE user_id = ? AND (expires_at < NOW() OR used = TRUE)"
        );
        $stmt->execute([$userId]);
        
        return $token;
    }
}