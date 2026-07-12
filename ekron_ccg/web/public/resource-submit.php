<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Ekron Card Game - Submit Resource</title>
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

    <main class="flex-1 max-w-[700px] w-full mx-auto my-8 px-8">
        <div class="text-white/80 mb-4"><a href="/resources.php" class="text-white font-semibold no-underline">&larr; Resources</a></div>
        <h1 class="text-white text-3xl mb-6">Submit a Resource</h1>

        <div class="card">
            <label for="category" class="block font-semibold text-primary mb-1">Category</label>
            <select id="category" class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-5"></select>

            <label for="title" class="block font-semibold text-primary mb-1">Title</label>
            <input type="text" id="title" placeholder="e.g. Aggro Fire Deck" class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-5">

            <label for="description" class="block font-semibold text-primary mb-1">Short Description</label>
            <input type="text" id="description" placeholder="One-line summary" class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-5">

            <label for="bodyText" class="block font-semibold text-primary mb-1">Decklist / Write-up</label>
            <textarea id="bodyText" placeholder="e.g.&#10;2x Ember Sprite&#10;1x Flame Warden&#10;..." class="w-full min-h-[130px] p-3 border-2 border-gray-200 rounded-lg text-base resize-y mb-5"></textarea>

            <label for="image" class="block font-semibold text-primary mb-1">Preview Image (optional)</label>
            <input type="file" id="image" accept="image/jpeg,image/png,image/gif,image/webp" class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-1">
            <p class="text-gray-400 text-xs mb-5">JPEG, PNG, GIF, or WebP, up to 5MB. Submissions are reviewed before appearing publicly.</p>

            <button class="btn btn-primary" onclick="submitResource()">Submit for Review</button>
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
        const preselectedCategory = params.get('category');

        document.addEventListener('DOMContentLoaded', function() {
            if (!authToken) {
                window.location.href = '/login.php?redirect=' + encodeURIComponent(window.location.pathname + window.location.search);
                return;
            }
            renderUserMenu();
            loadCategories();
        });

        async function loadCategories() {
            try {
                const response = await fetch(`${API_BASE}/resources/categories`);
                const data = await response.json();

                if (data.success) {
                    const select = document.getElementById('category');
                    select.innerHTML = data.categories.map(c =>
                        `<option value="${c.id}" ${String(c.id) === preselectedCategory ? 'selected' : ''}>${escapeHtml(c.name)}</option>`
                    ).join('');
                }
            } catch (error) {
                console.error('Error loading categories:', error);
                showNotification('Failed to load categories', 'error');
            }
        }

        async function getCsrfToken() {
            const response = await fetch(`${API_BASE}/csrf/token`, {
                headers: { 'Authorization': `Bearer ${authToken}` }
            });
            const data = await response.json();
            return data.csrfToken;
        }

        async function submitResource() {
            const categoryId = document.getElementById('category').value;
            const title = document.getElementById('title').value.trim();
            const description = document.getElementById('description').value.trim();
            const bodyText = document.getElementById('bodyText').value.trim();
            const imageFile = document.getElementById('image').files[0];

            if (!title) {
                showNotification('Title is required', 'error');
                return;
            }

            const formData = new FormData();
            formData.append('title', title);
            formData.append('description', description);
            formData.append('bodyText', bodyText);
            if (imageFile) {
                formData.append('image', imageFile);
            }

            try {
                const csrfToken = await getCsrfToken();
                // Note: no Content-Type header here - the browser sets the
                // multipart/form-data boundary itself when the body is a
                // FormData instance, and overriding it manually breaks parsing.
                const response = await fetch(`${API_BASE}/resources/categories/${categoryId}/items`, {
                    method: 'POST',
                    headers: {
                        'Authorization': `Bearer ${authToken}`,
                        'X-Csrf-Token': csrfToken
                    },
                    body: formData
                });
                const data = await response.json();

                if (data.success) {
                    window.location.href = `/resource.php?id=${data.resource.id}`;
                } else {
                    showNotification(data.message || 'Failed to submit resource', 'error');
                }
            } catch (error) {
                console.error('Error submitting resource:', error);
                showNotification('Network error', 'error');
            }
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
