<?php
namespace App\Controllers;

use App\Models\{ResourceCategory, Resource};
use App\Middleware\{AuthMiddleware, CsrfMiddleware};
use App\Services\JWTService;
use PDO;

class ResourceController {
    private PDO $db;

    // Uploads are restricted to images only - there's no other file-upload
    // code anywhere in this codebase to reuse, and a decklist is just data
    // (see Resource::$bodyText), so the only new attack surface is "accept
    // an image". Real content type is checked below via finfo/getimagesize,
    // never the client-supplied filename/MIME.
    private const MAX_UPLOAD_BYTES = 5 * 1024 * 1024;
    private const ALLOWED_MIME_EXTENSIONS = [
        'image/jpeg' => 'jpg',
        'image/png' => 'png',
        'image/gif' => 'gif',
        'image/webp' => 'webp'
    ];

    public function __construct(PDO $db) {
        $this->db = $db;
    }

    public function listByCategory(int $categoryId): void {
        $category = new ResourceCategory($this->db);
        if (!$category->findById($categoryId)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Category not found']);
            return;
        }

        $page = max(1, (int)($_GET['page'] ?? 1));
        $limit = min(50, max(1, (int)($_GET['limit'] ?? 20)));
        $offset = ($page - 1) * $limit;

        $auth = $this->getOptionalAuth();
        $isModerator = $auth && in_array($auth->role ?? 'user', ['moderator', 'admin'], true);

        $resource = new Resource($this->db);

        echo json_encode([
            'success' => true,
            'category' => $category->toArray(),
            'resources' => $resource->getByCategory($categoryId, $limit, $offset, $isModerator),
            'page' => $page,
            'limit' => $limit
        ]);
    }

    public function create(int $categoryId): void {
        $auth = AuthMiddleware::handle();

        $csrf = new CsrfMiddleware($this->db);
        if (!$csrf->validate($auth->userId)) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Invalid CSRF token']);
            return;
        }

        $title = trim($_POST['title'] ?? '');
        $description = trim($_POST['description'] ?? '');
        $bodyText = trim($_POST['bodyText'] ?? '');

        if (!$title) {
            http_response_code(400);
            echo json_encode(['success' => false, 'message' => 'Title is required']);
            return;
        }

        $category = new ResourceCategory($this->db);
        if (!$category->findById($categoryId)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Category not found']);
            return;
        }

        $imagePath = null;

        if (!empty($_FILES['image']) && $_FILES['image']['error'] !== UPLOAD_ERR_NO_FILE) {
            $imagePath = $this->handleImageUpload($_FILES['image']);

            if ($imagePath === null) {
                return; // handleImageUpload() already sent the error response
            }
        }

        $resource = new Resource($this->db);
        $resource->categoryId = $categoryId;
        $resource->userId = $auth->userId;
        $resource->title = $title;
        $resource->description = $description;
        $resource->bodyText = $bodyText;
        $resource->imagePath = $imagePath;
        $resource->status = 'pending';

