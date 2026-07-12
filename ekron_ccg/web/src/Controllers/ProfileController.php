<?php
namespace App\Controllers;

use App\Models\UserProfile;
use App\Middleware\{AuthMiddleware, CsrfMiddleware};
use PDO;

class ProfileController {
    private PDO $db;
    
    public function __construct(PDO $db) {
        $this->db = $db;
    }
    
    public function getMyProfile(): void {
        $auth = AuthMiddleware::handle();
        $profile = new UserProfile($this->db);

        if ($profile->findByUserId($auth->userId)) {
            echo json_encode([
                'success' => true,
                'profile' => $profile->toArray()
            ]);
        } else {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Profile not found']);
        }
    }

    public function getProfile(string $username): void {
        $profile = new UserProfile($this->db);
        
        if ($profile->findByUsername($username)) {
            echo json_encode([
                'success' => true,
                'profile' => $profile->toArray()
            ]);
        } else {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Profile not found']);
        }
    }
    
    public function updateProfile(): void {
        $auth = AuthMiddleware::handle();
        $data = json_decode(file_get_contents('php://input'), true);
        
        $csrf = new CsrfMiddleware($this->db);
        if (!$csrf->validate($auth->userId)) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Invalid CSRF token']);
            return;
        }
        
        $profile = new UserProfile($this->db);
        
        if ($profile->findByUserId($auth->userId)) {
            $profile->displayName = $data['displayName'] ?? $profile->displayName;
            $profile->bio = $data['bio'] ?? $profile->bio;
            
            if ($profile->create()) {
                echo json_encode([
                    'success' => true,
                    'message' => 'Profile updated',
                    'profile' => $profile->toArray()
                ]);
            }
        }
    }
    
    public function uploadAvatar(): void {
        $auth = AuthMiddleware::handle();
        $data = json_decode(file_get_contents('php://input'), true);
        
        $csrf = new CsrfMiddleware($this->db);
        if (!$csrf->validate($auth->userId)) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Invalid CSRF token']);
            return;
        }
        
        $avatarUrl = $data['avatarUrl'] ?? '';
        
        $profile = new UserProfile($this->db);
        if ($profile->findByUserId($auth->userId)) {
            $profile->avatarUrl = $avatarUrl;
            $profile->create();
            
            echo json_encode([
                'success' => true,
                'avatarUrl' => $avatarUrl
            ]);
        }
    }
}