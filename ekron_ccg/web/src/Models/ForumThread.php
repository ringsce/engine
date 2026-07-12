<?php
namespace App\Models;

use PDO;

class ForumThread {
    private PDO $db;
    public ?int $id = null;
    public int $categoryId;
    public int $userId;
    public string $title;
    public bool $isPinned = false;
    public bool $isLocked = false;
    public int $viewCount = 0;
    public int $replyCount = 0;
    public ?string $lastPostAt = null;
    public ?int $lastPostUserId = null;

    public function __construct(PDO $db) {
        $this->db = $db;
    }

    public function create(): bool {
        $stmt = $this->db->prepare(
            "INSERT INTO forum_threads (category_id, user_id, title, last_post_at, last_post_user_id)
             VALUES (?, ?, ?, NOW(), ?)"
        );

        $result = $stmt->execute([
            $this->categoryId,
            $this->userId,
            $this->title,
            $this->userId
        ]);

        if ($result) {
            $this->id = (int)$this->db->lastInsertId();
        }

        return $result;
    }

    public function findById(int $id): bool {
        $stmt = $this->db->prepare("SELECT * FROM forum_threads WHERE id = ? LIMIT 1");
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
        $this->isPinned = (bool)$data['is_pinned'];
        $this->isLocked = (bool)$data['is_locked'];
        $this->viewCount = (int)$data['view_count'];
        $this->replyCount = (int)$data['reply_count'];
        $this->lastPostAt = $data['last_post_at'];
        $this->lastPostUserId = $data['last_post_user_id'] !== null ? (int)$data['last_post_user_id'] : null;
    }

    public function getByCategory(int $categoryId, int $limit, int $offset): array {
        $stmt = $this->db->prepare(
            "SELECT t.id, t.title, t.is_pinned, t.is_locked, t.view_count, t.reply_count,
                    t.last_post_at, t.created_at,
                    up.username, up.avatar_url,
                    lup.username as last_post_username
             FROM forum_threads t
             JOIN user_profiles up ON up.user_id = t.user_id
             LEFT JOIN user_profiles lup ON lup.user_id = t.last_post_user_id
             WHERE t.category_id = ?
             ORDER BY t.is_pinned DESC, t.last_post_at DESC
             LIMIT ? OFFSET ?"
        );
        $stmt->bindValue(1, $categoryId, PDO::PARAM_INT);
        $stmt->bindValue(2, $limit, PDO::PARAM_INT);
        $stmt->bindValue(3, $offset, PDO::PARAM_INT);
        $stmt->execute();
        return $stmt->fetchAll();
    }

    public function incrementViewCount(): bool {
        $stmt = $this->db->prepare("UPDATE forum_threads SET view_count = view_count + 1 WHERE id = ?");
        $result = $stmt->execute([$this->id]);

        if ($result) {
            $this->viewCount++;
        }

        return $result;
    }

    public function touchLastPost(int $userId): bool {
        $stmt = $this->db->prepare(
            "UPDATE forum_threads
             SET reply_count = reply_count + 1, last_post_at = NOW(), last_post_user_id = ?
             WHERE id = ?"
        );
        return $stmt->execute([$userId, $this->id]);
    }

    public function setPinned(bool $pinned): bool {
        $stmt = $this->db->prepare("UPDATE forum_threads SET is_pinned = ? WHERE id = ?");
        $result = $stmt->execute([(int)$pinned, $this->id]);

        if ($result) {
            $this->isPinned = $pinned;
        }

        return $result;
    }

    public function setLocked(bool $locked): bool {
        $stmt = $this->db->prepare("UPDATE forum_threads SET is_locked = ? WHERE id = ?");
        $result = $stmt->execute([(int)$locked, $this->id]);

        if ($result) {
            $this->isLocked = $locked;
        }

        return $result;
    }

    public function delete(): bool {
        $stmt = $this->db->prepare("DELETE FROM forum_threads WHERE id = ?");
        return $stmt->execute([$this->id]);
    }

    public function toArray(): array {
        return [
            'id' => $this->id,
            'categoryId' => $this->categoryId,
            'userId' => $this->userId,
            'title' => $this->title,
            'isPinned' => $this->isPinned,
            'isLocked' => $this->isLocked,
            'viewCount' => $this->viewCount,
            'replyCount' => $this->replyCount,
            'lastPostAt' => $this->lastPostAt
        ];
    }
}
