<?php
require_once __DIR__ . '/../vendor/autoload.php';

use Dotenv\Dotenv;
use App\Router;
use App\Middleware\CorsMiddleware;
use App\Controllers\{
    AuthController,
    ProfileController,
    LeaderboardController,
    StatisticsController,
    CsrfController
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
