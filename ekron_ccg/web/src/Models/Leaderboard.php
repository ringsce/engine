<?php
namespace App\Models;

use PDO;

class Leaderboard {
    private PDO $db;
    
    public function __construct(PDO $db) {
        $this->db = $db;
    }
    
    public function getGlobal(int $limit = 100): array {
        $stmt = $this->db->prepare(
            "SELECT up.user_id, up.username, up.display_name, up.avatar_url,
                    up.level, up.experience_points as score, up.games_won, up.win_streak,
                    @rank := @rank + 1 as rank_position
             FROM user_profiles up, (SELECT @rank := 0) r
             ORDER BY up.experience_points DESC, up.games_won DESC
             LIMIT ?"
        );
        
        $stmt->execute([$limit]);
        return $stmt->fetchAll();
    }
    
    public function getWeekly(int $limit = 50): array {
        $weekStart = date('Y-m-d', strtotime('monday this week'));
        
        $stmt = $this->db->prepare(
            "SELECT l.user_id, up.username, up.display_name, up.avatar_url,
                    l.score, l.rank_position, up.level, up.games_won, up.win_streak
             FROM leaderboards l
             JOIN user_profiles up ON l.user_id = up.user_id
             WHERE l.ranking_type = 'weekly' AND l.period_start = ?
             ORDER BY l.rank_position ASC
             LIMIT ?"
        );
        
        $stmt->execute([$weekStart, $limit]);
        return $stmt->fetchAll();
    }
    
    public function getMonthly(int $limit = 50): array {
        $monthStart = date('Y-m-01');
        
        $stmt = $this->db->prepare(
            "SELECT l.user_id, up.username, up.display_name, up.avatar_url,
                    l.score, l.rank_position, up.level, up.games_won, up.win_streak
             FROM leaderboards l
             JOIN user_profiles up ON l.user_id = up.user_id
             WHERE l.ranking_type = 'monthly' AND l.period_start = ?
             ORDER BY l.rank_position ASC
             LIMIT ?"
        );
        
        $stmt->execute([$monthStart, $limit]);
        return $stmt->fetchAll();
    }
    
    public function updateLeaderboards(): bool {
        try {
            // Weekly
            $weekStart = date('Y-m-d', strtotime('monday this week'));
            $this->db->exec("SET @rank := 0");
            
            $stmt = $this->db->prepare(
                "INSERT INTO leaderboards (user_id, ranking_type, score, rank_position, period_start)
                 SELECT user_id, 'weekly', experience_points, @rank := @rank + 1, ?
                 FROM user_profiles
                 ORDER BY experience_points DESC
                 ON DUPLICATE KEY UPDATE 
                 score = VALUES(score), 
                 rank_position = VALUES(rank_position)"
            );
            $stmt->execute([$weekStart]);
            
            // Monthly
            $monthStart = date('Y-m-01');
            $this->db->exec("SET @rank := 0");
            
            $stmt = $this->db->prepare(
                "INSERT INTO leaderboards (user_id, ranking_type, score, rank_position, period_start)
                 SELECT user_id, 'monthly', experience_points, @rank := @rank + 1, ?
                 FROM user_profiles
                 ORDER BY experience_points DESC
                 ON DUPLICATE KEY UPDATE 
                 score = VALUES(score), 
                 rank_position = VALUES(rank_position)"
            );
            $stmt->execute([$monthStart]);
            
            return true;
        } catch (\Exception $e) {
            return false;
        }
    }
}