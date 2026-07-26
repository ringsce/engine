<?php $__kayte->extend('layouts.app'); ?>

<?php $__kayte->startSection('content'); ?>
        <div class="text-white/80 mb-4"><a href="/resources.php" class="text-white font-semibold no-underline">&larr; Resources</a></div>
        <h1 class="text-white text-3xl mb-6">Submit a Resource</h1>

        <div class="card">
            <label for="category" class="block font-semibold text-primary mb-1">Category</label>
            <select id="category" class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-5"></select>

            <label for="title" class="block font-semibold text-primary mb-1">Title</label>
            <input type="text" id="title" placeholder="e.g. Aggro Fire Deck" class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-5">

            <label for="description" class="block font-semibold text-primary mb-1">Short Description</label>
            <input type="text" id="description" placeholder="One-line summary" class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-5">

            <label for="bodyText" class="block font-semibold text-primary mb-1">Decklist / Write-up</label>
            <textarea id="bodyText" placeholder="e.g.&#10;2x Ember Sprite&#10;1x Flame Warden&#10;..." class="w-full min-h-[130px] p-3 border-2 border-gray-200 rounded-lg text-base resize-y mb-5"></textarea>

            <label for="image" class="block font-semibold text-primary mb-1">Preview Image (optional)</label>
            <input type="file" id="image" accept="image/jpeg,image/png,image/gif,image/webp" class="w-full p-3 border-2 border-gray-200 rounded-lg text-base mb-1">
            <p class="text-gray-400 text-xs mb-5">JPEG, PNG, GIF, or WebP, up to 5MB. Submissions are reviewed before appearing publicly.</p>

            <button class="btn btn-primary" onclick="submitResource()">Submit for Review</button>
        </div>
<?php $__kayte->endSection(); ?>

<?php $__kayte->startSection('scripts'); ?>
    <script>
        const params = new URLSearchParams(window.location.search);
        const preselectedCategory = params.get('category');

        document.addEventListener('DOMContentLoaded', function() {
            if (!authToken) {
                window.location.href = '/login.php?redirect=' + encodeURIComponent(window.location.pathname + window.location.search);
                return;
            }
            renderUserMenu();
            loadCategories();
        });

        async function loadCategories() {
            try {
                const response = await fetch(`${API_BASE}/resources/categories`);
                const data = await response.json();

                if (data.success) {
                    const select = document.getElementById('category');
                    select.innerHTML = data.categories.map(c =>
                        `<option value="${c.id}" ${String(c.id) === preselectedCategory ? 'selected' : ''}>${escapeHtml(c.name)}</option>`
                    ).join('');
                }
            } catch (error) {
                console.error('Error loading categories:', error);
                showNotification('Failed to load categories', 'error');
            }
        }

        async function getCsrfToken() {
            const response = await fetch(`${API_BASE}/csrf/token`, {
                headers: { 'Authorization': `Bearer ${authToken}` }
            });
            const data = await response.json();
            return data.csrfToken;
        }

        async function submitResource() {
            const categoryId = document.getElementById('category').value;
            const title = document.getElementById('title').value.trim();
            const description = document.getElementById('description').value.trim();
            const bodyText = document.getElementById('bodyText').value.trim();
            const imageFile = document.getElementById('image').files[0];

            if (!title) {
                showNotification('Title is required', 'error');
                return;
            }

            const formData = new FormData();
            formData.append('title', title);
            formData.append('description', description);
            formData.append('bodyText', bodyText);
            if (imageFile) {
                formData.append('image', imageFile);
            }

            try {
                const csrfToken = await getCsrfToken();
                // Note: no Content-Type header here - the browser sets the
                // multipart/form-data boundary itself when the body is a
                // FormData instance, and overriding it manually breaks parsing.
                const response = await fetch(`${API_BASE}/resources/categories/${categoryId}/items`, {
                    method: 'POST',
                    headers: {
                        'Authorization': `Bearer ${authToken}`,
                        'X-Csrf-Token': csrfToken
                    },
                    body: formData
                });
                const data = await response.json();

                if (data.success) {
                    window.location.href = `/resource.php?id=${data.resource.id}`;
                } else {
                    showNotification(data.message || 'Failed to submit resource', 'error');
                }
            } catch (error) {
                console.error('Error submitting resource:', error);
                showNotification('Network error', 'error');
            }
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
