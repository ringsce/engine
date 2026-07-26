<?php
require_once __DIR__ . '/../vendor/autoload.php';

use App\Kayte\KayteEngine;

$kayte = new KayteEngine(__DIR__ . '/../views', __DIR__ . '/../cache/views');
echo $kayte->render('resource-category', [
    'title' => 'Resource Category',
    'navWrap' => false,
    'navLinks' => [
        ['href' => '/dashboard.php', 'label' => 'Dashboard', 'active' => false],
        ['href' => '/forums.php', 'label' => 'Forums', 'active' => false],
        ['href' => '/resources.php', 'label' => 'Resources', 'active' => true],
        ['href' => '/profile.php', 'label' => 'Profile', 'active' => false],
    ],
    'showUserMenu' => true,
    'footerFull' => false,
]);
