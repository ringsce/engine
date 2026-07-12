<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Ekron Card Game - Dashboard</title>
    <link rel="stylesheet" href="/css/app.css">
</head>
<body class="min-h-screen flex flex-col font-sans bg-[linear-gradient(135deg,#1e3c72_0%,#2a5298_100%)]">
    <!-- Header -->
    <header class="sticky top-0 z-[1000] bg-black/30 backdrop-blur-md border-b border-white/10 shadow-md">
        <nav class="max-w-7xl mx-auto flex flex-col md:flex-row justify-between items-center gap-4 md:gap-0 px-8 py-4">
            <a href="/" class="flex items-center gap-4 text-white no-underline text-2xl font-bold">
                <div class="w-10 h-10 rounded-lg flex items-center justify-center text-2xl bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)]">🎮</div>
                <span>Ekron Card Game</span>
            </a>

            <ul class="flex flex-col md:flex-row w-full md:w-auto gap-2 md:gap-8 list-none">
                <li><a href="/dashboard.php" class="nav-link-active">Dashboard</a></li>
                <li><a href="/play.php" class="nav-link">Play</a></li>
                <li><a href="/leaderboard.php" class="nav-link">Leaderboard</a></li>
                <li><a href="/forums.php" class="nav-link">Forums</a></li>
                <li><a href="/resources.php" class="nav-link">Resources</a></li>
                <li><a href="/profile.php" class="nav-link">Profile</a></li>
                <li><a href="/collection.php" class="nav-link">Collection</a></li>
            </ul>

            <div class="flex items-center gap-4" id="userMenuContainer"></div>
        </nav>
    </header>

    <!-- Main Content -->
    <main class="flex-1 max-w-7xl w-full mx-auto my-8 px-8">
        <!-- Stats Grid -->
        <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-8 mb-8">
            <div class="card hover:-translate-y-1 hover:shadow-2xl transition-all duration-300">
                <h2 class="text-primary mb-4 text-2xl">🏆 Your Rank</h2>
                <div class="text-4xl font-bold bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)] bg-clip-text text-transparent" id="userRank">Loading...</div>
                <div class="text-gray-600 text-sm mt-2">Global Ranking</div>
            </div>

            <div class="card hover:-translate-y-1 hover:shadow-2xl transition-all duration-300">
                <h2 class="text-primary mb-4 text-2xl">⚡ Level</h2>
                <div class="text-4xl font-bold bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)] bg-clip-text text-transparent" id="userLevel">Loading...</div>
                <div class="text-gray-600 text-sm mt-2"><span id="userXP">0</span> XP</div>
            </div>

            <div class="card hover:-translate-y-1 hover:shadow-2xl transition-all duration-300">
                <h2 class="text-primary mb-4 text-2xl">🎯 Win Rate</h2>
                <div class="text-4xl font-bold bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)] bg-clip-text text-transparent" id="winRate">Loading...</div>
                <div class="text-gray-600 text-sm mt-2"><span id="gamesWon">0</span>W - <span id="gamesLost">0</span>L</div>
            </div>

            <div class="card hover:-translate-y-1 hover:shadow-2xl transition-all duration-300">
                <h2 class="text-primary mb-4 text-2xl">🔥 Win Streak</h2>
                <div class="text-4xl font-bold bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)] bg-clip-text text-transparent" id="winStreak">Loading...</div>
                <div class="text-gray-600 text-sm mt-2">Best: <span id="bestStreak">0</span></div>
            </div>
        </div>

        <!-- Quick Actions -->
        <div class="card mb-8">
            <h2 class="text-primary mb-4 text-2xl">Quick Actions</h2>
            <div class="flex gap-4 mt-4 flex-wrap">
                <button class="btn btn-primary" onclick="startGame()">
                    🎮 Start New Game
                </button>
                <button class="btn btn-secondary" onclick="viewProfile()">
                    👤 View Profile
                </button>
                <button class="btn btn-secondary" onclick="viewLeaderboard()">
                    🏆 Leaderboard
                </button>
            </div>
        </div>

        <!-- Leaderboard Preview -->
        <div class="w-full bg-white rounded-2xl overflow-hidden shadow-xl">
            <table class="w-full border-collapse">
                <thead>
                    <tr>
                        <th class="bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)] text-white p-4 text-left font-semibold">Rank</th>
                        <th class="bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)] text-white p-4 text-left font-semibold">Player</th>
                        <th class="bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)] text-white p-4 text-left font-semibold">Level</th>
                        <th class="bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)] text-white p-4 text-left font-semibold">XP</th>
                        <th class="bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)] text-white p-4 text-left font-semibold">Win Rate</th>
                        <th class="bg-[linear-gradient(135deg,#667eea_0%,#764ba2_100%)] text-white p-4 text-left font-semibold">Streak</th>
                    </tr>
                </thead>
                <tbody id="leaderboardBody">
                    <tr>
                        <td colspan="6" class="text-center p-8">
                            <div class="inline-block w-5 h-5 rounded-full border-4 border-white/30 border-t-white animate-spin"></div>
                        </td>
                    </tr>
                </tbody>
            </table>
        </div>
    </main>

    <!-- Footer -->
    <footer class="mt-auto text-white bg-black/30 backdrop-blur-md border-t border-white/10 py-8">
        <div class="max-w-7xl mx-auto px-8 grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-8">
            <div>
                <h3 class="mb-4 text-lg">About</h3>
                <ul class="list-none">
                    <li><a href="/about.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">About Us</a></li>
                    <li><a href="/how-to-play.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">How to Play</a></li>
                    <li><a href="/cards.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">Card Database</a></li>
                    <li><a href="/news.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">News & Updates</a></li>
                </ul>
            </div>

            <div>
                <h3 class="mb-4 text-lg">Community</h3>
                <ul class="list-none">
                    <li><a href="/forums.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">Forums</a></li>
                    <li><a href="/resources.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">Resources</a></li>
                    <li><a href="/tournaments.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">Tournaments</a></li>
                    <li><a href="/discord.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">Discord</a></li>
                    <li><a href="/stream.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">Twitch</a></li>
                </ul>
            </div>

            <div>
                <h3 class="mb-4 text-lg">Support</h3>
                <ul class="list-none">
                    <li><a href="/faq.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">FAQ</a></li>
                    <li><a href="/contact.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">Contact</a></li>
                    <li><a href="/report-bug.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">Report a Bug</a></li>
                    <li><a href="/feedback.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">Feedback</a></li>
                </ul>
            </div>

            <div>
                <h3 class="mb-4 text-lg">Legal</h3>
                <ul class="list-none">
                    <li><a href="/terms.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">Terms of Service</a></li>
                    <li><a href="/privacy.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">Privacy Policy</a></li>
                    <li><a href="/cookies.php" class="block py-2 text-white/80 hover:text-white transition-colors duration-300">Cookie Policy</a></li>
                </ul>
            </div>
        </div>

        <div class="text-center mt-8 pt-8 border-t border-white/10 text-white/60">
            <p>&copy; 2024 Ekron Card Game. All rights reserved.</p>
            <p>Built with PHP 8.2 | Powered by passion for gaming 🎮</p>
        </div>
    </footer>

    <!-- Notification -->
    <div class="notification" id="notification"></div>

    <!-- JavaScript -->
    <script>
        const API_BASE = 'https://ekron-game.local/api';
        let authToken = localStorage.getItem('authToken');
        let currentUser = null;

        // Initialize
        document.addEventListener('DOMContentLoaded', function() {
            if (authToken) {
                renderUserMenu();
                loadUserData();
                loadLeaderboard();
            } else {
                window.location.href = '/login.php?redirect=' + encodeURIComponent(window.location.pathname + window.location.search);
            }
        });

        // Load user data
        async function loadUserData() {
            try {
                const response = await fetch(`${API_BASE}/profile/me`, {
                    headers: {
                        'Authorization': `Bearer ${authToken}`
                    }
                });

                if (response.ok) {
                    const data = await response.json();
                    currentUser = data.profile;
                    updateUserInterface(currentUser);
                } else {
                    showNotification('Failed to load user data', 'error');
                }
            } catch (error) {
                console.error('Error loading user data:', error);
                showNotification('Network error', 'error');
            }
        }

        // Update UI with user data
        function updateUserInterface(user) {
            document.getElementById('userInitials').textContent = user.username.substring(0, 1).toUpperCase();
            document.getElementById('userRank').textContent = '#' + (user.rank || '...');
            document.getElementById('userLevel').textContent = user.level;
            document.getElementById('userXP').textContent = user.experiencePoints;
            document.getElementById('winRate').textContent = user.winRate + '%';
            document.getElementById('gamesWon').textContent = user.gamesWon;
            document.getElementById('gamesLost').textContent = user.gamesLost;
            document.getElementById('winStreak').textContent = user.winStreak;
            document.getElementById('bestStreak').textContent = user.bestWinStreak;
        }

        // Load leaderboard
        async function loadLeaderboard() {
            try {
                const response = await fetch(`${API_BASE}/leaderboard/global?limit=10`);

                if (response.ok) {
                    const data = await response.json();
                    displayLeaderboard(data.leaderboard);
                }
            } catch (error) {
                console.error('Error loading leaderboard:', error);
            }
        }

        // Display leaderboard
        function displayLeaderboard(entries) {
            const tbody = document.getElementById('leaderboardBody');
            tbody.innerHTML = '';

            entries.forEach((entry, index) => {
                const rank = index + 1;
                const rankClass = rank <= 3 ? `rank-${rank}` : 'rank-other';

                const row = document.createElement('tr');
                row.className = 'border-b border-gray-100 hover:bg-gray-50 last:border-b-0';
                row.innerHTML = `
                    <td class="p-4">
                        <span class="rank-badge ${rankClass}">${rank}</span>
                    </td>
                    <td class="p-4"><strong>${entry.username}</strong></td>
                    <td class="p-4">${entry.level}</td>
                    <td class="p-4">${entry.score.toLocaleString()}</td>
                    <td class="p-4">${((entry.games_won / (entry.games_won + entry.games_lost || 1)) * 100).toFixed(1)}%</td>
                    <td class="p-4">🔥 ${entry.win_streak}</td>
                `;
                tbody.appendChild(row);
            });
        }

        // Actions
        function startGame() {
            window.location.href = '/play.php';
        }

        function viewProfile() {
            window.location.href = '/profile.php';
        }

        function viewLeaderboard() {
            window.location.href = '/leaderboard.php';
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

        // Notification system
        function showNotification(message, type = 'info') {
            const notification = document.getElementById('notification');
            notification.textContent = message;
            notification.className = `notification show ${type}`;

            setTimeout(() => {
                notification.classList.remove('show');
            }, 3000);
        }

        // Auto-refresh stats every 30 seconds
        setInterval(() => {
            if (authToken) {
                loadUserData();
                loadLeaderboard();
            }
        }, 30000);
    </script>
</body>
</html>
