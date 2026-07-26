<?php
require_once __DIR__ . '/../vendor/autoload.php';

use App\Kayte\KayteEngine;

$kayte = new KayteEngine(__DIR__ . '/../views', __DIR__ . '/../cache/views');
echo $kayte->render('dashboard', [
    'title' => 'Dashboard',
    'navWrap' => true,
    'navLinks' => [
        ['href' => '/dashboard.php', 'label' => 'Dashboard', 'active' => true],
        ['href' => '/play.php', 'label' => 'Play', 'active' => false],
        ['href' => '/leaderboard.php', 'label' => 'Leaderboard', 'active' => false],
        ['href' => '/forums.php', 'label' => 'Forums', 'active' => false],
        ['href' => '/resources.php', 'label' => 'Resources', 'active' => false],
        ['href' => '/profile.php', 'label' => 'Profile', 'active' => false],
        ['href' => '/collection.php', 'label' => 'Collection', 'active' => false],
    ],
    'showUserMenu' => true,
    'footerFull' => true,
    'footerColumns' => [
        [
            'title' => 'About',
            'links' => [
                ['href' => '/about.php', 'label' => 'About Us'],
                ['href' => '/how-to-play.php', 'label' => 'How to Play'],
                ['href' => '/cards.php', 'label' => 'Card Database'],
                ['href' => '/news.php', 'label' => 'News & Updates'],
            ],
        ],
        [
            'title' => 'Community',
            'links' => [
                ['href' => '/forums.php', 'label' => 'Forums'],
                ['href' => '/resources.php', 'label' => 'Resources'],
                ['href' => '/tournaments.php', 'label' => 'Tournaments'],
                ['href' => '/discord.php', 'label' => 'Discord'],
                ['href' => '/stream.php', 'label' => 'Twitch'],
            ],
        ],
        [
            'title' => 'Support',
            'links' => [
                ['href' => '/faq.php', 'label' => 'FAQ'],
                ['href' => '/contact.php', 'label' => 'Contact'],
                ['href' => '/report-bug.php', 'label' => 'Report a Bug'],
                ['href' => '/feedback.php', 'label' => 'Feedback'],
            ],
        ],
        [
            'title' => 'Legal',
            'links' => [
                ['href' => '/terms.php', 'label' => 'Terms of Service'],
                ['href' => '/privacy.php', 'label' => 'Privacy Policy'],
                ['href' => '/cookies.php', 'label' => 'Cookie Policy'],
            ],
        ],
    ],
]);
