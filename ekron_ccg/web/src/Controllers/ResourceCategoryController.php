<?php
namespace App\Controllers;

use App\Models\ResourceCategory;
use PDO;

class ResourceCategoryController {
    private PDO $db;

    public function __construct(PDO $db) {
        $this->db = $db;
    }

    public function getCategories(): void {
        $category = new ResourceCategory($this->db);

        echo json_encode([
            'success' => true,
            'categories' => $category->getAllWithStats()
        ]);
    }
}
