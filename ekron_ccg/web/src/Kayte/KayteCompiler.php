<?php
namespace App\Kayte;

/**
 * Compiles Kayte template source into plain PHP. Regex-based, single pass,
 * on purpose - this isn't trying to be a general-purpose parser, just
 * enough directives to DRY up web/public/*.php's shared header/nav/footer
 * and user-menu script (see web/views/layouts/app.kayte.php).
 *
 * Supported syntax:
 *   {{ $expr }}   escaped output (htmlspecialchars)
 *   {!! $expr !!} raw/unescaped output - the one construct that
 *                 reintroduces XSS risk if ever pointed at user-generated
 *                 content instead of server-controlled strings
 *   @if(...) / @elseif(...) / @else / @endif
 *   @foreach(...) / @endforeach
 *   @extends('layouts.app')
 *   @section('name') ... @endsection
 *   @yield('name')
 *   @include('partial')
 */
class KayteCompiler {
    public function compile(string $source): string {
        $php = $source;
        $php = $this->compileEscapedEcho($php);
        $php = $this->compileRawEcho($php);
        $php = $this->compileExtends($php);
        $php = $this->compileSections($php);
        $php = $this->compileYield($php);
        $php = $this->compileInclude($php);
        $php = $this->compileConditionals($php);
        $php = $this->compileLoops($php);

        return $php;
    }

    private function compileRawEcho(string $php): string {
        return preg_replace('/\{!!\s*(.+?)\s*!!\}/s', '<?php echo $1; ?>', $php);
    }

    private function compileEscapedEcho(string $php): string {
        return preg_replace(
            '/\{\{\s*(.+?)\s*\}\}/s',
            "<?php echo htmlspecialchars($1, ENT_QUOTES, 'UTF-8'); ?>",
            $php
        );
    }

    private function compileExtends(string $php): string {
        return preg_replace(
            '/@extends\(\s*[\'"](.+?)[\'"]\s*\)/',
            '<?php $__kayte->extend(\'$1\'); ?>',
            $php
        );
    }

    private function compileSections(string $php): string {
        $php = preg_replace(
            '/@section\(\s*[\'"](.+?)[\'"]\s*\)/',
            '<?php $__kayte->startSection(\'$1\'); ?>',
            $php
        );
        return preg_replace('/@endsection/', '<?php $__kayte->endSection(); ?>', $php);
    }

    private function compileYield(string $php): string {
        return preg_replace(
            '/@yield\(\s*[\'"](.+?)[\'"]\s*\)/',
            '<?php echo $__kayte->yieldSection(\'$1\'); ?>',
            $php
        );
    }

    private function compileInclude(string $php): string {
        return preg_replace(
            '/@include\(\s*[\'"](.+?)[\'"]\s*\)/',
            '<?php echo $__kayte->renderInclude(\'$1\', get_defined_vars()); ?>',
            $php
        );
    }

    /**
     * A "(...)" argument can itself contain parens - trivially from
     * nested calls, but also routinely from the fact that {{ }} echoes
     * are compiled to htmlspecialchars(...) calls *before* this runs (see
     * compile()), so e.g. `@if($x) {{ $y }} @endif` already has a
     * parenthesized function call sitting right next to the @if's own
     * parens by the time this regex sees it. A naive greedy `(.*)` up to
     * the last ")" on the line grabs straight through that and mangles
     * everything after - this recursive pattern matches balanced parens
     * instead, so it stops at the @if's actual matching close paren.
     */
    private const BALANCED_PARENS = '\((?:[^()]+|(?1))*\)';

    private function compileConditionals(string $php): string {
        $php = preg_replace('/@if\s*(' . self::BALANCED_PARENS . ')/', '<?php if $1: ?>', $php);
        $php = preg_replace('/@elseif\s*(' . self::BALANCED_PARENS . ')/', '<?php elseif $1: ?>', $php);
        $php = preg_replace('/@else(?!if)/', '<?php else: ?>', $php);
        return preg_replace('/@endif/', '<?php endif; ?>', $php);
    }

    private function compileLoops(string $php): string {
        $php = preg_replace('/@foreach\s*(' . self::BALANCED_PARENS . ')/', '<?php foreach $1: ?>', $php);
        return preg_replace('/@endforeach/', '<?php endforeach; ?>', $php);
    }
}
