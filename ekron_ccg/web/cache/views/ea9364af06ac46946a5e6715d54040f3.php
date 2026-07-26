<?php $__kayte->extend('layouts.app'); ?>

<?php $__kayte->startSection('content'); ?>
        <div class="text-white/80 mb-4"><a href="/resources.php" class="text-white font-semibold no-underline">&larr; Resources</a></div>

        <div class="flex justify-between items-center mb-6 flex-wrap gap-4">
            <div class="text-white text-3xl">
                <div id="categoryName">Loading...</div>
                <p class="text-white/70 text-base mt-1 font-normal" id="categoryDescription"></p>
            </div>
            <a class="btn btn-primary hidden" id="submitBtn">+ Submit Resource</a>
        </div>

        <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-6" id="resourceGrid">
            <div class="card !p-0 overflow-hidden">
                <div class="w-5 h-5 m-4 rounded-full border-4 border-gray-200 border-t-primary animate-spin"></div>
            </div>
        </div>
<?php $__kayte->endSection(); ?>

<?php $__kayte->startSection('scripts'); ?>
    <script>
        const params = new URLSearchParams(window.location.search);
        const categoryId = params.get('id');

        document.addEventListener('DOMContentLoaded', function() {
            if (!categoryId) {
                window.location.href = '/resources.php';
                return;
            }
            renderUserMenu();
            const submitBtn = document.getElementById('submitBtn');
            submitBtn.classList.remove('hidden');
            submitBtn.classList.add('inline-block');
            if (authToken) {
                submitBtn.href = `/resource-submit.php?category=${categoryId}`;
            } else {
                submitBtn.href = '/login.php?redirect=' + encodeURIComponent(`/resource-submit.php?category=${categoryId}`);
            }
            loadResources();
        });

        async function loadResources() {
            try {
                const headers = authToken ? { 'Authorization': `Bearer ${authToken}` } : {};
                const response = await fetch(`${API_BASE}/resources/categories/${categoryId}/items`, { headers });
                const data = await response.json();

                if (data.success) {
                    document.getElementById('categoryName').textContent = data.category.name;
                    document.getElementById('categoryDescription').textContent = data.category.description || '';
                    displayResources(data.resources);
                } else {
                    showNotification(data.message || 'Category not found', 'error');
                }
            } catch (error) {
                console.error('Error loading resources:', error);
                showNotification('Network error', 'error');
            }
        }

        function displayResources(resources) {
            const grid = document.getElementById('resourceGrid');

            if (resources.length === 0) {
                grid.innerHTML = '<p class="text-white">No resources here yet. Be the first to submit one!</p>';
                return;
            }

            grid.innerHTML = resources.map(r => `
                <a class="card !p-0 overflow-hidden transition-all duration-300 hover:-translate-y-1 hover:shadow-2xl no-underline text-inherit" href="/resource.php?id=${r.id}">
                    ${r.image_path
                        ? `<img class="resource-thumb" src="/${r.image_path}" alt="${escapeHtml(r.title)}">`
                        : `<div class="resource-thumb">🃏</div>`}
                    <div class="p-4">
                        ${r.status !== 'approved' ? `<span class="badge badge-${r.status}">${r.status}</span>` : ''}
                        <h3 class="text-primary text-[1.05rem] mb-1">${escapeHtml(r.title)}</h3>
                        <p class="text-gray-400 text-sm">${escapeHtml(r.description || '')}</p>
                        <div class="flex gap-4 mt-2 text-gray-400 text-xs">
                            <span>by ${escapeHtml(r.username)}</span>
                            <span>&#10084; ${r.like_count}</span>
                            <span>${r.view_count} views</span>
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
            setTimeout(() => notification.classList.remove('show'), 3000);
        }
    </script>
<?php $__kayte->endSection(); ?>
