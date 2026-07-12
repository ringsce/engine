<?php
namespace App\Models;

use PDO;

class ForumCategory {
    private PDO $db;
    public ?int $id = null;
    public string $name;
    public string $slug;
    public string $description = '';
    public int $displayOrder = 0;

    public function __construct(PDO $db) {
        $this->db = $db;
    }

    public function findById(int $id): bool {
        $stmt = $this->db->prepare("SELECT * FROM forum_categories WHERE id = ? LIMIT 1");
        $stmt->execute([$id]);
        $row = $stmt->fetch();

        if ($row) {
            $this->loadFromArray($row);
            return true;
        }

        return false;
    }

    private function loadFromArray(array $data): void {
        $this->id = (int)$data['id'];
        $this->name = $data['name'];
        $this->slug = $data['slug'];
        $this->description = $data['description'] ?? '';
        $this->displayOrder = (int)$data['display_order'];
    }

    public function getAllWithStats(): array {
        $stmt = $this->db->prepare(
            "SELECT c.id, c.name, c.slug, c.description, c.display_order,
                    COUNT(DISTINCT t.id) as thread_count,
                    COUNT(p.id) as post_count,
                    MAX(t.last_post_at) as last_activity_at
             FROM forum_categories c
             LEFT JOIN forum_threads t ON t.category_id = c.id
             LEFT JOIN forum_posts p ON p.thread_id = t.id
             GROUP BY c.id, c.name, c.slug, c.description, c.display_order
             ORDER BY c.display_order ASC, c.name ASC"
        );
        $stmt->execute();
        return $stmt->fetchAll();
    }

    public function toArray(): array {
        return [
            'id' => $this->id,
            'name' => $this->name,
            'slug' => $this->slug,
            'description' => $this->description,
            'displayOrder' => $this->displayOrder
        ];
    }
}
