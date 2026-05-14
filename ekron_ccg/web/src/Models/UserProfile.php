<?php
namespace App\Models;

use PDO;

class UserProfile {
    private PDO $db;
    public int $userId;
    public string $username;
    public string $displayName = '';
    public string $avatarUrl = '';
    public string $bio = '';
    public int $level = 1;
    public int $experiencePoints = 0;
    public int $totalGames = 0;
    public int $gamesWon = 0;
    public int $gamesLost = 0;
    public int $winStreak = 0;
    public int $bestWinStreak = 0;
    public int $totalCardsPlayed = 0;
    
    public function __construct(PDO $db) {
        $this->db = $db;
    }
    
    public function create(): bool {
        $stmt = $this->db->prepare(
            "INSERT INTO user_profiles (user_id, username, display_name, avatar_url, bio) 
             VALUES (?, ?, ?, ?, ?)
             ON DUPLICATE KEY UPDATE 
             display_name = VALUES(display_name), 
             avatar_url = VALUES(avatar_url), 
             bio = VALUES(bio)"
        );
        
        return $stmt->execute([
            $this->userId,
            $this->username,
            $this->displayName,
            $this->avatarUrl,
            $this->bio
        ]);
    }
    
    public function findByUserId(int $userId): bool {
        $stmt = $this->db->prepare("SELECT * FROM user_profiles WHERE user_id = ? LIMIT 1");
        $stmt->execute([$userId]);
        $profile = $stmt->fetch();
        
        if ($profile) {
            $this->loadFromArray($profile);
            return true;
        }
        
        return false;
    }
    
    public function findByUsername(string $username): bool {
        $stmt = $this->db->prepare("SELECT * FROM user_profiles WHERE username = ? LIMIT 1");
        $stmt->execute([$username]);
        $profile = $stmt->fetch();
        
        if ($profile) {
            $this->loadFromArray($profile);
            return true;
        }
        
        return false;
    }
    
    private function loadFromArray(array $data): void {
        $this->userId = (int)$data['user_id'];
        $this->username = $data['username'];
        $this->displayName = $data['display_name'] ?? '';
        $this->avatarUrl = $data['avatar_url'] ?? '';
        $this->bio = $data['bio'] ?? '';
        $this->level = (int)$data['level'];
        $this->experiencePoints = (int)$data['experience_points'];
        $this->totalGames = (int)$data['total_games'];
        $this->gamesWon = (int)$data['games_won'];
        $this->gamesLost = (int)$data['games_lost'];
        $this->winStreak = (int)$data['win_streak'];
        $this->bestWinStreak = (int)$data['best_win_streak'];
        $this->totalCardsPlayed = (int)$data['total_cards_played'];
    }
    
    public function addExperience(int $points): bool {
        $newXP = $this->experiencePoints + $points;
        $newLevel = (int)sqrt($newXP / 100) + 1;
        
        $stmt = $this->db->prepare(
            "UPDATE user_profiles 
             SET experience_points = ?, level = ? 
             WHERE user_id = ?"
        );
        
        $result = $stmt->execute([$newXP, $newLevel, $this->userId]);
        
        if ($result) {
            $this->experiencePoints = $newXP;
            $this->level = $newLevel;
        }
        
        return $result;
    }
    
    public function updateStats(bool $won, int $cardsPlayed): bool {
        $newStreak = $won ? $this->winStreak + 1 : 0;
        
        $stmt = $this->db->prepare(
            "UPDATE user_profiles SET 
             total_games = total_games + 1,
             games_won = games_won + ?,
             games_lost = games_lost + ?,
             win_streak = ?,
             best_win_streak = GREATEST(best_win_streak, ?),
             total_cards_played = total_cards_played + ?
             WHERE user_id = ?"
        );
        
        return $stmt->execute([
            (int)$won,
            (int)!$won,
            $newStreak,
            $newStreak,
            $cardsPlayed,
            $this->userId
        ]);
    }
    
    public function toArray(): array {
        $winRate = $this->totalGames > 0 
            ? round(($this->gamesWon / $this->totalGames) * 100, 2) 
            : 0;
        
        return [
            'userId' => $this->userId,
            'username' => $this->username,
            'displayName' => $this->displayName,
            'avatarUrl' => $this->avatarUrl,
            'bio' => $this->bio,
            'level' => $this->level,
            'experiencePoints' => $this->experiencePoints,
            'totalGames' => $this->totalGames,
            'gamesWon' => $this->gamesWon,
            'gamesLost' => $this->gamesLost,
            'winRate' => $winRate,
            'winStreak' => $this->winStreak,
            'bestWinStreak' => $this->bestWinStreak,
            'totalCardsPlayed' => $this->totalCardsPlayed
        ];
    }
}