<?php
namespace App\Models;

use PDO;

class ForumPost {
    private PDO $db;
    public ?int $id = null;
    public int $threadId;
    public int $userId;
    public string $body;
    public bool $isFirstPost = false;
    public ?string $createdAt = null;

    public function __construct(PDO $db) {
        $this->db = $db;
    }

    public function create(): bool {
        $stmt = $this->db->prepare(
            "INSERT INTO forum_posts (thread_id, user_id, body, is_first_post) VALUES (?, ?, ?, ?)"
        );

        $result = $stmt->execute([
            $this->threadId,
            $this->userId,
            $this->body,
            (int)$this->isFirstPost
        ]);

        if ($result) {
            $this->id = (int)$this->db->lastInsertId();
        }

        return $result;
    }

    public function findById(int $id): bool {
        $stmt = $this->db->prepare("SELECT * FROM forum_posts WHERE id = ? LIMIT 1");
        $stmt->execute([$id]);
        $row = $stmt->fetch();

        if ($row) {
            $this->id = (int)$row['id'];
            $this->threadId = (int)$row['thread_id'];
            $this->userId = (int)$row['user_id'];
            $this->body = $row['body'];
            $this->isFirstPost = (bool)$row['is_first_post'];
            $this->createdAt = $row['created_at'];
            return true;
        }

        return false;
    }

    public function getByThread(int $threadId, int $limit, int $offset): array {
        $stmt = $this->db->prepare(
            "SELECT p.id, p.user_id, p.body, p.is_first_post, p.created_at,
                    up.username, up.avatar_url, up.level,
                    (SELECT COUNT(*) FROM forum_likes fl WHERE fl.post_id = p.id) as like_count
             FROM forum_posts p
             JOIN user_profiles up ON up.user_id = p.user_id
             WHERE p.thread_id = ?
             ORDER BY p.created_at ASC
             LIMIT ? OFFSET ?"
        );
        $stmt->bindValue(1, $threadId, PDO::PARAM_INT);
        $stmt->bindValue(2, $limit, PDO::PARAM_INT);
        $stmt->bindValue(3, $offset, PDO::PARAM_INT);
        $stmt->execute();
        return $stmt->fetchAll();
    }

    public function delete(): bool {
        $stmt = $this->db->prepare("DELETE FROM forum_posts WHERE id = ?");
        return $stmt->execute([$this->id]);
    }

    public function toggleLike(int $userId): array {
        $stmt = $this->db->prepare("SELECT id FROM forum_likes WHERE post_id = ? AND user_id = ?");
        $stmt->execute([$this->id, $userId]);
        $existing = $stmt->fetch();

        if ($existing) {
            $del = $this->db->prepare("DELETE FROM forum_likes WHERE id = ?");
            $del->execute([$existing['id']]);
            $liked = false;
        } else {
            $ins = $this->db->prepare("INSERT INTO forum_likes (post_id, user_id) VALUES (?, ?)");
            $ins->execute([$this->id, $userId]);
            $liked = true;
        }

        $count = $this->db->prepare("SELECT COUNT(*) as c FROM forum_likes WHERE post_id = ?");
        $count->execute([$this->id]);
        $likeCount = (int)$count->fetch()['c'];

        return ['liked' => $liked, 'likeCount' => $likeCount];
    }

    public function toArray(): array {
        return [
            'id' => $this->id,
            'threadId' => $this->threadId,
            'userId' => $this->userId,
            'body' => $this->body,
            'isFirstPost' => $this->isFirstPost,
            'createdAt' => $this->createdAt
        ];
    }
}
