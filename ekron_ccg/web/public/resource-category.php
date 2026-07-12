<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Ekron Card Game - Resource Category</title>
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
        <div class="text-white/80 mb-4"><a href="/resources.php" class="text-white font-semibold no-underline">&larr; Resources</a></div>

        <div class="flex justify-between items-center mb-6 flex-wrap gap-4">
            <div class="text-white text-3xl">
                <div id="categoryName">Loading...</div>
                <p class="text-white/70 text-base mt-1 font-normal" id="categoryDescription"></p>
            </div>
            <a class="btn btn-primary hidden" id="submitBtn">+ Submit Resource</a>
        </div>

        <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-6" id="resourceGrid">
            <div class="card !p-0 overflow-hidden">
                <div class="w-5 h-5 m-4 rounded-full border-4 border-gray-200 border-t-primary animate-spin"></div>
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
        const params = new URLSearchParams(window.location.search);
        const categoryId = params.get('id');

        document.addEventListener('DOMContentLoaded', function() {
            if (!categoryId) {
                window.location.href = '/resources.php';
                return;
            }
            renderUserMenu();
            const submitBtn = document.getElementById('submitBtn');
            submitBtn.classList.remove('hidden');
            submitBtn.classList.add('inline-block');
            if (authToken) {
                submitBtn.href = `/resource-submit.php?category=${categoryId}`;
            } else {
                submitBtn.href = '/login.php?redirect=' + encodeURIComponent(`/resource-submit.php?category=${categoryId}`);
            }
            loadResources();
        });

        async function loadResources() {
            try {
                const headers = authToken ? { 'Authorization': `Bearer ${authToken}` } : {};
                const response = await fetch(`${API_BASE}/resources/categories/${categoryId}/items`, { headers });
                const data = await response.json();

                if (data.success) {
                    document.getElementById('categoryName').textContent = data.category.name;
                    document.getElementById('categoryDescription').textContent = data.category.description || '';
                    displayResources(data.resources);
                } else {
                    showNotification(data.message || 'Category not found', 'error');
                }
            } catch (error) {
                console.error('Error loading resources:', error);
                showNotification('Network error', 'error');
            }
        }

        function displayResources(resources) {
            const grid = document.getElementById('resourceGrid');

            if (resources.length === 0) {
                grid.innerHTML = '<p class="text-white">No resources here yet. Be the first to submit one!</p>';
                return;
            }

            grid.innerHTML = resources.map(r => `
                <a class="card !p-0 overflow-hidden transition-all duration-300 hover:-translate-y-1 hover:shadow-2xl no-underline text-inherit" href="/resource.php?id=${r.id}">
                    ${r.image_path
                        ? `<img class="resource-thumb" src="/${r.image_path}" alt="${escapeHtml(r.title)}">`
                        : `<div class="resource-thumb">🃏</div>`}
                    <div class="p-4">
                        ${r.status !== 'approved' ? `<span class="badge badge-${r.status}">${r.status}</span>` : ''}
                        <h3 class="text-primary text-[1.05rem] mb-1">${escapeHtml(r.title)}</h3>
                        <p class="text-gray-400 text-sm">${escapeHtml(r.description || '')}</p>
                        <div class="flex gap-4 mt-2 text-gray-400 text-xs">
                            <span>by ${escapeHtml(r.username)}</span>
                            <span>&#10084; ${r.like_count}</span>
                            <span>${r.view_count} views</span>
                        </div>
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
