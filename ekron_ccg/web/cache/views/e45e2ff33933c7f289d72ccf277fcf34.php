<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Ekron Card Game - <?php echo htmlspecialchars($title, ENT_QUOTES, 'UTF-8'); ?></title>
    <link rel="stylesheet" href="/css/app.css">
</head>
<body class="min-h-screen flex flex-col font-sans bg-[linear-gradient(135deg,#1e3c72_0%,#2a5298_100%)]">
    <!-- Header -->
    <header class="sticky top-0 z-[1000] bg-black/30 backdrop-blur-md border-b border-white/10 shadow-md">
        <?php if ($navWrap): ?>
        <nav class="max-w-7xl mx-auto flex flex-col md:flex-row justify-between items-center gap-4 md:gap-0 px-8 py-4">
        <?php else: ?>
        <nav class="max-w-7xl mx-auto flex justify-between items-center px-8 py-4">
        <?php endif; ?>
            <a href="/" class="flex items-center gap-4 text-white no-underline text-2xl font-bold">
                <div class="w-10 h-10 rounded-lg flex items-center justify-center text-2xl bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)]">🎮</div>
                <span>Ekron Card Game</span>
            </a>

            <?php if ($navWrap): ?>
            <ul class="flex flex-col md:flex-row w-full md:w-auto gap-2 md:gap-8 list-none">
            <?php else: ?>
            <ul class="flex gap-8 list-none">
            <?php endif; ?>
                <?php foreach ($navLinks as $link): ?>
                <li><a href="<?php echo htmlspecialchars($link['href'], ENT_QUOTES, 'UTF-8'); ?>" class="<?php echo htmlspecialchars($link['active'] ? 'nav-link-active' : 'nav-link', ENT_QUOTES, 'UTF-8'); ?>"><?php echo htmlspecialchars($link['label'], ENT_QUOTES, 'UTF-8'); ?></a></li>
                <?php endforeach; ?>
            </ul>

            <?php if ($showUserMenu): ?>
            <div class="flex items-center gap-4" id="userMenuContainer"></div>
            <?php endif; ?>
        </nav>
    </header>

    <!-- Main Content -->
    <main class="flex-1 max-w-7xl w-full mx-auto my-8 px-8">
        <?php echo $__kayte->yieldSection('content'); ?>
    </main>

    <!-- Footer -->
    <?php if ($footerFull): ?>
    <footer class="mt-auto text-white bg-black/30 backdrop-blur-md border-t border-white/10 py-8">
        <div class="max-w-7xl mx-auto px-8 grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-8">
            <?php foreach ($footerColumns as $column): ?>
            <div>
                <h3 class="mb-4 text-lg"><?php echo htmlspecialchars($column['title'], ENT_QUOTES, 'UTF-8'); ?></h3>
                <ul class="list-none">
                    <?php foreach ($column['links'] as $link): ?>
                    <li><a href="<?php echo htmlspecialchars($link['href'], ENT_QUOTES, 'UTF-8'); ?>" class="block py-2 text-white/80 hover:text-white transition-colors duration-300"><?php echo htmlspecialchars($link['label'], ENT_QUOTES, 'UTF-8'); ?></a></li>
                    <?php endforeach; ?>
                </ul>
            </div>
            <?php endforeach; ?>
        </div>

        <div class="text-center mt-8 pt-8 border-t border-white/10 text-white/60">
            <p>&copy; 2024 Ekron Card Game. All rights reserved.</p>
            <p>Built with PHP 8.2 | Powered by passion for gaming 🎮</p>
        </div>
    </footer>
    <?php else: ?>
    <footer class="mt-auto text-center text-white bg-black/30 backdrop-blur-md border-t border-white/10 py-8">
        <p>&copy; 2024 Ekron Card Game. All rights reserved.</p>
    </footer>
    <?php endif; ?>

    <!-- Notification -->
    <div class="notification" id="notification"></div>

    <!-- JavaScript -->
    <script>
        const API_BASE = 'https://ekron-game.local/api';
        let authToken = localStorage.getItem('authToken');

        function decodeJwtPayload(token) {
            try {
                return JSON.parse(atob(token.split('.')[1]));
            } catch (e) {
                return null;
            }
        }

        function renderUserMenu() {
            const container = document.getElementById('userMenuContainer');
            if (!container) return;

            if (!authToken) {
                container.innerHTML = `<a href="/login.php?redirect=${encodeURIComponent(window.location.pathname + window.location.search)}" class="nav-link">Log In</a>`;
                return;
            }

            const payload = decodeJwtPayload(authToken);
            const initial = (payload && payload.email ? payload.email : 'U').substring(0, 1).toUpperCase();

            container.innerHTML = `
                <div class="relative">
                    <div class="w-10 h-10 rounded-full flex items-center justify-center text-white font-bold cursor-pointer transition-transform duration-300 hover:scale-110 bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)]" onclick="toggleUserMenu(event)">
                        <span id="userInitials">${initial}</span>
                    </div>
                    <div class="hidden absolute right-0 mt-2 w-44 bg-white rounded-lg shadow-2xl overflow-hidden z-50" id="userMenuDropdown">
                        <a href="/profile.php" class="block px-4 py-3 text-primary hover:bg-gray-50 no-underline text-sm">Preferences</a>
                        <button onclick="logout()" class="block w-full text-left px-4 py-3 text-accent hover:bg-gray-50 text-sm border-none bg-transparent cursor-pointer">Logout</button>
                    </div>
                </div>
            `;
        }

        function toggleUserMenu(event) {
            event.stopPropagation();
            const dropdown = document.getElementById('userMenuDropdown');
            if (dropdown) dropdown.classList.toggle('hidden');
        }

        function logout() {
            localStorage.removeItem('authToken');
            window.location.href = '/login.php';
        }

        document.addEventListener('click', function() {
            const dropdown = document.getElementById('userMenuDropdown');
            if (dropdown) dropdown.classList.add('hidden');
        });
    </script>
    <?php echo $__kayte->yieldSection('scripts'); ?>
</body>
</html>
