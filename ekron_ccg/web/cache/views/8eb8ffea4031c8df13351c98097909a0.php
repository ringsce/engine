<?php $__kayte->extend('layouts.app'); ?>

<?php $__kayte->startSection('content'); ?>
        <div class="card" id="loginCard">
            <h1 class="text-primary text-2xl mb-1 text-center">Welcome Back</h1>
            <p class="text-gray-500 text-center mb-6 text-sm">Log in to your Ekron Card Game account</p>

            <form id="loginForm" onsubmit="return false;">
                <label for="loginEmail" class="block font-semibold text-primary mb-1">Email</label>
                <input type="email" id="loginEmail" autocomplete="username" required
                       class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-5">

                <label for="loginPassword" class="block font-semibold text-primary mb-1">Password</label>
                <input type="password" id="loginPassword" autocomplete="current-password" required
                       class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-5">

                <div id="twoFactorField" class="hidden">
                    <label for="loginCode" class="block font-semibold text-primary mb-1">Verification Code</label>
                    <input type="text" id="loginCode" autocomplete="one-time-code" inputmode="numeric"
                           class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-1">
                    <p class="text-gray-500 text-xs mb-5">We emailed you a code - enter it here to finish logging in.</p>
                </div>

                <button class="btn btn-primary block w-full" onclick="submitLogin()">Log In</button>
            </form>

            <div class="text-center mt-5 text-gray-600 text-sm">
                Don't have an account? <a onclick="showRegister()" class="text-secondary font-semibold no-underline cursor-pointer hover:underline">Sign up</a>
            </div>
        </div>

        <div class="card hidden" id="registerCard">
            <h1 class="text-primary text-2xl mb-1 text-center">Create Account</h1>
            <p class="text-gray-500 text-center mb-6 text-sm">Join the Ekron Card Game community</p>

            <form id="registerForm" onsubmit="return false;">
                <label for="registerUsername" class="block font-semibold text-primary mb-1">Username</label>
                <input type="text" id="registerUsername" autocomplete="username" required
                       class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-5">

                <label for="registerEmail" class="block font-semibold text-primary mb-1">Email</label>
                <input type="email" id="registerEmail" autocomplete="email" required
                       class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-5">

                <label for="registerPassword" class="block font-semibold text-primary mb-1">Password</label>
                <input type="password" id="registerPassword" autocomplete="new-password" required
                       class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-5">

                <label for="registerPasswordConfirm" class="block font-semibold text-primary mb-1">Confirm Password</label>
                <input type="password" id="registerPasswordConfirm" autocomplete="new-password" required
                       class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-5">

                <button class="btn btn-primary block w-full" onclick="submitRegister()">Sign Up</button>
            </form>

            <div class="text-center mt-5 text-gray-600 text-sm">
                Already have an account? <a onclick="showLogin()" class="text-secondary font-semibold no-underline cursor-pointer hover:underline">Log in</a>
            </div>
        </div>
<?php $__kayte->endSection(); ?>

<?php $__kayte->startSection('scripts'); ?>
    <script>
        const params = new URLSearchParams(window.location.search);
        const redirectTo = params.get('redirect') || '/dashboard.php';

        document.addEventListener('DOMContentLoaded', function() {
            if (localStorage.getItem('authToken')) {
                window.location.href = redirectTo;
            }
        });

        function showRegister() {
            document.getElementById('loginCard').classList.add('hidden');
            document.getElementById('registerCard').classList.remove('hidden');
        }

        function showLogin() {
            document.getElementById('registerCard').classList.add('hidden');
            document.getElementById('loginCard').classList.remove('hidden');
        }

        async function submitLogin() {
            const email = document.getElementById('loginEmail').value.trim();
            const password = document.getElementById('loginPassword').value;
            const code = document.getElementById('loginCode').value.trim();

            if (!email || !password) {
                showNotification('Email and password are required', 'error');
                return;
            }

            try {
                const response = await fetch(`${API_BASE}/auth/login`, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ email, password, code })
                });
                const data = await response.json();

                if (data.success) {
                    localStorage.setItem('authToken', data.token);
                    window.location.href = redirectTo;
                } else if (data.requires2FA) {
                    document.getElementById('twoFactorField').classList.remove('hidden');
                    showNotification(data.message || 'Enter the verification code we emailed you', 'info');
                } else {
                    showNotification(data.message || 'Login failed', 'error');
                }
            } catch (error) {
                console.error('Error logging in:', error);
                showNotification('Network error', 'error');
            }
        }

        async function submitRegister() {
            const username = document.getElementById('registerUsername').value.trim();
            const email = document.getElementById('registerEmail').value.trim();
            const password = document.getElementById('registerPassword').value;
            const passwordConfirm = document.getElementById('registerPasswordConfirm').value;

            if (!username || !email || !password) {
                showNotification('All fields are required', 'error');
                return;
            }
            if (password !== passwordConfirm) {
                showNotification('Passwords do not match', 'error');
                return;
            }

            try {
                const response = await fetch(`${API_BASE}/auth/register`, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ username, email, password })
                });
                const data = await response.json();

                if (data.success) {
                    showNotification('Account created! Please log in.', 'success');
                    document.getElementById('loginEmail').value = email;
                    document.getElementById('loginPassword').value = '';
                    showLogin();
                } else {
                    showNotification(data.message || 'Registration failed', 'error');
                }
            } catch (error) {
                console.error('Error registering:', error);
                showNotification('Network error', 'error');
            }
        }

        function showNotification(message, type = 'info') {
            const notification = document.getElementById('notification');
            notification.textContent = message;
            notification.className = `notification show ${type}`;
            setTimeout(() => notification.classList.remove('show'), 4000);
        }
    </script>
<?php $__kayte->endSection(); ?>
