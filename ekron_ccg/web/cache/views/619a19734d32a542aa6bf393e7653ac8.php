<?php $__kayte->extend('layouts.app'); ?>

<?php $__kayte->startSection('content'); ?>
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
<?php $__kayte->endSection(); ?>

<?php $__kayte->startSection('scripts'); ?>
    <script>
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
<?php $__kayte->endSection(); ?>
