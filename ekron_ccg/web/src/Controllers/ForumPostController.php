<?php
namespace App\Controllers;

use App\Models\{ForumThread, ForumPost};
use App\Middleware\{AuthMiddleware, CsrfMiddleware};
use PDO;

class ForumPostController {
    private PDO $db;

    public function __construct(PDO $db) {
        $this->db = $db;
    }

    public function listByThread(int $threadId): void {
        $thread = new ForumThread($this->db);
        if (!$thread->findById($threadId)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Thread not found']);
            return;
        }

        $page = max(1, (int)($_GET['page'] ?? 1));
        $limit = min(50, max(1, (int)($_GET['limit'] ?? 20)));
        $offset = ($page - 1) * $limit;

        $post = new ForumPost($this->db);

        echo json_encode([
            'success' => true,
            'thread' => $thread->toArray(),
            'posts' => $post->getByThread($threadId, $limit, $offset),
            'page' => $page,
            'limit' => $limit
        ]);
    }

    public function create(int $threadId): void {
        $auth = AuthMiddleware::handle();
        $data = json_decode(file_get_contents('php://input'), true);

        $csrf = new CsrfMiddleware($this->db);
        if (!$csrf->validate($auth->userId)) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Invalid CSRF token']);
            return;
        }

        $body = trim($data['body'] ?? '');
        if (!$body) {
            http_response_code(400);
            echo json_encode(['success' => false, 'message' => 'Body is required']);
            return;
        }

        $thread = new ForumThread($this->db);
        if (!$thread->findById($threadId)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Thread not found']);
            return;
        }

        $isModerator = in_array($auth->role ?? 'user', ['moderator', 'admin'], true);
        if ($thread->isLocked && !$isModerator) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Thread is locked']);
            return;
        }

        $post = new ForumPost($this->db);
        $post->threadId = $threadId;
        $post->userId = $auth->userId;
        $post->body = $body;

        if ($post->create()) {
            $thread->touchLastPost($auth->userId);

            http_response_code(201);
            echo json_encode(['success' => true, 'message' => 'Reply posted', 'post' => $post->toArray()]);
        } else {
            http_response_code(500);
            echo json_encode(['success' => false, 'message' => 'Failed to post reply']);
        }
    }

    public function like(int $id): void {
        $auth = AuthMiddleware::handle();

        $csrf = new CsrfMiddleware($this->db);
        if (!$csrf->validate($auth->userId)) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Invalid CSRF token']);
            return;
        }

        $post = new ForumPost($this->db);
        if (!$post->findById($id)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Post not found']);
            return;
        }

        $result = $post->toggleLike($auth->userId);

        echo json_encode(['success' => true] + $result);
    }

    public function delete(int $id): void {
        $auth = AuthMiddleware::handle();

        $csrf = new CsrfMiddleware($this->db);
        if (!$csrf->validate($auth->userId)) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Invalid CSRF token']);
            return;
        }

        $post = new ForumPost($this->db);
        if (!$post->findById($id)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Post not found']);
            return;
        }

        if ($post->isFirstPost) {
            http_response_code(400);
            echo json_encode(['success' => false, 'message' => 'Delete the thread instead of its first post']);
            return;
        }

        $isOwner = $post->userId === $auth->userId;
        $isModerator = in_array($auth->role ?? 'user', ['moderator', 'admin'], true);

        if (!$isOwner && !$isModerator) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Insufficient permissions']);
            return;
        }

        $post->delete();

        echo json_encode(['success' => true, 'message' => 'Post deleted']);
    }
}
