<?php
namespace App\Models;

use PDO;

class User {
    private PDO $db;
    public ?int $id = null;
    public string $email;
    public string $passwordHash;
    public bool $isVerified = false;
    public bool $twoFactorEnabled = true;
    public string $role = 'user';

    public function __construct(PDO $db) {
        $this->db = $db;
    }
    
    public function create(): bool {
        $stmt = $this->db->prepare(
            "INSERT INTO users (email, password_hash, is_verified, two_factor_enabled) 
             VALUES (?, ?, ?, ?)"
        );
        
        $result = $stmt->execute([
            $this->email,
            $this->passwordHash,
            (int)$this->isVerified,
            (int)$this->twoFactorEnabled
        ]);
        
        if ($result) {
            $this->id = (int)$this->db->lastInsertId();
        }
        
        return $result;
    }
    
    public function findByEmail(string $email): bool {
        $stmt = $this->db->prepare("SELECT * FROM users WHERE email = ? LIMIT 1");
        $stmt->execute([$email]);
        $user = $stmt->fetch();
        
        if ($user) {
            $this->id = $user['id'];
            $this->email = $user['email'];
            $this->passwordHash = $user['password_hash'];
            $this->isVerified = (bool)$user['is_verified'];
            $this->twoFactorEnabled = (bool)$user['two_factor_enabled'];
            $this->role = $user['role'] ?? 'user';
            return true;
        }
        
        return false;
    }
    
    public function findById(int $id): bool {
        $stmt = $this->db->prepare("SELECT * FROM users WHERE id = ? LIMIT 1");
        $stmt->execute([$id]);
        $user = $stmt->fetch();
        
        if ($user) {
            $this->id = $user['id'];
            $this->email = $user['email'];
            $this->passwordHash = $user['password_hash'];
            $this->isVerified = (bool)$user['is_verified'];
            $this->twoFactorEnabled = (bool)$user['two_factor_enabled'];
            $this->role = $user['role'] ?? 'user';
            return true;
        }
        
        return false;
    }
    
    public function updatePassword(string $newHash): bool {
        $stmt = $this->db->prepare("UPDATE users SET password_hash = ? WHERE id = ?");
        return $stmt->execute([$newHash, $this->id]);
    }
    
    public function toArray(): array {
        return [
            'id' => $this->id,
            'email' => $this->email,
            'isVerified' => $this->isVerified,
            'twoFactorEnabled' => $this->twoFactorEnabled,
            'role' => $this->role
        ];
    }
}