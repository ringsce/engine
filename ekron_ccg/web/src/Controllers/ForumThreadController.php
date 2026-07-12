<?php
namespace App\Controllers;

use App\Models\{ForumCategory, ForumThread, ForumPost};
use App\Middleware\{AuthMiddleware, CsrfMiddleware};
use PDO;

class ForumThreadController {
    private PDO $db;

    public function __construct(PDO $db) {
        $this->db = $db;
    }

    public function listByCategory(int $categoryId): void {
        $category = new ForumCategory($this->db);

        if (!$category->findById($categoryId)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Category not found']);
            return;
        }

        $page = max(1, (int)($_GET['page'] ?? 1));
        $limit = min(50, max(1, (int)($_GET['limit'] ?? 20)));
        $offset = ($page - 1) * $limit;

        $thread = new ForumThread($this->db);

        echo json_encode([
            'success' => true,
            'category' => $category->toArray(),
            'threads' => $thread->getByCategory($categoryId, $limit, $offset),
            'page' => $page,
            'limit' => $limit
        ]);
    }

    public function create(int $categoryId): void {
        $auth = AuthMiddleware::handle();
        $data = json_decode(file_get_contents('php://input'), true);

        $csrf = new CsrfMiddleware($this->db);
        if (!$csrf->validate($auth->userId)) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Invalid CSRF token']);
            return;
        }

        $title = trim($data['title'] ?? '');
        $body = trim($data['body'] ?? '');

        if (!$title || !$body) {
            http_response_code(400);
            echo json_encode(['success' => false, 'message' => 'Title and body are required']);
            return;
        }

        $category = new ForumCategory($this->db);
        if (!$category->findById($categoryId)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Category not found']);
            return;
        }

        $this->db->beginTransaction();

        try {
            $thread = new ForumThread($this->db);
            $thread->categoryId = $categoryId;
            $thread->userId = $auth->userId;
            $thread->title = $title;
            $thread->create();

            $post = new ForumPost($this->db);
            $post->threadId = $thread->id;
            $post->userId = $auth->userId;
            $post->body = $body;
            $post->isFirstPost = true;
            $post->create();

            $this->db->commit();
        } catch (\Exception $e) {
            $this->db->rollBack();
            http_response_code(500);
            echo json_encode(['success' => false, 'message' => 'Failed to create thread']);
            return;
        }

        http_response_code(201);
        echo json_encode([
            'success' => true,
            'message' => 'Thread created',
            'thread' => $thread->toArray(),
            'post' => $post->toArray()
        ]);
    }

    public function getOne(int $id): void {
        $thread = new ForumThread($this->db);

        if (!$thread->findById($id)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Thread not found']);
            return;
        }

        $thread->incrementViewCount();

        echo json_encode(['success' => true, 'thread' => $thread->toArray()]);
    }

    public function pin(int $id): void {
        $auth = AuthMiddleware::handle();
        AuthMiddleware::requireRole($auth, ['moderator', 'admin']);

        $csrf = new CsrfMiddleware($this->db);
        if (!$csrf->validate($auth->userId)) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Invalid CSRF token']);
            return;
        }

        $thread = new ForumThread($this->db);
        if (!$thread->findById($id)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Thread not found']);
            return;
        }

        $thread->setPinned(!$thread->isPinned);

        echo json_encode(['success' => true, 'thread' => $thread->toArray()]);
    }

    public function lock(int $id): void {
        $auth = AuthMiddleware::handle();
        AuthMiddleware::requireRole($auth, ['moderator', 'admin']);

        $csrf = new CsrfMiddleware($this->db);
        if (!$csrf->validate($auth->userId)) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Invalid CSRF token']);
            return;
        }

        $thread = new ForumThread($this->db);
        if (!$thread->findById($id)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Thread not found']);
            return;
        }

        $thread->setLocked(!$thread->isLocked);

        echo json_encode(['success' => true, 'thread' => $thread->toArray()]);
    }

    public function delete(int $id): void {
        $auth = AuthMiddleware::handle();

        $csrf = new CsrfMiddleware($this->db);
        if (!$csrf->validate($auth->userId)) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Invalid CSRF token']);
            return;
        }

        $thread = new ForumThread($this->db);
        if (!$thread->findById($id)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Thread not found']);
            return;
        }

        $isOwner = $thread->userId === $auth->userId;
        $isModerator = in_array($auth->role ?? 'user', ['moderator', 'admin'], true);

        if (!$isOwner && !$isModerator) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Insufficient permissions']);
            return;
        }

        $thread->delete();

        echo json_encode(['success' => true, 'message' => 'Thread deleted']);
    }
}
