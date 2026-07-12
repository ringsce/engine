<?php
namespace App\Models;

use PDO;

class LoginFailure {
    private PDO $db;

    public function __construct(PDO $db) {
        $this->db = $db;
    }

    public function record(string $email, string $ipAddress, string $attemptType): bool {
        $stmt = $this->db->prepare(
            "INSERT INTO login_failures (email, ip_address, attempt_type) VALUES (?, ?, ?)"
        );
        return $stmt->execute([$email, $ipAddress, $attemptType]);
    }

    public function countRecent(string $email, string $attemptType, int $windowMinutes): int {
        $stmt = $this->db->prepare(
            "SELECT COUNT(*) as c FROM login_failures
             WHERE email = ? AND attempt_type = ? AND created_at > DATE_SUB(NOW(), INTERVAL ? MINUTE)"
        );
        $stmt->bindValue(1, $email);
        $stmt->bindValue(2, $attemptType);
        $stmt->bindValue(3, $windowMinutes, PDO::PARAM_INT);
        $stmt->execute();
        return (int)$stmt->fetch()['c'];
    }
}
