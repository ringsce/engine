<?php
namespace App\Controllers;

use App\Models\{Resource, ResourceComment};
use App\Middleware\{AuthMiddleware, CsrfMiddleware};
use PDO;

class ResourceCommentController {
    private PDO $db;

    public function __construct(PDO $db) {
        $this->db = $db;
    }

    public function listByResource(int $resourceId): void {
        $resource = new Resource($this->db);
        if (!$resource->findById($resourceId)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Resource not found']);
            return;
        }

        $page = max(1, (int)($_GET['page'] ?? 1));
        $limit = min(50, max(1, (int)($_GET['limit'] ?? 20)));
        $offset = ($page - 1) * $limit;

        $comment = new ResourceComment($this->db);

        echo json_encode([
            'success' => true,
            'comments' => $comment->getByResource($resourceId, $limit, $offset),
            'page' => $page,
            'limit' => $limit
        ]);
    }

    public function create(int $resourceId): void {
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

        $resource = new Resource($this->db);
        if (!$resource->findById($resourceId)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Resource not found']);
            return;
        }

        $comment = new ResourceComment($this->db);
        $comment->resourceId = $resourceId;
        $comment->userId = $auth->userId;
        $comment->body = $body;

        if ($comment->create()) {
            http_response_code(201);
            echo json_encode(['success' => true, 'message' => 'Comment added', 'comment' => $comment->toArray()]);
        } else {
            http_response_code(500);
            echo json_encode(['success' => false, 'message' => 'Failed to add comment']);
        }
    }

    public function delete(int $id): void {
        $auth = AuthMiddleware::handle();

        $csrf = new CsrfMiddleware($this->db);
        if (!$csrf->validate($auth->userId)) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Invalid CSRF token']);
            return;
        }

        $comment = new ResourceComment($this->db);
        if (!$comment->findById($id)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Comment not found']);
            return;
        }

        $isOwner = $comment->userId === $auth->userId;
        $isModerator = in_array($auth->role ?? 'user', ['moderator', 'admin'], true);

        if (!$isOwner && !$isModerator) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Insufficient permissions']);
            return;
        }

        $comment->delete();

        echo json_encode(['success' => true, 'message' => 'Comment deleted']);
    }
}
