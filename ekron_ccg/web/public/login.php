<?php
require_once __DIR__ . '/../vendor/autoload.php';

use App\Kayte\KayteEngine;

$kayte = new KayteEngine(__DIR__ . '/../views', __DIR__ . '/../cache/views');
echo $kayte->render('login', [
    'title' => 'Log In',
    'navWrap' => false,
    'navLinks' => [
        ['href' => '/forums.php', 'label' => 'Forums', 'active' => false],
        ['href' => '/resources.php', 'label' => 'Resources', 'active' => false],
    ],
    'showUserMenu' => false,
    'footerFull' => false,
]);
