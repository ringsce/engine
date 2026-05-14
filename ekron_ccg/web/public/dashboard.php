<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Ekron Card Game - Dashboard</title>
    <style>
        * {
            margin: 0;
            padding: 0;
            box-sizing: border-box;
        }

        :root {
            --primary: #2c3e50;
            --secondary: #3498db;
            --accent: #e74c3c;
            --success: #27ae60;
            --warning: #f39c12;
            --dark: #1a1a2e;
            --light: #f8f9fa;
            --gradient: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
        }

        body {
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Oxygen, Ubuntu, sans-serif;
            background: linear-gradient(135deg, #1e3c72 0%, #2a5298 100%);
            min-height: 100vh;
            display: flex;
            flex-direction: column;
        }

        /* Header */
        header {
            background: rgba(0, 0, 0, 0.3);
            backdrop-filter: blur(10px);
            border-bottom: 1px solid rgba(255, 255, 255, 0.1);
            padding: 0;
            position: sticky;
            top: 0;
            z-index: 1000;
            box-shadow: 0 4px 6px rgba(0, 0, 0, 0.1);
        }

        nav {
            max-width: 1400px;
            margin: 0 auto;
            display: flex;
            justify-content: space-between;
            align-items: center;
            padding: 1rem 2rem;
        }

        .logo {
            display: flex;
            align-items: center;
            gap: 1rem;
            color: white;
            text-decoration: none;
            font-size: 1.5rem;
            font-weight: bold;
        }

        .logo-icon {
            width: 40px;
            height: 40px;
            background: var(--gradient);
            border-radius: 8px;
            display: flex;
            align-items: center;
            justify-content: center;
            font-size: 1.5rem;
        }

        .nav-links {
            display: flex;
            gap: 2rem;
            list-style: none;
        }

        .nav-links a {
            color: white;
            text-decoration: none;
            padding: 0.5rem 1rem;
            border-radius: 8px;
            transition: all 0.3s;
            font-weight: 500;
        }

        .nav-links a:hover {
            background: rgba(255, 255, 255, 0.1);
            transform: translateY(-2px);
        }

        .nav-links a.active {
            background: var(--gradient);
        }

        .user-menu {
            display: flex;
            align-items: center;
            gap: 1rem;
        }

        .user-avatar {
            width: 40px;
            height: 40px;
            border-radius: 50%;
            background: var(--gradient);
            display: flex;
            align-items: center;
            justify-content: center;
            color: white;
            font-weight: bold;
            cursor: pointer;
            transition: transform 0.3s;
        }

        .user-avatar:hover {
            transform: scale(1.1);
        }

        /* Main Content */
        main {
            flex: 1;
            max-width: 1400px;
            width: 100%;
            margin: 2rem auto;
            padding: 0 2rem;
        }

        .dashboard-grid {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(300px, 1fr));
            gap: 2rem;
            margin-bottom: 2rem;
        }

        .card {
            background: rgba(255, 255, 255, 0.95);
            border-radius: 16px;
            padding: 2rem;
            box-shadow: 0 8px 16px rgba(0, 0, 0, 0.2);
            transition: transform 0.3s, box-shadow 0.3s;
        }

        .card:hover {
            transform: translateY(-5px);
            box-shadow: 0 12px 24px rgba(0, 0, 0, 0.3);
        }

        .card h2 {
            color: var(--primary);
            margin-bottom: 1rem;
            font-size: 1.5rem;
        }

        .stat-value {
            font-size: 2.5rem;
            font-weight: bold;
            background: var(--gradient);
            -webkit-background-clip: text;
            -webkit-text-fill-color: transparent;
            background-clip: text;
        }

        .stat-label {
            color: #666;
            font-size: 0.9rem;
            margin-top: 0.5rem;
        }

        .btn {
            display: inline-block;
            padding: 0.75rem 1.5rem;
            border-radius: 8px;
            text-decoration: none;
            font-weight: 600;
            transition: all 0.3s;
            border: none;
            cursor: pointer;
            font-size: 1rem;
        }

        .btn-primary {
            background: var(--gradient);
            color: white;
        }

        .btn-primary:hover {
            transform: translateY(-2px);
            box-shadow: 0 6px 12px rgba(0, 0, 0, 0.2);
        }

        .btn-secondary {
            background: white;
            color: var(--primary);
            border: 2px solid var(--primary);
        }

        .btn-secondary:hover {
            background: var(--primary);
            color: white;
        }

        /* Leaderboard */
        .leaderboard-table {
            width: 100%;
            background: white;
            border-radius: 16px;
            overflow: hidden;
            box-shadow: 0 8px 16px rgba(0, 0, 0, 0.2);
        }

        .leaderboard-table table {
            width: 100%;
            border-collapse: collapse;
        }

        .leaderboard-table th {
            background: var(--gradient);
            color: white;
            padding: 1rem;
            text-align: left;
            font-weight: 600;
        }

        .leaderboard-table td {
            padding: 1rem;
            border-bottom: 1px solid #eee;
        }

        .leaderboard-table tr:hover {
            background: #f8f9fa;
        }

        .rank-badge {
            width: 30px;
            height: 30px;
            border-radius: 50%;
            display: inline-flex;
            align-items: center;
            justify-content: center;
            font-weight: bold;
            color: white;
        }

        .rank-1 { background: linear-gradient(135deg, #FFD700, #FFA500); }
        .rank-2 { background: linear-gradient(135deg, #C0C0C0, #808080); }
        .rank-3 { background: linear-gradient(135deg, #CD7F32, #8B4513); }
        .rank-other { background: var(--gradient); }

        /* Footer */
        footer {
            background: rgba(0, 0, 0, 0.3);
            backdrop-filter: blur(10px);
            border-top: 1px solid rgba(255, 255, 255, 0.1);
            color: white;
            padding: 2rem 0;
            margin-top: auto;
        }

        .footer-content {
            max-width: 1400px;
            margin: 0 auto;
            padding: 0 2rem;
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(250px, 1fr));
            gap: 2rem;
        }

        .footer-section h3 {
            margin-bottom: 1rem;
            font-size: 1.2rem;
        }

        .footer-section ul {
            list-style: none;
        }

        .footer-section a {
            color: rgba(255, 255, 255, 0.8);
            text-decoration: none;
            display: block;
            padding: 0.5rem 0;
            transition: color 0.3s;
        }

        .footer-section a:hover {
            color: white;
        }

        .footer-bottom {
            text-align: center;
            margin-top: 2rem;
            padding-top: 2rem;
            border-top: 1px solid rgba(255, 255, 255, 0.1);
            color: rgba(255, 255, 255, 0.6);
        }

        /* Responsive */
        @media (max-width: 768px) {
            nav {
                flex-direction: column;
                gap: 1rem;
            }

            .nav-links {
                flex-direction: column;
                width: 100%;
                gap: 0.5rem;
            }

            .dashboard-grid {
                grid-template-columns: 1fr;
            }
        }

        /* Loading Animation */
        .loading {
            display: inline-block;
            width: 20px;
            height: 20px;
            border: 3px solid rgba(255,255,255,.3);
            border-radius: 50%;
            border-top-color: white;
            animation: spin 1s ease-in-out infinite;
        }

        @keyframes spin {
            to { transform: rotate(360deg); }
        }

        /* Notification */
        .notification {
            position: fixed;
            top: 80px;
            right: 20px;
            background: white;
            padding: 1rem 1.5rem;
            border-radius: 8px;
            box-shadow: 0 4px 12px rgba(0,0,0,0.2);
            display: none;
            z-index: 2000;
        }

        .notification.show {
            display: block;
            animation: slideIn 0.3s ease;
        }

        @keyframes slideIn {
            from { transform: translateX(400px); }
            to { transform: translateX(0); }
        }
    </style>
</head>
<body>
    <!-- Header -->
    <header>
        <nav>
            <a href="/" class="logo">
                <div class="logo-icon">🎮</div>
                <span>Ekron Card Game</span>
            </a>
            
            <ul class="nav-links">
                <li><a href="/dashboard.php" class="active">Dashboard</a></li>
                <li><a href="/play.php">Play</a></li>
                <li><a href="/leaderboard.php">Leaderboard</a></li>
                <li><a href="/profile.php">Profile</a></li>
                <li><a href="/collection.php">Collection</a></li>
            </ul>
            
            <div class="user-menu">
                <div class="user-avatar" onclick="toggleUserMenu()">
                    <span id="userInitials">U</span>
                </div>
            </div>
        </nav>
    </header>

    <!-- Main Content -->
    <main>
        <!-- Stats Grid -->
        <div class="dashboard-grid">
            <div class="card">
                <h2>🏆 Your Rank</h2>
                <div class="stat-value" id="userRank">Loading...</div>
                <div class="stat-label">Global Ranking</div>
            </div>

            <div class="card">
                <h2>⚡ Level</h2>
                <div class="stat-value" id="userLevel">Loading...</div>
                <div class="stat-label"><span id="userXP">0</span> XP</div>
            </div>

            <div class="card">
                <h2>🎯 Win Rate</h2>
                <div class="stat-value" id="winRate">Loading...</div>
                <div class="stat-label"><span id="gamesWon">0</span>W - <span id="gamesLost">0</span>L</div>
            </div>

            <div class="card">
                <h2>🔥 Win Streak</h2>
                <div class="stat-value" id="winStreak">Loading...</div>
                <div class="stat-label">Best: <span id="bestStreak">0</span></div>
            </div>
        </div>

        <!-- Quick Actions -->
        <div class="card" style="margin-bottom: 2rem;">
            <h2>Quick Actions</h2>
            <div style="display: flex; gap: 1rem; margin-top: 1rem; flex-wrap: wrap;">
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
        <div class="leaderboard-table">
            <table>
                <thead>
                    <tr>
                        <th>Rank</th>
                        <th>Player</th>
                        <th>Level</th>
                        <th>XP</th>
                        <th>Win Rate</th>
                        <th>Streak</th>
                    </tr>
                </thead>
                <tbody id="leaderboardBody">
                    <tr>
                        <td colspan="6" style="text-align: center; padding: 2rem;">
                            <div class="loading"></div>
                        </td>
                    </tr>
                </tbody>
            </table>
        </div>
    </main>

    <!-- Footer -->
    <footer>
        <div class="footer-content">
            <div class="footer-section">
                <h3>About</h3>
                <ul>
                    <li><a href="/about.php">About Us</a></li>
                    <li><a href="/how-to-play.php">How to Play</a></li>
                    <li><a href="/cards.php">Card Database</a></li>
                    <li><a href="/news.php">News & Updates</a></li>
                </ul>
            </div>

            <div class="footer-section">
                <h3>Community</h3>
                <ul>
                    <li><a href="/forums.php">Forums</a></li>
                    <li><a href="/tournaments.php">Tournaments</a></li>
                    <li><a href="/discord.php">Discord</a></li>
                    <li><a href="/stream.php">Twitch</a></li>
                </ul>
            </div>

            <div class="footer-section">
                <h3>Support</h3>
                <ul>
                    <li><a href="/faq.php">FAQ</a></li>
                    <li><a href="/contact.php">Contact</a></li>
                    <li><a href="/report-bug.php">Report a Bug</a></li>
                    <li><a href="/feedback.php">Feedback</a></li>
                </ul>
            </div>

            <div class="footer-section">
                <h3>Legal</h3>
                <ul>
                    <li><a href="/terms.php">Terms of Service</a></li>
                    <li><a href="/privacy.php">Privacy Policy</a></li>
                    <li><a href="/cookies.php">Cookie Policy</a></li>
                </ul>
            </div>
        </div>

        <div class="footer-bottom">
            <p>&copy; 2024 Ekron Card Game. All rights reserved.</p>
            <p>Built with PHP 8.2 | Powered by passion for gaming 🎮</p>
        </div>
    </footer>

    <!-- Notification -->
    <div class="notification" id="notification"></div>

    <!-- JavaScript -->
    <script>
        const API_BASE = 'http://ekrongame.local/api';
        let authToken = localStorage.getItem('authToken');
        let currentUser = null;

        // Initialize
        document.addEventListener('DOMContentLoaded', function() {
            if (authToken) {
                loadUserData();
                loadLeaderboard();
            } else {
                window.location.href = '/login.php';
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
                row.innerHTML = `
                    <td>
                        <span class="rank-badge ${rankClass}">${rank}</span>
                    </td>
                    <td><strong>${entry.username}</strong></td>
                    <td>${entry.level}</td>
                    <td>${entry.score.toLocaleString()}</td>
                    <td>${((entry.games_won / (entry.games_won + entry.games_lost || 1)) * 100).toFixed(1)}%</td>
                    <td>🔥 ${entry.win_streak}</td>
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

        function toggleUserMenu() {
            // Implement dropdown menu
            showNotification('User menu coming soon!', 'info');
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
</body>
</html>