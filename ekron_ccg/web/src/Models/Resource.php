<?php
namespace App\Models;

use PDO;

class Resource {
    private PDO $db;
    public ?int $id = null;
    public int $categoryId;
    public int $userId;
    public string $title;
    public string $description = '';
    public string $bodyText = '';
    public ?string $imagePath = null;
    public string $status = 'pending';
    public int $viewCount = 0;
    public int $likeCount = 0;
    public ?string $createdAt = null;

    public function __construct(PDO $db) {
        $this->db = $db;
    }

    public function create(): bool {
        $stmt = $this->db->prepare(
            "INSERT INTO resources (category_id, user_id, title, description, body_text, image_path, status)
             VALUES (?, ?, ?, ?, ?, ?, ?)"
        );

        $result = $stmt->execute([
            $this->categoryId,
            $this->userId,
            $this->title,
            $this->description,
            $this->bodyText,
            $this->imagePath,
            $this->status
        ]);

        if ($result) {
            $this->id = (int)$this->db->lastInsertId();
        }

        return $result;
    }

    public function findById(int $id): bool {
        $stmt = $this->db->prepare("SELECT * FROM resources WHERE id = ? LIMIT 1");
        $stmt->execute([$id]);
        $row = $stmt->fetch();

        if ($row) {
            $this->loadFromArray($row);
            return true;
        }

        return false;
    }

    private function loadFromArray(array $data): void {
        $this->id = (int)$data['id'];
        $this->categoryId = (int)$data['category_id'];
        $this->userId = (int)$data['user_id'];
        $this->title = $data['title'];
        $this->description = $data['description'] ?? '';
        $this->bodyText = $data['body_text'] ?? '';
        $this->imagePath = $data['image_path'];
        $this->status = $data['status'];
        $this->viewCount = (int)$data['view_count'];
        $this->likeCount = (int)$data['like_count'];
        $this->createdAt = $data['created_at'];
    }

    public function getByCategory(int $categoryId, int $limit, int $offset, bool $includePending = false): array {
        $statusClause = $includePending ? "" : "AND r.status = 'approved'";

        $stmt = $this->db->prepare(
            "SELECT r.id, r.title, r.description, r.image_path, r.status,
                    r.view_count, r.like_count, r.created_at,
                    up.username, up.avatar_url
             FROM resources r
             JOIN user_profiles up ON up.user_id = r.user_id
             WHERE r.category_id = ? {$statusClause}
             ORDER BY r.created_at DESC
             LIMIT ? OFFSET ?"
        );
        $stmt->bindValue(1, $categoryId, PDO::PARAM_INT);
        $stmt->bindValue(2, $limit, PDO::PARAM_INT);
        $stmt->bindValue(3, $offset, PDO::PARAM_INT);
        $stmt->execute();
        return $stmt->fetchAll();
    }

    public function incrementViewCount(): bool {
        $stmt = $this->db->prepare("UPDATE resources SET view_count = view_count + 1 WHERE id = ?");
        $result = $stmt->execute([$this->id]);

        if ($result) {
            $this->viewCount++;
        }

        return $result;
    }

    public function setStatus(string $status): bool {
        $stmt = $this->db->prepare("UPDATE resources SET status = ? WHERE id = ?");
        $result = $stmt->execute([$status, $this->id]);

        if ($result) {
            $this->status = $status;
        }

        return $result;
    }

    public function delete(): bool {
        $stmt = $this->db->prepare("DELETE FROM resources WHERE id = ?");
        return $stmt->execute([$this->id]);
    }

    public function toggleLike(int $userId): array {
        $stmt = $this->db->prepare("SELECT id FROM resource_likes WHERE resource_id = ? AND user_id = ?");
        $stmt->execute([$this->id, $userId]);
        $existing = $stmt->fetch();

        if ($existing) {
            $del = $this->db->prepare("DELETE FROM resource_likes WHERE id = ?");
            $del->execute([$existing['id']]);
            $liked = false;
        } else {
            $ins = $this->db->prepare("INSERT INTO resource_likes (resource_id, user_id) VALUES (?, ?)");
            $ins->execute([$this->id, $userId]);
            $liked = true;
        }

        $count = $this->db->prepare("SELECT COUNT(*) as c FROM resource_likes WHERE resource_id = ?");
        $count->execute([$this->id]);
        $likeCount = (int)$count->fetch()['c'];

        $update = $this->db->prepare("UPDATE resources SET like_count = ? WHERE id = ?");
        $update->execute([$likeCount, $this->id]);
        $this->likeCount = $likeCount;

        return ['liked' => $liked, 'likeCount' => $likeCount];
    }

    public function toArray(): array {
        return [
            'id' => $this->id,
            'categoryId' => $this->categoryId,
            'userId' => $this->userId,
            'title' => $this->title,
            'description' => $this->description,
            'bodyText' => $this->bodyText,
            'imagePath' => $this->imagePath,
            'status' => $this->status,
            'viewCount' => $this->viewCount,
            'likeCount' => $this->likeCount,
            'createdAt' => $this->createdAt
        ];
    }
}
