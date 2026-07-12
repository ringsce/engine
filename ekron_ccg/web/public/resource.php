<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Ekron Card Game - Resource</title>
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

    <main class="flex-1 max-w-[900px] w-full mx-auto my-8 px-8">
        <div class="text-white/80 mb-4"><a href="/resources.php" class="text-white font-semibold no-underline">&larr; Resources</a></div>

        <div class="card" id="resourceCard">
            <div class="w-5 h-5 rounded-full border-4 border-gray-200 border-t-primary animate-spin"></div>
        </div>

        <div class="card">
            <h2 class="text-primary mb-4 text-xl">Comments</h2>
            <div id="commentForm" class="hidden">
                <textarea id="commentBody" placeholder="Add a comment..." class="w-full min-h-[90px] p-3 border-2 border-gray-200 rounded-lg text-base resize-y mb-4"></textarea>
                <button class="btn btn-primary" onclick="submitComment()">Post Comment</button>
            </div>
            <div id="commentList"></div>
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
        const resourceId = params.get('id');
        let resourceData = null;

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
            if (!resourceId) {
                window.location.href = '/resources.php';
                return;
            }
            renderUserMenu();
            if (authToken) {
                document.getElementById('commentForm').classList.remove('hidden');
            }
            loadResource();
            loadComments();
        });

        async function getCsrfToken() {
            const response = await fetch(`${API_BASE}/csrf/token`, {
                headers: { 'Authorization': `Bearer ${authToken}` }
            });
            const data = await response.json();
            return data.csrfToken;
        }

        async function loadResource() {
            try {
                const headers = authToken ? { 'Authorization': `Bearer ${authToken}` } : {};
                const response = await fetch(`${API_BASE}/resources/${resourceId}`, { headers });
                const data = await response.json();

                if (!data.success) {
                    showNotification(data.message || 'Resource not found', 'error');
                    return;
                }

                resourceData = data.resource;
                renderResource();
            } catch (error) {
                console.error('Error loading resource:', error);
                showNotification('Network error', 'error');
            }
        }

        function renderResource() {
            const r = resourceData;
            const isOwner = currentUser && r.userId === currentUser.userId;

            let actionsHtml = '<div class="flex gap-3 flex-wrap">';
            actionsHtml += `<button class="btn btn-primary" onclick="toggleLike()">&#10084; ${r.likeCount}</button>`;
            if (isModerator && r.status === 'pending') {
                actionsHtml += `<button class="btn btn-success" onclick="setStatus('approve')">Approve</button>`;
                actionsHtml += `<button class="btn btn-danger" onclick="setStatus('reject')">Reject</button>`;
            }
            if (isOwner || isModerator) {
                actionsHtml += `<button class="btn btn-danger" onclick="deleteResource()">Delete</button>`;
            }
            actionsHtml += '</div>';

            document.getElementById('resourceCard').innerHTML = `
                ${r.status !== 'approved' ? `<span class="badge badge-${r.status}">${r.status}</span>` : ''}
                ${r.imagePath ? `<img class="w-full max-h-[500px] object-contain rounded-xl mb-4 bg-gray-200" src="/${r.imagePath}" alt="${escapeHtml(r.title)}">` : ''}
                <h1 class="text-primary text-2xl mb-1">${escapeHtml(r.title)}</h1>
                <p class="flex gap-6 text-gray-400 text-sm mb-4"><span>${r.viewCount} views</span></p>
                ${r.description ? `<p class="text-gray-800 leading-relaxed mb-4">${escapeHtml(r.description)}</p>` : ''}
                ${r.bodyText ? `<div class="bg-gray-50 rounded-lg p-4 whitespace-pre-wrap font-mono text-gray-800 mb-4">${escapeHtml(r.bodyText)}</div>` : ''}
                ${actionsHtml}
            `;
        }

        async function toggleLike() {
            if (!authToken) {
                window.location.href = '/login.php?redirect=' + encodeURIComponent(window.location.pathname + window.location.search);
                return;
            }
            try {
                const csrfToken = await getCsrfToken();
                const response = await fetch(`${API_BASE}/resources/${resourceId}/like`, {
                    method: 'POST',
                    headers: { 'Authorization': `Bearer ${authToken}`, 'X-Csrf-Token': csrfToken }
                });
                const data = await response.json();

                if (data.success) {
                    resourceData.likeCount = data.likeCount;
                    renderResource();
                }
            } catch (error) {
                console.error('Error toggling like:', error);
            }
        }

        async function setStatus(action) {
            try {
                const csrfToken = await getCsrfToken();
                const response = await fetch(`${API_BASE}/resources/${resourceId}/${action}`, {
                    method: 'POST',
                    headers: { 'Authorization': `Bearer ${authToken}`, 'X-Csrf-Token': csrfToken }
                });
                const data = await response.json();

                if (data.success) {
                    resourceData = data.resource;
                    renderResource();
                    showNotification(`Resource ${data.resource.status}`, 'success');
                } else {
                    showNotification(data.message || 'Action failed', 'error');
                }
            } catch (error) {
                console.error('Error updating status:', error);
            }
        }

        async function deleteResource() {
            try {
                const csrfToken = await getCsrfToken();
                const response = await fetch(`${API_BASE}/resources/${resourceId}`, {
                    method: 'DELETE',
                    headers: { 'Authorization': `Bearer ${authToken}`, 'X-Csrf-Token': csrfToken }
                });
                const data = await response.json();

                if (data.success) {
                    window.location.href = '/resources.php';
                } else {
                    showNotification(data.message || 'Failed to delete resource', 'error');
                }
            } catch (error) {
                console.error('Error deleting resource:', error);
            }
        }

        async function loadComments() {
            try {
                const response = await fetch(`${API_BASE}/resources/${resourceId}/comments`);
                const data = await response.json();

                if (data.success) {
                    displayComments(data.comments);
                }
            } catch (error) {
                console.error('Error loading comments:', error);
            }
        }

        function displayComments(comments) {
            const list = document.getElementById('commentList');

            if (comments.length === 0) {
                list.innerHTML = '<p class="text-gray-400">No comments yet.</p>';
                return;
            }

            list.innerHTML = comments.map(c => `
                <div class="border-b border-gray-100 last:border-b-0 py-4">
                    <strong class="text-primary">${escapeHtml(c.username)}</strong>
                    <span class="text-gray-400 text-xs ml-2">${new Date(c.created_at).toLocaleString()}</span>
                    <p class="text-gray-800 mt-1 whitespace-pre-wrap">${escapeHtml(c.body)}</p>
                </div>
            `).join('');
        }

        async function submitComment() {
            const body = document.getElementById('commentBody').value.trim();
            if (!body) return;

            try {
                const csrfToken = await getCsrfToken();
                const response = await fetch(`${API_BASE}/resources/${resourceId}/comments`, {
                    method: 'POST',
                    headers: {
                        'Content-Type': 'application/json',
                        'Authorization': `Bearer ${authToken}`,
                        'X-Csrf-Token': csrfToken
                    },
                    body: JSON.stringify({ body })
                });
                const data = await response.json();

                if (data.success) {
                    document.getElementById('commentBody').value = '';
                    loadComments();
                } else {
                    showNotification(data.message || 'Failed to add comment', 'error');
                }
            } catch (error) {
                console.error('Error posting comment:', error);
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
