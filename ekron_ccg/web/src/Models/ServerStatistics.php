<?php
namespace App\Models;

use PDO;

class ServerStatistics {
    private PDO $db;
    
    public function __construct(PDO $db) {
        $this->db = $db;
    }
    
    public function getAll(): array {
        $stmt = $this->db->query("SELECT stat_key, stat_value FROM server_statistics");
        $stats = [];
        
        while ($row = $stmt->fetch()) {
            $stats[$row['stat_key']] = (int)$row['stat_value'];
        }
        
        return $stats;
    }
    
    public function increment(string $key, int $value = 1): bool {
        $stmt = $this->db->prepare(
            "UPDATE server_statistics SET stat_value = stat_value + ? WHERE stat_key = ?"
        );
        return $stmt->execute([$value, $key]);
    }
    
    public function set(string $key, int $value): bool {
        $stmt = $this->db->prepare(
            "UPDATE server_statistics SET stat_value = ? WHERE stat_key = ?"
        );
        return $stmt->execute([$value, $key]);
    }
    
    public function updateActiveUsers(): bool {
        $stmt = $this->db->query(
            "SELECT COUNT(DISTINCT user_id) as count 
             FROM sessions 
             WHERE created_at > DATE_SUB(NOW(), INTERVAL 24 HOUR)"
        );
        
        $count = $stmt->fetch()['count'] ?? 0;
        return $this->set('active_users_today', $count);
    }
    
    public function getDailyStats(): array {
        $stats = [];
        
        // Games today
        $stmt = $this->db->query(
            "SELECT COUNT(*) as count FROM game_matches WHERE DATE(started_at) = CURDATE()"
        );
        $stats['gamesToday'] = $stmt->fetch()['count'];
        
        // New users today
        $stmt = $this->db->query(
            "SELECT COUNT(*) as count FROM users WHERE DATE(created_at) = CURDATE()"
        );
        $stats['newUsersToday'] = $stmt->fetch()['count'];
        
        // Average game duration
        $stmt = $this->db->query(
            "SELECT AVG(duration_seconds) as avg FROM game_matches 
             WHERE DATE(started_at) = CURDATE() AND duration_seconds IS NOT NULL"
        );
        $stats['avgGameDuration'] = (int)($stmt->fetch()['avg'] ?? 0);
        
        return $stats;
    }
}