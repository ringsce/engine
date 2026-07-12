<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Ekron Card Game - Thread</title>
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

    <main class="flex-1 max-w-[1000px] w-full mx-auto my-8 px-8">
        <div class="text-white/80 mb-4"><a href="/forums.php" class="text-white font-semibold no-underline">&larr; Forums</a></div>

        <div class="flex justify-between items-start gap-4 mb-6 flex-wrap">
            <h1 class="text-white text-3xl" id="threadTitle">Loading...</h1>
            <div class="flex gap-2 shrink-0" id="threadActions"></div>
        </div>

        <div id="postList">
            <div class="card flex gap-6 mb-4"><div class="w-5 h-5 rounded-full border-4 border-gray-200 border-t-primary animate-spin"></div></div>
        </div>

        <div class="card mt-6 hidden" id="replyForm">
            <textarea id="replyBody" placeholder="Write a reply..." class="w-full min-h-[120px] p-3 border-2 border-gray-200 rounded-lg text-base resize-y mb-4"></textarea>
            <button class="btn btn-primary" onclick="submitReply()">Post Reply</button>
        </div>
        <div class="bg-white/90 rounded-xl px-6 py-4 mt-6 text-accent font-semibold hidden" id="lockedNotice">This thread is locked. No new replies can be posted.</div>
    </main>

    <footer class="mt-auto text-center text-white bg-black/30 backdrop-blur-md border-t border-white/10 py-8">
        <p>&copy; 2024 Ekron Card Game. All rights reserved.</p>
    </footer>

    <div class="notification" id="notification"></div>

    <script>
        const API_BASE = 'https://ekron-game.local/api';
        let authToken = localStorage.getItem('authToken');
        const params = new URLSearchParams(window.location.search);
        const threadId = params.get('id');
        let threadData = null;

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
            if (!threadId) {
                window.location.href = '/forums.php';
                return;
            }
            renderUserMenu();
            loadThread();
        });

        async function getCsrfToken() {
            const response = await fetch(`${API_BASE}/csrf/token`, {
                headers: { 'Authorization': `Bearer ${authToken}` }
            });
            const data = await response.json();
            return data.csrfToken;
        }

        async function loadThread() {
            try {
                const threadResponse = await fetch(`${API_BASE}/forum/threads/${threadId}`);
                const threadJson = await threadResponse.json();

                if (!threadJson.success) {
                    showNotification(threadJson.message || 'Thread not found', 'error');
                    return;
                }

                threadData = threadJson.thread;
                document.getElementById('threadTitle').innerHTML =
                    (threadData.isPinned ? '<span class="badge badge-pinned">Pinned</span>' : '') +
                    (threadData.isLocked ? '<span class="badge badge-locked">Locked</span>' : '') +
                    escapeHtml(threadData.title);

                renderThreadActions();

                const postsResponse = await fetch(`${API_BASE}/forum/threads/${threadId}/posts`);
                const postsJson = await postsResponse.json();

                if (postsJson.success) {
                    displayPosts(postsJson.posts);
                }

                const canReply = authToken && (!threadData.isLocked || isModerator);
                document.getElementById('replyForm').classList.toggle('hidden', !canReply);
                document.getElementById('lockedNotice').classList.toggle('hidden', !(threadData.isLocked && !isModerator));
            } catch (error) {
                console.error('Error loading thread:', error);
                showNotification('Network error', 'error');
            }
        }

        function renderThreadActions() {
            const actions = document.getElementById('threadActions');
            const isOwner = currentUser && threadData.userId === currentUser.userId;
            const modBtnClass = 'border border-white/50 bg-transparent text-white rounded-md px-4 py-2 cursor-pointer text-sm hover:bg-white/15';
            let html = '';

            if (isModerator) {
                html += `<button class="${modBtnClass}" onclick="modAction('pin')">${threadData.isPinned ? 'Unpin' : 'Pin'}</button>`;
                html += `<button class="${modBtnClass}" onclick="modAction('lock')">${threadData.isLocked ? 'Unlock' : 'Lock'}</button>`;
            }
            if (isOwner || isModerator) {
                html += `<button class="${modBtnClass}" onclick="deleteThread()">Delete Thread</button>`;
            }

            actions.innerHTML = html;
        }

        function displayPosts(posts) {
            const list = document.getElementById('postList');

            list.innerHTML = posts.map(p => `
                <div class="card flex flex-col sm:flex-row gap-6 mb-4" data-post-id="${p.id}">
                    <div class="shrink-0 w-full sm:w-[100px] flex sm:block items-center gap-3 text-left sm:text-center">
                        <div class="w-[60px] h-[60px] rounded-full flex items-center justify-center text-white font-bold text-xl mx-0 sm:mx-auto mb-0 sm:mb-2 bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)]">${escapeHtml(p.username.substring(0, 1).toUpperCase())}</div>
                        <strong class="block text-primary text-sm">${escapeHtml(p.username)}</strong>
                        <span class="block text-gray-400 text-xs">Level ${p.level}</span>
                    </div>
                    <div class="flex-1 min-w-0">
                        ${p.is_first_post ? '<span class="inline-block text-white text-xs font-bold px-2 py-0.5 rounded-md mb-2 bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)]">Original Post</span>' : ''}
                        <div class="text-gray-400 text-sm mb-2">${new Date(p.created_at).toLocaleString()}</div>
                        <div class="whitespace-pre-wrap text-gray-800 leading-relaxed mb-3">${escapeHtml(p.body)}</div>
                        <div class="flex gap-3">
                            <button class="like-btn" onclick="toggleLike(${p.id}, this)">&#10084; ${p.like_count}</button>
                            ${(!p.is_first_post && currentUser && (currentUser.userId === p.user_id || isModerator)) ?
                                `<button class="like-btn" onclick="deletePost(${p.id})">Delete</button>` : ''}
                        </div>
                    </div>
                </div>
            `).join('');
        }

        async function toggleLike(postId, btn) {
            if (!authToken) {
                window.location.href = '/login.php?redirect=' + encodeURIComponent(window.location.pathname + window.location.search);
                return;
            }
            try {
                const csrfToken = await getCsrfToken();
                const response = await fetch(`${API_BASE}/forum/posts/${postId}/like`, {
                    method: 'POST',
                    headers: { 'Authorization': `Bearer ${authToken}`, 'X-Csrf-Token': csrfToken }
                });
                const data = await response.json();

                if (data.success) {
                    btn.innerHTML = `&#10084; ${data.likeCount}`;
                    btn.classList.toggle('liked', data.liked);
                }
            } catch (error) {
                console.error('Error toggling like:', error);
            }
        }

        async function submitReply() {
            const body = document.getElementById('replyBody').value.trim();
            if (!body) {
                showNotification('Reply cannot be empty', 'error');
                return;
            }

            try {
                const csrfToken = await getCsrfToken();
                const response = await fetch(`${API_BASE}/forum/threads/${threadId}/posts`, {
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
                    document.getElementById('replyBody').value = '';
                    loadThread();
                } else {
                    showNotification(data.message || 'Failed to post reply', 'error');
                }
            } catch (error) {
                console.error('Error posting reply:', error);
                showNotification('Network error', 'error');
            }
        }

        async function deletePost(postId) {
            try {
                const csrfToken = await getCsrfToken();
                const response = await fetch(`${API_BASE}/forum/posts/${postId}`, {
                    method: 'DELETE',
                    headers: { 'Authorization': `Bearer ${authToken}`, 'X-Csrf-Token': csrfToken }
                });
                const data = await response.json();

                if (data.success) {
                    loadThread();
                } else {
                    showNotification(data.message || 'Failed to delete post', 'error');
                }
            } catch (error) {
                console.error('Error deleting post:', error);
            }
        }

        async function modAction(action) {
            try {
                const csrfToken = await getCsrfToken();
                const response = await fetch(`${API_BASE}/forum/threads/${threadId}/${action}`, {
                    method: 'POST',
                    headers: { 'Authorization': `Bearer ${authToken}`, 'X-Csrf-Token': csrfToken }
                });
                const data = await response.json();

                if (data.success) {
                    loadThread();
                } else {
                    showNotification(data.message || 'Action failed', 'error');
                }
            } catch (error) {
                console.error('Error performing mod action:', error);
            }
        }

        async function deleteThread() {
            try {
                const csrfToken = await getCsrfToken();
                const response = await fetch(`${API_BASE}/forum/threads/${threadId}`, {
                    method: 'DELETE',
                    headers: { 'Authorization': `Bearer ${authToken}`, 'X-Csrf-Token': csrfToken }
                });
                const data = await response.json();

                if (data.success) {
                    window.location.href = '/forums.php';
                } else {
                    showNotification(data.message || 'Failed to delete thread', 'error');
                }
            } catch (error) {
                console.error('Error deleting thread:', error);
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
