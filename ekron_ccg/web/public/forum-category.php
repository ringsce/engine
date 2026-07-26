<?php
require_once __DIR__ . '/../vendor/autoload.php';

use App\Kayte\KayteEngine;

$kayte = new KayteEngine(__DIR__ . '/../views', __DIR__ . '/../cache/views');
echo $kayte->render('forum-category', [
    'title' => 'Forum Category',
    'navWrap' => false,
    'navLinks' => [
        ['href' => '/dashboard.php', 'label' => 'Dashboard', 'active' => false],
        ['href' => '/forums.php', 'label' => 'Forums', 'active' => true],
        ['href' => '/resources.php', 'label' => 'Resources', 'active' => false],
        ['href' => '/profile.php', 'label' => 'Profile', 'active' => false],
    ],
    'showUserMenu' => true,
    'footerFull' => false,
]);
