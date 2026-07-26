<?php
namespace App\Kayte;

/**
 * Minimal Blade-style rendering engine: compiles .kayte.php templates
 * (via KayteCompiler) to plain PHP, caches the compiled output on disk,
 * and provides the @extends/@section/@yield/@include runtime the
 * compiled output calls into via $__kayte.
 */
class KayteEngine {
    private string $viewsPath;
    private string $cachePath;
    private KayteCompiler $compiler;

    /** @var array<string, string> section name => captured HTML */
    private array $sections = [];

    /** @var string[] stack of section names currently being captured */
    private array $sectionStack = [];

    private ?string $parentView = null;

    public function __construct(string $viewsPath, string $cachePath) {
        $this->viewsPath = rtrim($viewsPath, '/');
        $this->cachePath = rtrim($cachePath, '/');
        $this->compiler = new KayteCompiler();

        if (!is_dir($this->cachePath)) {
            mkdir($this->cachePath, 0755, true);
        }
    }

    /**
     * Renders $view with $data. If the view (or something it @extends)
     * sets a parent layout, the parent is what actually gets rendered and
     * returned - the child's own top-level output is only run for its
     * side effect of populating $this->sections via @section.
     */
    public function render(string $view, array $data = []): string {
        $this->sections = [];
        $this->sectionStack = [];
        $this->parentView = null;

        $childOutput = $this->renderView($view, $data);

        if ($this->parentView !== null) {
            $parentView = $this->parentView;
            $this->parentView = null; // layouts don't extend anything themselves
            return $this->renderView($parentView, $data);
        }

        return $childOutput;
    }

    /** Renders a view with no @extends handling - used for @include. */
    public function renderInclude(string $view, array $data): string {
        return $this->renderView($view, $data);
    }

    private function renderView(string $view, array $data): string {
        $compiledPath = $this->compileIfStale($view);

        $__kayte = $this;
        extract($data, EXTR_SKIP);

        ob_start();
        include $compiledPath;
        return ob_get_clean();
    }

    private function compileIfStale(string $view): string {
        $sourcePath = $this->viewsPath . '/' . str_replace('.', '/', $view) . '.kayte.php';

        if (!is_file($sourcePath)) {
            throw new \RuntimeException("Kayte view not found: {$view} ({$sourcePath})");
        }

        $compiledPath = $this->cachePath . '/' . md5($sourcePath) . '.php';

        if (!is_file($compiledPath) || filemtime($sourcePath) > filemtime($compiledPath)) {
            $compiled = $this->compiler->compile(file_get_contents($sourcePath));
            file_put_contents($compiledPath, $compiled, LOCK_EX);
        }

        return $compiledPath;
    }

    public function extend(string $view): void {
        $this->parentView = $view;
    }

    public function startSection(string $name): void {
        $this->sectionStack[] = $name;
        ob_start();
    }

    public function endSection(): void {
        $name = array_pop($this->sectionStack);
        $this->sections[$name] = ob_get_clean();
    }

    public function yieldSection(string $name, string $default = ''): string {
        return $this->sections[$name] ?? $default;
    }
}
