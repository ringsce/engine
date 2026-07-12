<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Ekron Card Game - Forum Category</title>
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
                <li><a href="/forums.php" class="nav-link-active">Forums</a></li>
                <li><a href="/resources.php" class="nav-link">Resources</a></li>
                <li><a href="/profile.php" class="nav-link">Profile</a></li>
            </ul>
            <div class="flex items-center gap-4" id="userMenuContainer"></div>
        </nav>
    </header>

    <main class="flex-1 max-w-7xl w-full mx-auto my-8 px-8">
        <div class="text-white/80 mb-4"><a href="/forums.php" class="text-white font-semibold no-underline">&larr; Forums</a></div>

        <div class="flex justify-between items-center mb-6 flex-wrap gap-4">
            <div class="text-white text-3xl">
                <div id="categoryName">Loading...</div>
                <p class="text-white/70 text-base mt-1 font-normal" id="categoryDescription"></p>
            </div>
            <button class="btn btn-primary hidden" id="newThreadBtn" onclick="toggleNewThreadForm()">+ New Thread</button>
        </div>

        <div class="card hidden" id="newThreadForm">
            <input type="text" id="threadTitle" placeholder="Thread title" class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-4">
            <textarea id="threadBody" placeholder="Write your post..." class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-4 min-h-[150px] resize-y"></textarea>
            <button class="btn btn-primary" onclick="submitNewThread()">Post Thread</button>
        </div>

        <div class="w-full bg-white rounded-2xl overflow-hidden shadow-xl" id="threadList">
            <div class="flex items-center gap-4 px-6 py-4"><div class="w-5 h-5 rounded-full border-4 border-gray-200 border-t-primary animate-spin"></div></div>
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

        function decodeJwtPayload(token) {
            try {
                return JSON.parse(atob(token.split('.')[1]));
            } catch (e) {
                return null;
            }
        }

        const currentUser = authToken ? decodeJwtPayload(authToken) : null;
        const isModerator = currentUser && ['moderator', 'admin'].includes(currentUser.role);

        document.addEventListener('DOMContentLoaded', function() {
            if (!categoryId) {
                window.location.href = '/forums.php';
                return;
            }
            renderUserMenu();
            if (authToken) {
                document.getElementById('newThreadBtn').classList.remove('hidden');
                document.getElementById('newThreadBtn').classList.add('inline-block');
            }
            loadThreads();
        });

        async function getCsrfToken() {
            const response = await fetch(`${API_BASE}/csrf/token`, {
                headers: { 'Authorization': `Bearer ${authToken}` }
            });
            const data = await response.json();
            return data.csrfToken;
        }

        async function loadThreads() {
            try {
                const response = await fetch(`${API_BASE}/forum/categories/${categoryId}/threads`);
                const data = await response.json();

                if (data.success) {
                    document.getElementById('categoryName').textContent = data.category.name;
                    document.getElementById('categoryDescription').textContent = data.category.description || '';
                    displayThreads(data.threads);
                } else {
                    showNotification(data.message || 'Category not found', 'error');
                }
            } catch (error) {
                console.error('Error loading threads:', error);
                showNotification('Network error', 'error');
            }
        }

        function displayThreads(threads) {
            const list = document.getElementById('threadList');

            if (threads.length === 0) {
                list.innerHTML = '<div class="px-6 py-4"><p>No threads yet. Be the first to post!</p></div>';
                return;
            }

            list.innerHTML = threads.map(t => `
                <div class="flex flex-wrap md:flex-nowrap items-center gap-4 px-6 py-4 border-b border-gray-100 last:border-b-0 hover:bg-gray-50">
                    <a class="flex-1 min-w-0 no-underline text-inherit" href="/forum-thread.php?id=${t.id}">
                        <h3 class="text-primary text-[1.05rem]">
                            ${t.is_pinned ? '<span class="badge badge-pinned">Pinned</span>' : ''}
                            ${t.is_locked ? '<span class="badge badge-locked">Locked</span>' : ''}
                            ${escapeHtml(t.title)}
                        </h3>
                        <p class="text-gray-400 text-sm">by ${escapeHtml(t.username)}${t.last_post_username ? ' &middot; last reply by ' + escapeHtml(t.last_post_username) : ''}</p>
                    </a>
                    <div class="flex gap-6 text-center shrink-0 w-full md:w-auto justify-around md:justify-start">
                        <div class="min-w-[60px]"><div class="font-bold text-primary">${t.reply_count}</div><div class="text-xs text-gray-400 uppercase">Replies</div></div>
                        <div class="min-w-[60px]"><div class="font-bold text-primary">${t.view_count}</div><div class="text-xs text-gray-400 uppercase">Views</div></div>
                    </div>
                    ${isModerator ? `
                        <div class="flex gap-2 shrink-0">
                            <button class="border border-gray-300 bg-white rounded-md px-2.5 py-1 cursor-pointer text-sm" onclick="togglePin(${t.id})">${t.is_pinned ? 'Unpin' : 'Pin'}</button>
                            <button class="border border-gray-300 bg-white rounded-md px-2.5 py-1 cursor-pointer text-sm" onclick="toggleLock(${t.id})">${t.is_locked ? 'Unlock' : 'Lock'}</button>
                        </div>
                    ` : ''}
                </div>
            `).join('');
        }

        function toggleNewThreadForm() {
            if (!authToken) {
                window.location.href = '/login.php?redirect=' + encodeURIComponent(window.location.pathname + window.location.search);
                return;
            }
            document.getElementById('newThreadForm').classList.toggle('hidden');
        }

        async function submitNewThread() {
            const title = document.getElementById('threadTitle').value.trim();
            const body = document.getElementById('threadBody').value.trim();

            if (!title || !body) {
                showNotification('Title and body are required', 'error');
                return;
            }

            try {
                const csrfToken = await getCsrfToken();
                const response = await fetch(`${API_BASE}/forum/categories/${categoryId}/threads`, {
                    method: 'POST',
                    headers: {
                        'Content-Type': 'application/json',
                        'Authorization': `Bearer ${authToken}`,
                        'X-Csrf-Token': csrfToken
                    },
                    body: JSON.stringify({ title, body })
                });
                const data = await response.json();

                if (data.success) {
                    window.location.href = `/forum-thread.php?id=${data.thread.id}`;
                } else {
                    showNotification(data.message || 'Failed to create thread', 'error');
                }
            } catch (error) {
                console.error('Error creating thread:', error);
                showNotification('Network error', 'error');
            }
        }

        async function togglePin(threadId) {
            await modAction(threadId, 'pin');
        }

        async function toggleLock(threadId) {
            await modAction(threadId, 'lock');
        }

        async function modAction(threadId, action) {
            try {
                const csrfToken = await getCsrfToken();
                const response = await fetch(`${API_BASE}/forum/threads/${threadId}/${action}`, {
                    method: 'POST',
                    headers: {
                        'Authorization': `Bearer ${authToken}`,
                        'X-Csrf-Token': csrfToken
                    }
                });
                const data = await response.json();

                if (data.success) {
                    loadThreads();
                } else {
                    showNotification(data.message || 'Action failed', 'error');
                }
            } catch (error) {
                console.error('Error performing mod action:', error);
                showNotification('Network error', 'error');
            }
        }

        function renderUserMenu() {
            const container = document.getElementById('userMenuContainer');
            if (!container) return;

            if (!authToken) {
                container.innerHTML = `<a href="/login.php?redirect=${encodeURIComponent(window.location.pathname + window.location.search)}" class="nav-link">Log In</a>`;
                return;
            }

            const initial = (currentUser && currentUser.email ? currentUser.email : 'U').substring(0, 1).toUpperCase();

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