        if ($resource->create()) {
            http_response_code(201);
            echo json_encode([
                'success' => true,
                'message' => 'Resource submitted for approval',
                'resource' => $resource->toArray()
            ]);
        } else {
            http_response_code(500);
            echo json_encode(['success' => false, 'message' => 'Failed to submit resource']);
        }
    }

    /**
     * Validates and stores an uploaded image, returning its DB-stored
     * relative path, or null (after writing the error response itself) if
     * validation failed.
     */
    private function handleImageUpload(array $file): ?string {
        if ($file['error'] !== UPLOAD_ERR_OK) {
            http_response_code(400);
            echo json_encode(['success' => false, 'message' => 'Image upload failed']);
            return null;
        }

        if ($file['size'] > self::MAX_UPLOAD_BYTES) {
            http_response_code(400);
            echo json_encode(['success' => false, 'message' => 'Image exceeds the 5MB size limit']);
            return null;
        }

        if (!is_uploaded_file($file['tmp_name'])) {
            http_response_code(400);
            echo json_encode(['success' => false, 'message' => 'Invalid upload']);
            return null;
        }

        // Never trust the client-supplied extension/Content-Type - identify
        // the real content by its magic bytes, and confirm it actually
        // decodes as an image (defends against polyglot files).
        $finfo = finfo_open(FILEINFO_MIME_TYPE);
        $mimeType = finfo_file($finfo, $file['tmp_name']);
        finfo_close($finfo);

        if (!isset(self::ALLOWED_MIME_EXTENSIONS[$mimeType]) || @getimagesize($file['tmp_name']) === false) {
            http_response_code(400);
            echo json_encode(['success' => false, 'message' => 'File must be a JPEG, PNG, GIF, or WebP image']);
            return null;
        }

        $extension = self::ALLOWED_MIME_EXTENSIONS[$mimeType];
        $filename = bin2hex(random_bytes(16)) . '.' . $extension;

        $uploadDir = __DIR__ . '/../../public/uploads/resources/';
        if (!is_dir($uploadDir)) {
            mkdir($uploadDir, 0755, true);
        }

        if (!move_uploaded_file($file['tmp_name'], $uploadDir . $filename)) {
            http_response_code(500);
            echo json_encode(['success' => false, 'message' => 'Failed to store uploaded image']);
            return null;
        }

        return 'uploads/resources/' . $filename;
    }

    public function getOne(int $id): void {
        $resource = new Resource($this->db);
        if (!$resource->findById($id)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Resource not found']);
            return;
        }

        if ($resource->status !== 'approved') {
            $auth = $this->getOptionalAuth();
            $isOwner = $auth && $resource->userId === $auth->userId;
            $isModerator = $auth && in_array($auth->role ?? 'user', ['moderator', 'admin'], true);

            if (!$isOwner && !$isModerator) {
                http_response_code(404);
                echo json_encode(['success' => false, 'message' => 'Resource not found']);
                return;
            }
        } else {
            $resource->incrementViewCount();
        }

        echo json_encode(['success' => true, 'resource' => $resource->toArray()]);
    }

    public function approve(int $id): void {
        $this->setStatus($id, 'approved');
    }

    public function reject(int $id): void {
        $this->setStatus($id, 'rejected');
    }

    private function setStatus(int $id, string $status): void {
        $auth = AuthMiddleware::handle();
        AuthMiddleware::requireRole($auth, ['moderator', 'admin']);

        $csrf = new CsrfMiddleware($this->db);
        if (!$csrf->validate($auth->userId)) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Invalid CSRF token']);
            return;
        }

        $resource = new Resource($this->db);
        if (!$resource->findById($id)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Resource not found']);
            return;
        }

        $resource->setStatus($status);

        echo json_encode(['success' => true, 'resource' => $resource->toArray()]);
    }

    public function like(int $id): void {
        $auth = AuthMiddleware::handle();

        $csrf = new CsrfMiddleware($this->db);
        if (!$csrf->validate($auth->userId)) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Invalid CSRF token']);
            return;
        }

        $resource = new Resource($this->db);
        if (!$resource->findById($id)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Resource not found']);
            return;
        }

        $result = $resource->toggleLike($auth->userId);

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

        $resource = new Resource($this->db);
        if (!$resource->findById($id)) {
            http_response_code(404);
            echo json_encode(['success' => false, 'message' => 'Resource not found']);
            return;
        }

        $isOwner = $resource->userId === $auth->userId;
        $isModerator = in_array($auth->role ?? 'user', ['moderator', 'admin'], true);

        if (!$isOwner && !$isModerator) {
            http_response_code(403);
            echo json_encode(['success' => false, 'message' => 'Insufficient permissions']);
            return;
        }

        if ($resource->imagePath) {
            $fullPath = __DIR__ . '/../../public/' . $resource->imagePath;
            if (is_file($fullPath)) {
                unlink($fullPath);
            }
        }

        $resource->delete();

        echo json_encode(['success' => true, 'message' => 'Resource deleted']);
    }

    private function getOptionalAuth(): ?object {
        $headers = getallheaders();
        $authHeader = $headers['Authorization'] ?? '';

        if (!$authHeader || !str_starts_with($authHeader, 'Bearer ')) {
            return null;
        }

        return JWTService::decode(substr($authHeader, 7));
    }
}
