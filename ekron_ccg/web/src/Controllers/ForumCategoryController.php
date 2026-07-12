<?php
namespace App\Controllers;

use App\Models\ForumCategory;
use PDO;

class ForumCategoryController {
    private PDO $db;

    public function __construct(PDO $db) {
        $this->db = $db;
    }

    public function getCategories(): void {
        $category = new ForumCategory($this->db);

        echo json_encode([
            'success' => true,
            'categories' => $category->getAllWithStats()
        ]);
    }
}
