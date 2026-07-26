<?php $__kayte->extend('layouts.app'); ?>

<?php $__kayte->startSection('content'); ?>
        <h1 class="text-white text-3xl mb-6">Forums</h1>
        <div class="flex flex-col gap-4" id="categoryList">
            <div class="card category-card">
                <div><div class="w-5 h-5 rounded-full border-4 border-white/30 border-t-white animate-spin"></div></div>
            </div>
        </div>
<?php $__kayte->endSection(); ?>

<?php $__kayte->startSection('scripts'); ?>
    <script>
        document.addEventListener('DOMContentLoaded', function() {
            renderUserMenu();
            loadCategories();
        });

        async function loadCategories() {
            try {
                const response = await fetch(`${API_BASE}/forum/categories`);
                const data = await response.json();

                if (data.success) {
                    displayCategories(data.categories);
                } else {
                    showNotification('Failed to load forums', 'error');
                }
            } catch (error) {
                console.error('Error loading categories:', error);
                showNotification('Network error', 'error');
            }
        }

        function displayCategories(categories) {
            const list = document.getElementById('categoryList');

            if (categories.length === 0) {
                list.innerHTML = '<div class="card category-card"><p>No forum categories yet.</p></div>';
                return;
            }

            list.innerHTML = categories.map(cat => `
                <a class="card category-card" href="/forum-category.php?id=${cat.id}">
                    <div>
                        <h2 class="text-primary text-xl mb-1">${escapeHtml(cat.name)}</h2>
                        <p class="text-gray-600 text-[0.95rem]">${escapeHtml(cat.description || '')}</p>
                    </div>
                    <div class="flex gap-6 text-center shrink-0">
                        <div class="min-w-[70px]">
                            <div class="text-xl font-bold text-primary">${cat.thread_count}</div>
                            <div class="text-xs text-gray-400 uppercase">Threads</div>
                        </div>
                        <div class="min-w-[70px]">
                            <div class="text-xl font-bold text-primary">${cat.post_count}</div>
                            <div class="text-xs text-gray-400 uppercase">Posts</div>
                        </div>
                    </div>
                </a>
            `).join('');
        }

        function escapeHtml(str) {
            const div = document.createElement('div');
            div.textContent = str;
            return div.innerHTML;
        }

        function showNotification(message, type = 'info') {
            const notification = document.getElementById('notification');
            notification.textContent = message;
            notification.className = `notification show ${type}`;

            setTimeout(() => {
                notification.classList.remove('show');
            }, 3000);
        }
    </script>
<?php $__kayte->endSection(); ?>
