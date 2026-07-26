<?php $__kayte->extend('layouts.app'); ?>

<?php $__kayte->startSection('content'); ?>
        <div class="text-center mb-10">
            <h1 class="text-white text-4xl font-bold mb-3">Ekron CCG</h1>
            <p class="text-white/80 text-lg max-w-2xl mx-auto">
                A hero, weapon, effect, ally, and villain card game. Build your deck,
                outmaneuver your opponent, and claim victory in Bathleron.
            </p>
        </div>

        <div class="card mb-8">
            <h2 class="text-primary text-xl mb-2">Where to Play</h2>
            <p class="text-gray-600">
                Ekron CCG is a native app (built with SDL2), not a browser game -
                there's no in-browser version. Pick your platform below once builds
                are published here.
            </p>
        </div>

        <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-6">
            <div class="card text-center">
                <div class="text-4xl mb-3">🖥️</div>
                <h3 class="text-primary font-semibold mb-1">macOS</h3>
                <p class="text-gray-400 text-sm mb-4">Apple Silicon &amp; Intel</p>
                <span class="inline-block bg-warning text-white text-xs font-bold px-3 py-1.5 rounded-md uppercase">Coming Soon</span>
            </div>

            <div class="card text-center">
                <div class="text-4xl mb-3">🪟</div>
                <h3 class="text-primary font-semibold mb-1">Windows</h3>
                <p class="text-gray-400 text-sm mb-4">x86_64 &amp; ARM64</p>
                <span class="inline-block bg-warning text-white text-xs font-bold px-3 py-1.5 rounded-md uppercase">Coming Soon</span>
            </div>

            <div class="card text-center">
                <div class="text-4xl mb-3">🐧</div>
                <h3 class="text-primary font-semibold mb-1">Linux</h3>
                <p class="text-gray-400 text-sm mb-4">ARM64</p>
                <span class="inline-block bg-warning text-white text-xs font-bold px-3 py-1.5 rounded-md uppercase">Coming Soon</span>
            </div>

            <div class="card text-center">
                <div class="text-4xl mb-3">📱</div>
                <h3 class="text-primary font-semibold mb-1">iOS</h3>
                <p class="text-gray-400 text-sm mb-4">iPhone &amp; iPad</p>
                <span class="inline-block bg-warning text-white text-xs font-bold px-3 py-1.5 rounded-md uppercase">Coming Soon</span>
            </div>
        </div>

        <div class="card mt-8 text-center">
            <p class="text-gray-600">
                Want to follow progress or try a dev build? Check the
                <a href="https://github.com/ringsce/engine" class="text-secondary font-semibold no-underline hover:underline">GitHub repository</a>.
            </p>
        </div>
<?php $__kayte->endSection(); ?>

<?php $__kayte->startSection('scripts'); ?>
    <script>
        document.addEventListener('DOMContentLoaded', function() {
            renderUserMenu();
        });
    </script>
<?php $__kayte->endSection(); ?>
