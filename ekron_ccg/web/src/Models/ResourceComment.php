<?php
namespace App\Models;

use PDO;

class ResourceComment {
    private PDO $db;
    public ?int $id = null;
    public int $resourceId;
    public int $userId;
    public string $body;
    public ?string $createdAt = null;

    public function __construct(PDO $db) {
        $this->db = $db;
    }

    public function create(): bool {
        $stmt = $this->db->prepare(
            "INSERT INTO resource_comments (resource_id, user_id, body) VALUES (?, ?, ?)"
        );

        $result = $stmt->execute([$this->resourceId, $this->userId, $this->body]);

        if ($result) {
            $this->id = (int)$this->db->lastInsertId();
        }

        return $result;
    }

    public function findById(int $id): bool {
        $stmt = $this->db->prepare("SELECT * FROM resource_comments WHERE id = ? LIMIT 1");
        $stmt->execute([$id]);
        $row = $stmt->fetch();

        if ($row) {
            $this->id = (int)$row['id'];
            $this->resourceId = (int)$row['resource_id'];
            $this->userId = (int)$row['user_id'];
            $this->body = $row['body'];
            $this->createdAt = $row['created_at'];
            return true;
        }

        return false;
    }

    public function getByResource(int $resourceId, int $limit, int $offset): array {
        $stmt = $this->db->prepare(
            "SELECT c.id, c.user_id, c.body, c.created_at,
                    up.username, up.avatar_url
             FROM resource_comments c
             JOIN user_profiles up ON up.user_id = c.user_id
             WHERE c.resource_id = ?
             ORDER BY c.created_at ASC
             LIMIT ? OFFSET ?"
        );
        $stmt->bindValue(1, $resourceId, PDO::PARAM_INT);
        $stmt->bindValue(2, $limit, PDO::PARAM_INT);
        $stmt->bindValue(3, $offset, PDO::PARAM_INT);
        $stmt->execute();
        return $stmt->fetchAll();
    }

    public function delete(): bool {
        $stmt = $this->db->prepare("DELETE FROM resource_comments WHERE id = ?");
        return $stmt->execute([$this->id]);
    }

    public function toArray(): array {
        return [
            'id' => $this->id,
            'resourceId' => $this->resourceId,
            'userId' => $this->userId,
            'body' => $this->body,
            'createdAt' => $this->createdAt
        ];
    }
}
