<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Ekron Card Game - Resources</title>
    <link rel="stylesheet" href="/css/app.css">
</head>
<body class="min-h-screen flex flex-col font-sans bg-[linear-gradient(135deg,#1e3c72_0%,#2a5298_100%)]">
    <header class="sticky top-0 z-[1000] bg-black/30 backdrop-blur-md border-b border-white/10 shadow-md">
        <nav class="max-w-7xl mx-auto flex justify-between items-center px-8 py-4">
            <a href="/" class="flex items-center gap-4 text-white no-underline text-2xl font-bold">
                <div class="w-10 h-10 rounded-lg flex items-center justify-center text-2xl bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)]">🎮</div>
                <span>Ekron Card Game</span>
            </a>
            <ul class="flex gap-8 list-none">
                <li><a href="/dashboard.php" class="nav-link">Dashboard</a></li>
                <li><a href="/forums.php" class="nav-link">Forums</a></li>
                <li><a href="/resources.php" class="nav-link-active">Resources</a></li>
                <li><a href="/profile.php" class="nav-link">Profile</a></li>
            </ul>
            <div class="flex items-center gap-4" id="userMenuContainer"></div>
        </nav>
    </header>

    <main class="flex-1 max-w-7xl w-full mx-auto my-8 px-8">
        <h1 class="text-white text-3xl mb-6">Resources</h1>
        <div class="flex flex-col gap-4" id="categoryList">
            <div class="card category-card">
                <div class="w-5 h-5 rounded-full border-4 border-white/30 border-t-white animate-spin"></div>
            </div>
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
            loadCategories();
        });

        async function loadCategories() {
            try {
                const response = await fetch(`${API_BASE}/resources/categories`);
                const data = await response.json();

                if (data.success) {
                    displayCategories(data.categories);
                } else {
                    showNotification('Failed to load resources', 'error');
                }
            } catch (error) {
                console.error('Error loading categories:', error);
                showNotification('Network error', 'error');
            }
        }

        function displayCategories(categories) {
            const list = document.getElementById('categoryList');

            if (categories.length === 0) {
                list.innerHTML = '<div class="card category-card"><p>No resource categories yet.</p></div>';
                return;
            }

            list.innerHTML = categories.map(cat => `
                <a class="card category-card" href="/resource-category.php?id=${cat.id}">
                    <div>
                        <h2 class="text-primary text-xl mb-1">${escapeHtml(cat.name)}</h2>
                        <p class="text-gray-600 text-[0.95rem]">${escapeHtml(cat.description || '')}</p>
                    </div>
                    <div class="text-center shrink-0">
                        <div class="text-xl font-bold text-primary">${cat.resource_count}</div>
                        <div class="text-xs text-gray-400 uppercase">Submissions</div>
                    </div>
                </a>
            `).join('');
        }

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

        function escapeHtml(str) {
            const div = document.createElement('div');
            div.textContent = str;
            return div.innerHTML;
        }

        function showNotification(message, type = 'info') {
            const notification = document.getElementById('notification');
            notification.textContent = message;
            notification.className = `notification show ${type}`;
            setTimeout(() => notification.classList.remove('show'), 3000);
        }
    </script>
</body>
</html>
