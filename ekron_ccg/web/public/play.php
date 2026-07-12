<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Ekron Card Game - Play</title>
    <link rel="stylesheet" href="/css/app.css">
</head>
<body class="min-h-screen flex flex-col font-sans bg-[linear-gradient(135deg,#1e3c72_0%,#2a5298_100%)]">
    <header class="sticky top-0 z-[1000] bg-black/30 backdrop-blur-md border-b border-white/10 shadow-md">
        <nav class="max-w-7xl mx-auto flex flex-col md:flex-row justify-between items-center gap-4 md:gap-0 px-8 py-4">
            <a href="/" class="flex items-center gap-4 text-white no-underline text-2xl font-bold">
                <div class="w-10 h-10 rounded-lg flex items-center justify-center text-2xl bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)]">🎮</div>
                <span>Ekron Card Game</span>
            </a>

            <ul class="flex flex-col md:flex-row w-full md:w-auto gap-2 md:gap-8 list-none">
                <li><a href="/dashboard.php" class="nav-link">Dashboard</a></li>
                <li><a href="/play.php" class="nav-link-active">Play</a></li>
                <li><a href="/leaderboard.php" class="nav-link">Leaderboard</a></li>
                <li><a href="/forums.php" class="nav-link">Forums</a></li>
                <li><a href="/resources.php" class="nav-link">Resources</a></li>
                <li><a href="/profile.php" class="nav-link">Profile</a></li>
            </ul>

            <div class="flex items-center gap-4" id="userMenuContainer"></div>
        </nav>
    </header>

    <main class="flex-1 max-w-5xl w-full mx-auto my-8 px-8">
        <div class="text-center mb-10">
            <h1 class="text-white text-4xl font-bold mb-3">Ekron CCG</h1>
            <p class="text-white/80 text-lg max-w-2xl mx-auto">
                A hero, weapon, effect, ally, and villain card game. Build your deck,
                outmaneuver your opponent, and claim victory in Bathleron.
            </p>
        </div>

        <div class="card mb-8">
            <h2 class="text-primary text-xl mb-2">Where to Play</h2>
            <p class="text-gray-600">
                Ekron CCG is a native app (built with SDL2), not a browser game -
                there's no in-browser version. Pick your platform below once builds
                are published here.
            </p>
        </div>

        <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-6">
            <div class="card text-center">
                <div class="text-4xl mb-3">🖥️</div>
                <h3 class="text-primary font-semibold mb-1">macOS</h3>
                <p class="text-gray-400 text-sm mb-4">Apple Silicon &amp; Intel</p>
                <span class="inline-block bg-warning text-white text-xs font-bold px-3 py-1.5 rounded-md uppercase">Coming Soon</span>
            </div>

            <div class="card text-center">
                <div class="text-4xl mb-3">🪟</div>
                <h3 class="text-primary font-semibold mb-1">Windows</h3>
                <p class="text-gray-400 text-sm mb-4">x86_64 &amp; ARM64</p>
                <span class="inline-block bg-warning text-white text-xs font-bold px-3 py-1.5 rounded-md uppercase">Coming Soon</span>
            </div>

            <div class="card text-center">
                <div class="text-4xl mb-3">🐧</div>
                <h3 class="text-primary font-semibold mb-1">Linux</h3>
                <p class="text-gray-400 text-sm mb-4">ARM64</p>
                <span class="inline-block bg-warning text-white text-xs font-bold px-3 py-1.5 rounded-md uppercase">Coming Soon</span>
            </div>

            <div class="card text-center">
                <div class="text-4xl mb-3">📱</div>
                <h3 class="text-primary font-semibold mb-1">iOS</h3>
                <p class="text-gray-400 text-sm mb-4">iPhone &amp; iPad</p>
                <span class="inline-block bg-warning text-white text-xs font-bold px-3 py-1.5 rounded-md uppercase">Coming Soon</span>
            </div>
        </div>

        <div class="card mt-8 text-center">
            <p class="text-gray-600">
                Want to follow progress or try a dev build? Check the
                <a href="https://github.com/ringsce/engine" class="text-secondary font-semibold no-underline hover:underline">GitHub repository</a>.
            </p>
        </div>
    </main>

    <footer class="mt-auto text-center text-white bg-black/30 backdrop-blur-md border-t border-white/10 py-8">
        <p>&copy; 2024 Ekron Card Game. All rights reserved.</p>
    </footer>

    <div class="notification" id="notification"></div>

    <script>
        const API_BASE = 'https://ekron-game.local/api';
        let authToken = localStorage.getItem('authToken');

        document.addEventListener('DOMContentLoaded', function() {
            renderUserMenu();
        });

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
</body>
</html>
