<?php
namespace App\Controllers;

use App\Models\Leaderboard;
use PDO;

class LeaderboardController {
    private PDO $db;
    
    public function __construct(PDO $db) {
        $this->db = $db;
    }
    
    public function get(string $type, int $limit): void {
        $leaderboard = new Leaderboard($this->db);
        
        $data = match($type) {
            'weekly' => $leaderboard->getWeekly($limit),
            'monthly' => $leaderboard->getMonthly($limit),
            default => $leaderboard->getGlobal($limit)
        };
        
        echo json_encode([
            'success' => true,
            'type' => $type,
            'leaderboard' => $data
        ]);
    }
}
