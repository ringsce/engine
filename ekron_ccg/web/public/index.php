<?php
// This file is the JSON API's entry point (routes registered below are all
// under /api/...) - it's not a page. Apache's DirectoryIndex prefers
// index.html for a bare "/" (see public/index.html), but a direct hit on
// "/index.php" itself - an old bookmark, browser autocomplete, someone
// typing it by hand - bypasses that and lands here with no matching route,
// which used to just dump a bare {"error":"Route not found"} in the
// browser. Send it to "/" instead so it gets the same friendly redirect.
if (parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH) === '/index.php') {
    header('Location: /');
    exit;
}

require_once __DIR__ . '/../vendor/autoload.php';

use Dotenv\Dotenv;
use App\Router;
use App\Middleware\CorsMiddleware;
use App\Controllers\{
    AuthController,
    ProfileController,
    LeaderboardController,
    StatisticsController,
    CsrfController,
    ForumCategoryController,
    ForumThreadController,
    ForumPostController,
    ResourceCategoryController,
    ResourceController,
    ResourceCommentController
};
use App\Services\JWTService;

// Load environment variables
$dotenv = Dotenv::createImmutable(__DIR__ . '/..');
$dotenv->load();

// Initialize JWT
JWTService::init();

// Database connection
require_once __DIR__ . '/../config/database.php';
$db = Database::getConnection();

// Handle CORS
CorsMiddleware::handle();

// Set JSON header
header('Content-Type: application/json');

// Initialize router
$router = new Router();

// Auth routes
$auth = new AuthController($db);
$router->post('/api/auth/register', [$auth, 'register']);
$router->post('/api/auth/login', [$auth, 'login']);
$router->post('/api/auth/recover', [$auth, 'requestPasswordReset']);
$router->post('/api/auth/reset-password', [$auth, 'resetPassword']);

// CSRF routes
$csrf = new CsrfController($db);
$router->get('/api/csrf/token', [$csrf, 'getToken']);

// Profile routes
$profile = new ProfileController($db);
$router->get('/api/profile/me', [$profile, 'getMyProfile']);
$router->get('/api/profile/{username}', [$profile, 'getProfile']);
$router->put('/api/profile', [$profile, 'updateProfile']);
$router->post('/api/profile/avatar', [$profile, 'uploadAvatar']);

// Leaderboard routes
$leaderboard = new LeaderboardController($db);
$router->get('/api/leaderboard/{type}', function($type) use ($leaderboard) {
    $limit = (int)($_GET['limit'] ?? 100);
    $leaderboard->get($type, $limit);
});

// Statistics routes
$statistics = new StatisticsController($db);
$router->get('/api/statistics', [$statistics, 'get']);

// Forum routes
$forumCategories = new ForumCategoryController($db);
$router->get('/api/forum/categories', [$forumCategories, 'getCategories']);

$forumThreads = new ForumThreadController($db);
$router->get('/api/forum/categories/{id}/threads', [$forumThreads, 'listByCategory']);
$router->post('/api/forum/categories/{id}/threads', [$forumThreads, 'create']);
$router->get('/api/forum/threads/{id}', [$forumThreads, 'getOne']);
$router->post('/api/forum/threads/{id}/pin', [$forumThreads, 'pin']);
$router->post('/api/forum/threads/{id}/lock', [$forumThreads, 'lock']);
$router->delete('/api/forum/threads/{id}', [$forumThreads, 'delete']);

$forumPosts = new ForumPostController($db);
$router->get('/api/forum/threads/{id}/posts', [$forumPosts, 'listByThread']);
$router->post('/api/forum/threads/{id}/posts', [$forumPosts, 'create']);
$router->post('/api/forum/posts/{id}/like', [$forumPosts, 'like']);
$router->delete('/api/forum/posts/{id}', [$forumPosts, 'delete']);

// Resource database routes
$resourceCategories = new ResourceCategoryController($db);
$router->get('/api/resources/categories', [$resourceCategories, 'getCategories']);

$resources = new ResourceController($db);
$router->get('/api/resources/categories/{id}/items', [$resources, 'listByCategory']);
$router->post('/api/resources/categories/{id}/items', [$resources, 'create']);
$router->get('/api/resources/{id}', [$resources, 'getOne']);
$router->delete('/api/resources/{id}', [$resources, 'delete']);
$router->post('/api/resources/{id}/approve', [$resources, 'approve']);
$router->post('/api/resources/{id}/reject', [$resources, 'reject']);
$router->post('/api/resources/{id}/like', [$resources, 'like']);

$resourceComments = new ResourceCommentController($db);
$router->get('/api/resources/{id}/comments', [$resourceComments, 'listByResource']);
$router->post('/api/resources/{id}/comments', [$resourceComments, 'create']);
$router->delete('/api/resource-comments/{id}', [$resourceComments, 'delete']);

// Health check
$router->get('/api/health', function() {
    echo json_encode([
        'status' => 'ok',
        'timestamp' => time(),
        'php_version' => PHP_VERSION
    ]);
});

// Dispatch router
try {
    $router->dispatch();
} catch (Exception $e) {
    http_response_code(500);
    echo json_encode([
        'success' => false,
        'message' => 'Internal server error',
        'error' => $e->getMessage()
    ]);
}
