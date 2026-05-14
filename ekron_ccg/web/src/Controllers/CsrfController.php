<?php
namespace App\Controllers;

use App\Middleware\{AuthMiddleware, CsrfMiddleware};
use PDO;

class CsrfController {
    private PDO $db;
    
    public function __construct(PDO $db) {
        $this->db = $db;
    }
    
    public function getToken(): void {
        $auth = AuthMiddleware::handle();
        $csrf = new CsrfMiddleware($this->db);
        
        $token = $csrf->generate($auth->userId);
        
        echo json_encode([
            'success' => true,
            'csrfToken' => $token
        ]);
    }
}