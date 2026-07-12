<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Ekron Card Game - Profile</title>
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
                <li><a href="/resources.php" class="nav-link">Resources</a></li>
                <li><a href="/profile.php" class="nav-link-active">Profile</a></li>
            </ul>
            <div class="flex items-center gap-4" id="userMenuContainer"></div>
        </nav>
    </header>

    <main class="flex-1 max-w-[900px] w-full mx-auto my-8 px-8">
        <div class="card mb-6 flex gap-6 items-center flex-wrap">
            <div class="w-[90px] h-[90px] rounded-full flex items-center justify-center text-white font-bold text-4xl shrink-0 bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)]" id="profileAvatarBox">?</div>
            <div class="flex-1 min-w-[200px]">
                <h1 class="text-primary text-3xl" id="profileDisplayName">Loading...</h1>
                <p class="text-gray-500 mt-1" id="profileUsername"></p>
                <div class="inline-block text-white text-xs font-bold px-2.5 py-1 rounded-md mt-2 bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)]" id="profileLevel"></div>
            </div>
        </div>

        <div class="grid grid-cols-2 md:grid-cols-4 gap-6 mb-6">
            <div class="card">
                <div class="text-3xl font-bold bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)] bg-clip-text text-transparent" id="statWinRate">-</div>
                <div class="text-gray-600 text-sm mt-1">Win Rate</div>
            </div>
            <div class="card">
                <div class="text-3xl font-bold bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)] bg-clip-text text-transparent" id="statRecord">-</div>
                <div class="text-gray-600 text-sm mt-1">Wins - Losses</div>
            </div>
            <div class="card">
                <div class="text-3xl font-bold bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)] bg-clip-text text-transparent" id="statStreak">-</div>
                <div class="text-gray-600 text-sm mt-1">Win Streak (Best: <span id="statBestStreak">0</span>)</div>
            </div>
            <div class="card">
                <div class="text-3xl font-bold bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)] bg-clip-text text-transparent" id="statCardsPlayed">-</div>
                <div class="text-gray-600 text-sm mt-1">Cards Played</div>
            </div>
        </div>

        <div class="card mb-6">
            <h2 class="text-primary mb-4 text-xl">Edit Profile</h2>
            <label for="displayNameInput" class="block font-semibold text-primary mb-1">Display Name</label>
            <input type="text" id="displayNameInput" class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-5">

            <label for="bioInput" class="block font-semibold text-primary mb-1">Bio</label>
            <textarea id="bioInput" placeholder="Tell the community about yourself..." class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-5 min-h-[100px] resize-y"></textarea>

            <label for="avatarInput" class="block font-semibold text-primary mb-1">Avatar Image URL</label>
            <input type="text" id="avatarInput" placeholder="https://example.com/my-avatar.png" class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-5">

            <button class="btn btn-primary" onclick="saveProfile()">Save Changes</button>
        </div>
    </main>

    <footer class="mt-auto text-center text-white bg-black/30 backdrop-blur-md border-t border-white/10 py-8">
        <p>&copy; 2024 Ekron Card Game. All rights reserved.</p>
    </footer>

    <div class="notification" id="notification"></div>

    <script>
        const API_BASE = 'https://ekron-game.local/api';
        let authToken = localStorage.getItem('authToken');
        let profileData = null;

        document.addEventListener('DOMContentLoaded', function() {
            if (!authToken) {
                window.location.href = '/login.php?redirect=' + encodeURIComponent(window.location.pathname);
                return;
            }
            renderUserMenu();
            loadProfile();
        });

        async function getCsrfToken() {
            const response = await fetch(`${API_BASE}/csrf/token`, {
                headers: { 'Authorization': `Bearer ${authToken}` }
            });
            const data = await response.json();
            return data.csrfToken;
        }

        async function loadProfile() {
            try {
                const response = await fetch(`${API_BASE}/profile/me`, {
                    headers: { 'Authorization': `Bearer ${authToken}` }
                });

                if (response.status === 401) {
                    localStorage.removeItem('authToken');
                    window.location.href = '/login.php';
                    return;
                }

                const data = await response.json();

                if (data.success) {
                    profileData = data.profile;
                    renderProfile();
                } else {
                    showNotification(data.message || 'Failed to load profile', 'error');
                }
            } catch (error) {
                console.error('Error loading profile:', error);
                showNotification('Network error', 'error');
            }
        }

        function renderProfile() {
            const p = profileData;

            document.getElementById('profileDisplayName').textContent = p.displayName || p.username;
            document.getElementById('profileUsername').textContent = '@' + p.username;
            document.getElementById('profileLevel').textContent = `Level ${p.level} · ${p.experiencePoints} XP`;

            const avatarBox = document.getElementById('profileAvatarBox');
            if (p.avatarUrl) {
                avatarBox.innerHTML = `<img src="${p.avatarUrl}" alt="${escapeHtml(p.username)}" class="w-full h-full rounded-full object-cover">`;
            } else {
                avatarBox.textContent = p.username.substring(0, 1).toUpperCase();
            }

            document.getElementById('statWinRate').textContent = p.winRate + '%';
            document.getElementById('statRecord').textContent = `${p.gamesWon}-${p.gamesLost}`;
            document.getElementById('statStreak').textContent = p.winStreak;
            document.getElementById('statBestStreak').textContent = p.bestWinStreak;
            document.getElementById('statCardsPlayed').textContent = p.totalCardsPlayed;

            document.getElementById('displayNameInput').value = p.displayName || '';
            document.getElementById('bioInput').value = p.bio || '';
            document.getElementById('avatarInput').value = p.avatarUrl || '';
        }

        async function saveProfile() {
            const displayName = document.getElementById('displayNameInput').value.trim();
            const bio = document.getElementById('bioInput').value.trim();
            const avatarUrl = document.getElementById('avatarInput').value.trim();

            try {
                const csrfToken = await getCsrfToken();

                const profileResponse = await fetch(`${API_BASE}/profile`, {
                    method: 'PUT',
                    headers: {
                        'Content-Type': 'application/json',
                        'Authorization': `Bearer ${authToken}`,
                        'X-Csrf-Token': csrfToken
                    },
                    body: JSON.stringify({ displayName, bio })
                });
                const profileResult = await profileResponse.json();

                if (!profileResult.success) {
                    showNotification(profileResult.message || 'Failed to update profile', 'error');
                    return;
                }

                if (avatarUrl !== (profileData.avatarUrl || '')) {
                    const avatarCsrfToken = await getCsrfToken();
                    await fetch(`${API_BASE}/profile/avatar`, {
                        method: 'POST',
                        headers: {
                            'Content-Type': 'application/json',
                            'Authorization': `Bearer ${authToken}`,
                            'X-Csrf-Token': avatarCsrfToken
                        },
                        body: JSON.stringify({ avatarUrl })
                    });
                }

                showNotification('Profile updated', 'success');
                loadProfile();
            } catch (error) {
                console.error('Error saving profile:', error);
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
