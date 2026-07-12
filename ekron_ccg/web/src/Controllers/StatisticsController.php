<?php
namespace App\Controllers;

use App\Models\ServerStatistics;
use PDO;

class StatisticsController {
    private PDO $db;

    public function __construct(PDO $db) {
        $this->db = $db;
    }

    public function get(): void {
        $stats = new ServerStatistics($this->db);
        $stats->updateActiveUsers();

        echo json_encode([
            'success' => true,
            'statistics' => $stats->getAll(),
            'daily' => $stats->getDailyStats()
        ]);
    }
}
