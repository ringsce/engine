unit WebTemplates;

{ ============================================================
  WebTemplates — built-in scaffolding templates
  ------------------------------------------------------------
  All templates expose a single function that returns a string.
  Placeholders use  {name}  syntax and are replaced by the
  TWebRunner before writing to disk.

  Placeholder keys used across templates
  ───────────────────────────────────────
  {title}       page / project title
  {name}        project / component name
  {entry}       JS entry point file
  {style}       CSS / SCSS file name
  {port}        dev server port
  {author}      package.json author
  {description} package.json description
  {version}     package.json version
  ============================================================ }

{$mode objfpc}{$H+}

interface

function TplHtmlPage(const Title, Entry, Style: string): string;
function TplHtmlSPA(const Title, Entry, Style: string): string;
function TplCssReset: string;
function TplCssMain(const Title: string): string;
function TplScssMain(const Title: string): string;
function TplJsModule(const Name: string): string;
function TplJsESM(const Name: string): string;
function TplJsExpress(const Port: string): string;
function TplJsReactApp(const Name: string): string;
function TplJsVueApp(const Name: string): string;
function TplPackageJson(const Name, Description,
                         Author, Version: string): string;
function TplPackageJsonReact(const Name, Author: string): string;
function TplPackageJsonVue(const Name, Author: string): string;
function TplPackageJsonExpress(const Name, Author: string): string;
function TplViteConfig(const Framework: string): string;
function TplWebpackConfig(const Entry, Output: string): string;
function TplEsbuildScript(const Entry, Output, Format: string): string;
function TplTsConfig: string;
function TplGitignoreWeb: string;
function TplReadme(const Name, Description: string): string;
function TplHtmxPage(const Title: string): string;
function TplAlpinePage(const Title: string): string;
function TplTailwindConfig: string;
function TplPostcssConfig: string;
function TplExpressRoute(const Name: string): string;
function TplReactComponent(const Name: string): string;
function TplVueComponent(const Name: string): string;
function TplWebComponent(const Name: string): string;

{ Apply placeholder substitution:  {key} → value }
function ApplyTpl(const Tpl: string;
                  const Keys, Values: array of string): string;

implementation

uses SysUtils;

function ApplyTpl(const Tpl: string;
                  const Keys, Values: array of string): string;
var I: Integer;
begin
  Result := Tpl;
  for I := Low(Keys) to High(Keys) do
    Result := StringReplace(Result, '{' + Keys[I] + '}',
                            Values[I], [rfReplaceAll]);
end;

{ ============================================================
  HTML
  ============================================================ }

function TplHtmlPage(const Title, Entry, Style: string): string;
begin
  Result :=
    '<!DOCTYPE html>' + LineEnding +
    '<html lang="en">' + LineEnding +
    '<head>' + LineEnding +
    '  <meta charset="UTF-8" />' + LineEnding +
    '  <meta name="viewport" content="width=device-width, initial-scale=1.0" />' + LineEnding +
    '  <title>' + Title + '</title>' + LineEnding +
    '  <link rel="stylesheet" href="' + Style + '" />' + LineEnding +
    '</head>' + LineEnding +
    '<body>' + LineEnding +
    '' + LineEnding +
    '  <header>' + LineEnding +
    '    <h1>' + Title + '</h1>' + LineEnding +
    '  </header>' + LineEnding +
    '' + LineEnding +
    '  <main id="app">' + LineEnding +
    '    <p>Welcome to ' + Title + '</p>' + LineEnding +
    '  </main>' + LineEnding +
    '' + LineEnding +
    '  <footer>' + LineEnding +
    '    <p>Built with CTM Web DSL</p>' + LineEnding +
    '  </footer>' + LineEnding +
    '' + LineEnding +
    '  <script type="module" src="' + Entry + '"></script>' + LineEnding +
    '</body>' + LineEnding +
    '</html>';
end;

function TplHtmlSPA(const Title, Entry, Style: string): string;
begin
  Result :=
    '<!DOCTYPE html>' + LineEnding +
    '<html lang="en">' + LineEnding +
    '<head>' + LineEnding +
    '  <meta charset="UTF-8" />' + LineEnding +
    '  <meta name="viewport" content="width=device-width, initial-scale=1.0" />' + LineEnding +
    '  <meta name="description" content="' + Title + ' — built with CTM" />' + LineEnding +
    '  <title>' + Title + '</title>' + LineEnding +
    '  <link rel="stylesheet" href="' + Style + '" />' + LineEnding +
    '</head>' + LineEnding +
    '<body>' + LineEnding +
    '  <noscript>JavaScript is required to run this application.</noscript>' + LineEnding +
    '  <div id="root"></div>' + LineEnding +
    '  <script type="module" src="' + Entry + '"></script>' + LineEnding +
    '</body>' + LineEnding +
    '</html>';
end;

{ ============================================================
  CSS / SCSS
  ============================================================ }

function TplCssReset: string;
begin
  Result :=
    '/* CTM Web DSL — CSS reset */' + LineEnding +
    '*,' + LineEnding +
    '*::before,' + LineEnding +
    '*::after {' + LineEnding +
    '  box-sizing: border-box;' + LineEnding +
    '  margin: 0;' + LineEnding +
    '  padding: 0;' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    ':root {' + LineEnding +
    '  --color-bg:      #0d1117;' + LineEnding +
    '  --color-surface: #161b22;' + LineEnding +
    '  --color-border:  #30363d;' + LineEnding +
    '  --color-text:    #e6edf3;' + LineEnding +
    '  --color-muted:   #8b949e;' + LineEnding +
    '  --color-accent:  #58a6ff;' + LineEnding +
    '  --color-success: #3fb950;' + LineEnding +
    '  --color-warn:    #d29922;' + LineEnding +
    '  --color-danger:  #f85149;' + LineEnding +
    '' + LineEnding +
    '  --font-sans: system-ui, -apple-system, BlinkMacSystemFont,' + LineEnding +
    '               "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif;' + LineEnding +
    '  --font-mono: "SF Mono", "Fira Code", "Cascadia Code",' + LineEnding +
    '               Consolas, monospace;' + LineEnding +
    '' + LineEnding +
    '  --radius-sm:  4px;' + LineEnding +
    '  --radius-md:  8px;' + LineEnding +
    '  --radius-lg: 16px;' + LineEnding +
    '' + LineEnding +
    '  --space-1:  4px;' + LineEnding +
    '  --space-2:  8px;' + LineEnding +
    '  --space-3: 12px;' + LineEnding +
    '  --space-4: 16px;' + LineEnding +
    '  --space-6: 24px;' + LineEnding +
    '  --space-8: 32px;' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    'html { font-size: 16px; scroll-behavior: smooth; }' + LineEnding +
    '' + LineEnding +
    'body {' + LineEnding +
    '  font-family:      var(--font-sans);' + LineEnding +
    '  background-color: var(--color-bg);' + LineEnding +
    '  color:            var(--color-text);' + LineEnding +
    '  line-height:      1.6;' + LineEnding +
    '  min-height:       100vh;' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    'a { color: var(--color-accent); text-decoration: none; }' + LineEnding +
    'a:hover { text-decoration: underline; }' + LineEnding +
    '' + LineEnding +
    'img, video, svg { max-width: 100%; display: block; }' + LineEnding +
    '' + LineEnding +
    'code, pre {' + LineEnding +
    '  font-family: var(--font-mono);' + LineEnding +
    '  background: var(--color-surface);' + LineEnding +
    '  border: 1px solid var(--color-border);' + LineEnding +
    '  border-radius: var(--radius-sm);' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    'button {' + LineEnding +
    '  cursor: pointer;' + LineEnding +
    '  font-family: inherit;' + LineEnding +
    '  padding: var(--space-2) var(--space-4);' + LineEnding +
    '  background: var(--color-accent);' + LineEnding +
    '  color: #fff;' + LineEnding +
    '  border: none;' + LineEnding +
    '  border-radius: var(--radius-sm);' + LineEnding +
    '  transition: opacity 0.15s;' + LineEnding +
    '}' + LineEnding +
    'button:hover { opacity: 0.85; }' + LineEnding +
    '' + LineEnding +
    'input, textarea, select {' + LineEnding +
    '  font-family: inherit;' + LineEnding +
    '  background: var(--color-surface);' + LineEnding +
    '  color: var(--color-text);' + LineEnding +
    '  border: 1px solid var(--color-border);' + LineEnding +
    '  border-radius: var(--radius-sm);' + LineEnding +
    '  padding: var(--space-2) var(--space-3);' + LineEnding +
    '}' + LineEnding +
    'input:focus, textarea:focus {' + LineEnding +
    '  outline: 2px solid var(--color-accent);' + LineEnding +
    '  outline-offset: 1px;' + LineEnding +
    '}' + LineEnding;
end;

function TplCssMain(const Title: string): string;
begin
  Result :=
    '/* ' + Title + ' — main styles */' + LineEnding +
    '@import "reset.css";' + LineEnding +
    '' + LineEnding +
    '.container {' + LineEnding +
    '  max-width: 1200px;' + LineEnding +
    '  margin: 0 auto;' + LineEnding +
    '  padding: 0 var(--space-4);' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    'header {' + LineEnding +
    '  background: var(--color-surface);' + LineEnding +
    '  border-bottom: 1px solid var(--color-border);' + LineEnding +
    '  padding: var(--space-4);' + LineEnding +
    '  display: flex;' + LineEnding +
    '  align-items: center;' + LineEnding +
    '  gap: var(--space-4);' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    'main { padding: var(--space-8) var(--space-4); }' + LineEnding +
    '' + LineEnding +
    'footer {' + LineEnding +
    '  border-top: 1px solid var(--color-border);' + LineEnding +
    '  padding: var(--space-4);' + LineEnding +
    '  text-align: center;' + LineEnding +
    '  color: var(--color-muted);' + LineEnding +
    '  font-size: 0.875rem;' + LineEnding +
    '}' + LineEnding;
end;

function TplScssMain(const Title: string): string;
begin
  Result :=
    '// ' + Title + ' — SCSS main' + LineEnding +
    '' + LineEnding +
    '// ── Variables ─────────────────────────────────────────' + LineEnding +
    '$color-bg:      #0d1117;' + LineEnding +
    '$color-surface: #161b22;' + LineEnding +
    '$color-border:  #30363d;' + LineEnding +
    '$color-text:    #e6edf3;' + LineEnding +
    '$color-muted:   #8b949e;' + LineEnding +
    '$color-accent:  #58a6ff;' + LineEnding +
    '' + LineEnding +
    '$font-sans: system-ui, sans-serif;' + LineEnding +
    '$font-mono: "Fira Code", monospace;' + LineEnding +
    '' + LineEnding +
    '$radius-sm:  4px;' + LineEnding +
    '$radius-md:  8px;' + LineEnding +
    '' + LineEnding +
    '// ── Mixins ────────────────────────────────────────────' + LineEnding +
    '@mixin flex-center {' + LineEnding +
    '  display: flex;' + LineEnding +
    '  align-items: center;' + LineEnding +
    '  justify-content: center;' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    '@mixin card {' + LineEnding +
    '  background: $color-surface;' + LineEnding +
    '  border: 1px solid $color-border;' + LineEnding +
    '  border-radius: $radius-md;' + LineEnding +
    '  padding: 1.5rem;' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    '@mixin respond-to($bp) {' + LineEnding +
    '  @if $bp == "sm"  { @media (min-width: 640px)  { @content; } }' + LineEnding +
    '  @if $bp == "md"  { @media (min-width: 768px)  { @content; } }' + LineEnding +
    '  @if $bp == "lg"  { @media (min-width: 1024px) { @content; } }' + LineEnding +
    '  @if $bp == "xl"  { @media (min-width: 1280px) { @content; } }' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    '// ── Reset ────────────────────────────────────────────' + LineEnding +
    '*,*::before,*::after { box-sizing: border-box; margin: 0; padding: 0; }' + LineEnding +
    '' + LineEnding +
    'body {' + LineEnding +
    '  font-family: $font-sans;' + LineEnding +
    '  background: $color-bg;' + LineEnding +
    '  color: $color-text;' + LineEnding +
    '  line-height: 1.6;' + LineEnding +
    '  min-height: 100vh;' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    '// ── Layout ───────────────────────────────────────────' + LineEnding +
    '.container {' + LineEnding +
    '  max-width: 1200px;' + LineEnding +
    '  margin: 0 auto;' + LineEnding +
    '  padding: 0 1rem;' + LineEnding +
    '' + LineEnding +
    '  @include respond-to("md") { padding: 0 2rem; }' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    'header {' + LineEnding +
    '  background: $color-surface;' + LineEnding +
    '  border-bottom: 1px solid $color-border;' + LineEnding +
    '  padding: 1rem;' + LineEnding +
    '  @include flex-center;' + LineEnding +
    '  justify-content: space-between;' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    'main { padding: 2rem 1rem; }' + LineEnding +
    '' + LineEnding +
    '.card { @include card; }' + LineEnding;
end;

{ ============================================================
  JavaScript / Node
  ============================================================ }

function TplJsModule(const Name: string): string;
begin
  Result :=
    '// ' + Name + '.js — CTM Web DSL module' + LineEnding +
    '"use strict";' + LineEnding +
    '' + LineEnding +
    '/**' + LineEnding +
    ' * @module ' + Name + LineEnding +
    ' */' + LineEnding +
    '' + LineEnding +
    '// ── State ────────────────────────────────────────────' + LineEnding +
    'const state = {' + LineEnding +
    '  count: 0,' + LineEnding +
    '};' + LineEnding +
    '' + LineEnding +
    '// ── DOM helpers ──────────────────────────────────────' + LineEnding +
    'const $ = (sel, ctx = document) => ctx.querySelector(sel);' + LineEnding +
    'const $$ = (sel, ctx = document) => [...ctx.querySelectorAll(sel)];' + LineEnding +
    '' + LineEnding +
    '// ── Event bus ────────────────────────────────────────' + LineEnding +
    'const events = new EventTarget();' + LineEnding +
    'const emit = (name, detail) => events.dispatchEvent(new CustomEvent(name, { detail }));' + LineEnding +
    'const on = (name, fn) => events.addEventListener(name, e => fn(e.detail));' + LineEnding +
    '' + LineEnding +
    '// ── API helper ───────────────────────────────────────' + LineEnding +
    'async function api(path, opts = {}) {' + LineEnding +
    '  const res = await fetch(path, {' + LineEnding +
    '    headers: { "Content-Type": "application/json", ...opts.headers },' + LineEnding +
    '    ...opts,' + LineEnding +
    '    body: opts.body ? JSON.stringify(opts.body) : undefined,' + LineEnding +
    '  });' + LineEnding +
    '  if (!res.ok) throw new Error(`HTTP ${res.status}: ${await res.text()}`);' + LineEnding +
    '  return res.json();' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    '// ── Router ───────────────────────────────────────────' + LineEnding +
    'function router() {' + LineEnding +
    '  const route = window.location.hash.slice(1) || "/";' + LineEnding +
    '  console.log("Route:", route);' + LineEnding +
    '}' + LineEnding +
    'window.addEventListener("hashchange", router);' + LineEnding +
    '' + LineEnding +
    '// ── Init ─────────────────────────────────────────────' + LineEnding +
    'document.addEventListener("DOMContentLoaded", () => {' + LineEnding +
    '  console.log("' + Name + ' ready");' + LineEnding +
    '  router();' + LineEnding +
    '});' + LineEnding;
end;

function TplJsESM(const Name: string): string;
begin
  Result :=
    '// ' + Name + ' — ES Module entry point' + LineEnding +
    '' + LineEnding +
    'import { createApp } from "./' + Name + '.js";' + LineEnding +
    '' + LineEnding +
    '// Feature detection' + LineEnding +
    'if (!("fetch" in window)) {' + LineEnding +
    '  console.error("Browser too old — fetch not supported");' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    '// Boot' + LineEnding +
    'createApp(document.getElementById("root"));' + LineEnding;
end;

function TplJsExpress(const Port: string): string;
begin
  Result :=
    '// server.js — Express.js server (CTM Web DSL)' + LineEnding +
    '"use strict";' + LineEnding +
    '' + LineEnding +
    'import express from "express";' + LineEnding +
    'import { fileURLToPath } from "url";' + LineEnding +
    'import { dirname, join } from "path";' + LineEnding +
    '' + LineEnding +
    'const __filename = fileURLToPath(import.meta.url);' + LineEnding +
    'const __dirname  = dirname(__filename);' + LineEnding +
    '' + LineEnding +
    'const app  = express();' + LineEnding +
    'const PORT = process.env.PORT || ' + Port + ';' + LineEnding +
    '' + LineEnding +
    '// Middleware' + LineEnding +
    'app.use(express.json());' + LineEnding +
    'app.use(express.static(join(__dirname, "public")));' + LineEnding +
    '' + LineEnding +
    '// Routes' + LineEnding +
    'app.get("/api/health", (_req, res) => {' + LineEnding +
    '  res.json({ status: "ok", timestamp: new Date().toISOString() });' + LineEnding +
    '});' + LineEnding +
    '' + LineEnding +
    'app.get("*", (_req, res) => {' + LineEnding +
    '  res.sendFile(join(__dirname, "public", "index.html"));' + LineEnding +
    '});' + LineEnding +
    '' + LineEnding +
    '// Start' + LineEnding +
    'app.listen(PORT, () => {' + LineEnding +
    '  console.log(`Server running  http://localhost:${PORT}`);' + LineEnding +
    '});' + LineEnding +
    '' + LineEnding +
    'export default app;' + LineEnding;
end;

function TplJsReactApp(const Name: string): string;
begin
  Result :=
    '// src/App.jsx — ' + Name + ' React root component' + LineEnding +
    'import { useState, useEffect } from "react";' + LineEnding +
    '' + LineEnding +
    'export default function App() {' + LineEnding +
    '  const [count, setCount] = useState(0);' + LineEnding +
    '' + LineEnding +
    '  useEffect(() => {' + LineEnding +
    '    document.title = `' + Name + ' — ${count}`;' + LineEnding +
    '  }, [count]);' + LineEnding +
    '' + LineEnding +
    '  return (' + LineEnding +
    '    <main className="container">' + LineEnding +
    '      <h1>' + Name + '</h1>' + LineEnding +
    '      <p>Count: {count}</p>' + LineEnding +
    '      <button onClick={() => setCount(c => c + 1)}>Increment</button>' + LineEnding +
    '    </main>' + LineEnding +
    '  );' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    '// src/main.jsx — entry point' + LineEnding +
    '// import { createRoot } from "react-dom/client";' + LineEnding +
    '// import App from "./App.jsx";' + LineEnding +
    '// createRoot(document.getElementById("root")).render(<App />);' + LineEnding;
end;

function TplJsVueApp(const Name: string): string;
begin
  Result :=
    '<!-- src/App.vue — ' + Name + ' root component -->' + LineEnding +
    '<template>' + LineEnding +
    '  <main class="container">' + LineEnding +
    '    <h1>{{ title }}</h1>' + LineEnding +
    '    <p>Count: {{ count }}</p>' + LineEnding +
    '    <button @click="count++">Increment</button>' + LineEnding +
    '  </main>' + LineEnding +
    '</template>' + LineEnding +
    '' + LineEnding +
    '<script setup>' + LineEnding +
    'import { ref } from "vue";' + LineEnding +
    'const title = "' + Name + '";' + LineEnding +
    'const count = ref(0);' + LineEnding +
    '</script>' + LineEnding +
    '' + LineEnding +
    '<style scoped>' + LineEnding +
    '.container { max-width: 800px; margin: 0 auto; padding: 2rem; }' + LineEnding +
    '</style>' + LineEnding;
end;

{ ============================================================
  package.json templates
  ============================================================ }

function TplPackageJson(const Name, Description, Author, Version: string): string;
begin
  Result :=
    '{' + LineEnding +
    '  "name": "' + Name + '",' + LineEnding +
    '  "version": "' + Version + '",' + LineEnding +
    '  "description": "' + Description + '",' + LineEnding +
    '  "author": "' + Author + '",' + LineEnding +
    '  "license": "MIT",' + LineEnding +
    '  "type": "module",' + LineEnding +
    '  "main": "src/index.js",' + LineEnding +
    '  "scripts": {' + LineEnding +
    '    "start":  "node src/index.js",' + LineEnding +
    '    "dev":    "node --watch src/index.js",' + LineEnding +
    '    "build":  "node build.js",' + LineEnding +
    '    "lint":   "eslint src/**/*.js",' + LineEnding +
    '    "test":   "node --test"' + LineEnding +
    '  },' + LineEnding +
    '  "devDependencies": {' + LineEnding +
    '    "esbuild": "^0.20.0"' + LineEnding +
    '  }' + LineEnding +
    '}' + LineEnding;
end;

function TplPackageJsonReact(const Name, Author: string): string;
begin
  Result :=
    '{' + LineEnding +
    '  "name": "' + Name + '",' + LineEnding +
    '  "version": "0.1.0",' + LineEnding +
    '  "author": "' + Author + '",' + LineEnding +
    '  "license": "MIT",' + LineEnding +
    '  "type": "module",' + LineEnding +
    '  "scripts": {' + LineEnding +
    '    "dev":    "vite",' + LineEnding +
    '    "build":  "vite build",' + LineEnding +
    '    "preview":"vite preview"' + LineEnding +
    '  },' + LineEnding +
    '  "dependencies": {' + LineEnding +
    '    "react":     "^18.3.0",' + LineEnding +
    '    "react-dom": "^18.3.0"' + LineEnding +
    '  },' + LineEnding +
    '  "devDependencies": {' + LineEnding +
    '    "@vitejs/plugin-react": "^4.3.0",' + LineEnding +
    '    "vite": "^5.4.0"' + LineEnding +
    '  }' + LineEnding +
    '}' + LineEnding;
end;

function TplPackageJsonVue(const Name, Author: string): string;
begin
  Result :=
    '{' + LineEnding +
    '  "name": "' + Name + '",' + LineEnding +
    '  "version": "0.1.0",' + LineEnding +
    '  "author": "' + Author + '",' + LineEnding +
    '  "license": "MIT",' + LineEnding +
    '  "type": "module",' + LineEnding +
    '  "scripts": {' + LineEnding +
    '    "dev":    "vite",' + LineEnding +
    '    "build":  "vite build",' + LineEnding +
    '    "preview":"vite preview"' + LineEnding +
    '  },' + LineEnding +
    '  "dependencies": {' + LineEnding +
    '    "vue": "^3.5.0"' + LineEnding +
    '  },' + LineEnding +
    '  "devDependencies": {' + LineEnding +
    '    "@vitejs/plugin-vue": "^5.1.0",' + LineEnding +
    '    "vite": "^5.4.0"' + LineEnding +
    '  }' + LineEnding +
    '}' + LineEnding;
end;

function TplPackageJsonExpress(const Name, Author: string): string;
begin
  Result :=
    '{' + LineEnding +
    '  "name": "' + Name + '",' + LineEnding +
    '  "version": "0.1.0",' + LineEnding +
    '  "author": "' + Author + '",' + LineEnding +
    '  "license": "MIT",' + LineEnding +
    '  "type": "module",' + LineEnding +
    '  "scripts": {' + LineEnding +
    '    "start": "node src/server.js",' + LineEnding +
    '    "dev":   "node --watch src/server.js"' + LineEnding +
    '  },' + LineEnding +
    '  "dependencies": {' + LineEnding +
    '    "express": "^4.19.0"' + LineEnding +
    '  },' + LineEnding +
    '  "devDependencies": {' + LineEnding +
    '    "nodemon": "^3.1.0"' + LineEnding +
    '  }' + LineEnding +
    '}' + LineEnding;
end;

{ ============================================================
  Build tooling configs
  ============================================================ }

function TplViteConfig(const Framework: string): string;
var Plugin: string;
begin
  if Framework = 'react' then
    Plugin := 'import react from "@vitejs/plugin-react";' + LineEnding +
              'export default defineConfig({ plugins: [react()] });'
  else if Framework = 'vue' then
    Plugin := 'import vue from "@vitejs/plugin-vue";' + LineEnding +
              'export default defineConfig({ plugins: [vue()] });'
  else
    Plugin := 'export default defineConfig({});';

  Result :=
    '// vite.config.js' + LineEnding +
    'import { defineConfig } from "vite";' + LineEnding +
    Plugin + LineEnding;
end;

function TplWebpackConfig(const Entry, Output: string): string;
begin
  Result :=
    '// webpack.config.cjs' + LineEnding +
    'const path = require("path");' + LineEnding +
    '' + LineEnding +
    'module.exports = {' + LineEnding +
    '  mode:  process.env.NODE_ENV || "development",' + LineEnding +
    '  entry: "./' + Entry + '",' + LineEnding +
    '  output: {' + LineEnding +
    '    path:     path.resolve(__dirname, "' + ExtractFileDir(Output) + '"),' + LineEnding +
    '    filename: "' + ExtractFileName(Output) + '",' + LineEnding +
    '  },' + LineEnding +
    '  resolve: { extensions: [".js", ".jsx", ".ts", ".tsx"] },' + LineEnding +
    '  module: {' + LineEnding +
    '    rules: [' + LineEnding +
    '      { test: /\\.jsx?$/, use: "babel-loader", exclude: /node_modules/ },' + LineEnding +
    '    ],' + LineEnding +
    '  },' + LineEnding +
    '};' + LineEnding;
end;

function TplEsbuildScript(const Entry, Output, Format: string): string;
begin
  Result :=
    '// build.js — esbuild bundler script (CTM Web DSL)' + LineEnding +
    'import esbuild from "esbuild";' + LineEnding +
    '' + LineEnding +
    'const isProd = process.env.NODE_ENV === "production";' + LineEnding +
    '' + LineEnding +
    'await esbuild.build({' + LineEnding +
    '  entryPoints: ["' + Entry + '"],' + LineEnding +
    '  outfile:     "' + Output + '",' + LineEnding +
    '  bundle:      true,' + LineEnding +
    '  minify:      isProd,' + LineEnding +
    '  sourcemap:   !isProd,' + LineEnding +
    '  format:      "' + Format + '",' + LineEnding +
    '  target:      ["es2020"],' + LineEnding +
    '  logLevel:    "info",' + LineEnding +
    '}).catch(() => process.exit(1));' + LineEnding;
end;

function TplTsConfig: string;
begin
  Result :=
    '{' + LineEnding +
    '  "compilerOptions": {' + LineEnding +
    '    "target":        "ES2020",' + LineEnding +
    '    "module":        "ESNext",' + LineEnding +
    '    "moduleResolution": "bundler",' + LineEnding +
    '    "lib":           ["ES2020", "DOM", "DOM.Iterable"],' + LineEnding +
    '    "strict":        true,' + LineEnding +
    '    "noEmit":        true,' + LineEnding +
    '    "jsx":           "react-jsx",' + LineEnding +
    '    "baseUrl":       ".",' + LineEnding +
    '    "paths":         { "@/*": ["src/*"] }' + LineEnding +
    '  },' + LineEnding +
    '  "include": ["src"],' + LineEnding +
    '  "exclude": ["node_modules", "dist"]' + LineEnding +
    '}' + LineEnding;
end;

function TplGitignoreWeb: string;
begin
  Result :=
    '# Dependencies' + LineEnding +
    'node_modules/' + LineEnding +
    '.pnpm-store/' + LineEnding +
    '' + LineEnding +
    '# Build output' + LineEnding +
    'dist/' + LineEnding +
    'build/' + LineEnding +
    '.next/' + LineEnding +
    '.nuxt/' + LineEnding +
    '' + LineEnding +
    '# Environment' + LineEnding +
    '.env' + LineEnding +
    '.env.local' + LineEnding +
    '.env.*.local' + LineEnding +
    '' + LineEnding +
    '# Cache' + LineEnding +
    '.cache/' + LineEnding +
    '.vite/' + LineEnding +
    '.eslintcache' + LineEnding +
    '' + LineEnding +
    '# OS' + LineEnding +
    '.DS_Store' + LineEnding +
    'Thumbs.db' + LineEnding;
end;

function TplReadme(const Name, Description: string): string;
begin
  Result :=
    '# ' + Name + LineEnding +
    '' + LineEnding +
    '> ' + Description + LineEnding +
    '' + LineEnding +
    'Built with **CTM Web DSL**.' + LineEnding +
    '' + LineEnding +
    '## Getting started' + LineEnding +
    '' + LineEnding +
    '```bash' + LineEnding +
    'npm install' + LineEnding +
    'npm run dev' + LineEnding +
    '```' + LineEnding +
    '' + LineEnding +
    '## Build' + LineEnding +
    '' + LineEnding +
    '```bash' + LineEnding +
    'npm run build' + LineEnding +
    '```' + LineEnding +
    '' + LineEnding +
    '## Project structure' + LineEnding +
    '' + LineEnding +
    '```' + LineEnding +
    '├── src/' + LineEnding +
    '│   ├── index.js    Main entry point' + LineEnding +
    '│   └── *.js        Modules' + LineEnding +
    '├── public/' + LineEnding +
    '│   ├── index.html  HTML shell' + LineEnding +
    '│   └── style.css   Stylesheet' + LineEnding +
    '├── dist/           Build output' + LineEnding +
    '└── package.json' + LineEnding +
    '```' + LineEnding;
end;

{ ============================================================
  Library-specific templates
  ============================================================ }

function TplHtmxPage(const Title: string): string;
begin
  Result :=
    '<!DOCTYPE html>' + LineEnding +
    '<html lang="en">' + LineEnding +
    '<head>' + LineEnding +
    '  <meta charset="UTF-8" />' + LineEnding +
    '  <meta name="viewport" content="width=device-width, initial-scale=1.0" />' + LineEnding +
    '  <title>' + Title + '</title>' + LineEnding +
    '  <script src="https://unpkg.com/htmx.org@2" defer></script>' + LineEnding +
    '  <link rel="stylesheet" href="style.css" />' + LineEnding +
    '</head>' + LineEnding +
    '<body>' + LineEnding +
    '  <h1>' + Title + '</h1>' + LineEnding +
    '' + LineEnding +
    '  <button hx-get="/api/hello" hx-target="#result" hx-swap="innerHTML">' + LineEnding +
    '    Say hello' + LineEnding +
    '  </button>' + LineEnding +
    '  <div id="result"></div>' + LineEnding +
    '</body>' + LineEnding +
    '</html>' + LineEnding;
end;

function TplAlpinePage(const Title: string): string;
begin
  Result :=
    '<!DOCTYPE html>' + LineEnding +
    '<html lang="en">' + LineEnding +
    '<head>' + LineEnding +
    '  <meta charset="UTF-8" />' + LineEnding +
    '  <title>' + Title + '</title>' + LineEnding +
    '  <script defer src="https://unpkg.com/alpinejs@3/dist/cdn.min.js"></script>' + LineEnding +
    '  <link rel="stylesheet" href="style.css" />' + LineEnding +
    '</head>' + LineEnding +
    '<body>' + LineEnding +
    '  <div x-data="{ count: 0, message: ''' + Title + ''' }">' + LineEnding +
    '    <h1 x-text="message"></h1>' + LineEnding +
    '    <p>Count: <span x-text="count"></span></p>' + LineEnding +
    '    <button @click="count++">+</button>' + LineEnding +
    '    <button @click="count--">−</button>' + LineEnding +
    '  </div>' + LineEnding +
    '</body>' + LineEnding +
    '</html>' + LineEnding;
end;

function TplTailwindConfig: string;
begin
  Result :=
    '// tailwind.config.js' + LineEnding +
    'export default {' + LineEnding +
    '  content: ["./src/**/*.{html,js,jsx,ts,tsx,vue}"],' + LineEnding +
    '  theme: {' + LineEnding +
    '    extend: {' + LineEnding +
    '      colors: {' + LineEnding +
    '        brand: { 50: "#eff6ff", 500: "#3b82f6", 900: "#1e3a5f" },' + LineEnding +
    '      },' + LineEnding +
    '    },' + LineEnding +
    '  },' + LineEnding +
    '  plugins: [],' + LineEnding +
    '};' + LineEnding;
end;

function TplPostcssConfig: string;
begin
  Result :=
    '// postcss.config.js' + LineEnding +
    'export default {' + LineEnding +
    '  plugins: {' + LineEnding +
    '    "@tailwindcss/postcss": {},' + LineEnding +
    '    autoprefixer: {},' + LineEnding +
    '  },' + LineEnding +
    '};' + LineEnding;
end;

function TplExpressRoute(const Name: string): string;
begin
  Result :=
    '// src/routes/' + Name + '.js — ' + Name + ' router' + LineEnding +
    'import { Router } from "express";' + LineEnding +
    '' + LineEnding +
    'const router = Router();' + LineEnding +
    '' + LineEnding +
    '// GET /' + Name + LineEnding +
    'router.get("/", async (req, res) => {' + LineEnding +
    '  try {' + LineEnding +
    '    res.json({ data: [], total: 0 });' + LineEnding +
    '  } catch (err) {' + LineEnding +
    '    res.status(500).json({ error: err.message });' + LineEnding +
    '  }' + LineEnding +
    '});' + LineEnding +
    '' + LineEnding +
    '// GET /' + Name + '/:id' + LineEnding +
    'router.get("/:id", async (req, res) => {' + LineEnding +
    '  const { id } = req.params;' + LineEnding +
    '  res.json({ id, resource: "' + Name + '" });' + LineEnding +
    '});' + LineEnding +
    '' + LineEnding +
    '// POST /' + Name + LineEnding +
    'router.post("/", async (req, res) => {' + LineEnding +
    '  const body = req.body;' + LineEnding +
    '  res.status(201).json({ created: body });' + LineEnding +
    '});' + LineEnding +
    '' + LineEnding +
    '// PUT /' + Name + '/:id' + LineEnding +
    'router.put("/:id", async (req, res) => {' + LineEnding +
    '  res.json({ updated: req.params.id });' + LineEnding +
    '});' + LineEnding +
    '' + LineEnding +
    '// DELETE /' + Name + '/:id' + LineEnding +
    'router.delete("/:id", async (req, res) => {' + LineEnding +
    '  res.json({ deleted: req.params.id });' + LineEnding +
    '});' + LineEnding +
    '' + LineEnding +
    'export default router;' + LineEnding;
end;

function TplReactComponent(const Name: string): string;
begin
  Result :=
    '// src/components/' + Name + '.jsx' + LineEnding +
    'import { useState } from "react";' + LineEnding +
    '' + LineEnding +
    '/**' + LineEnding +
    ' * @param {{ label: string, onClick?: () => void }} props' + LineEnding +
    ' */' + LineEnding +
    'export default function ' + Name + '({ label = "' + Name + '", onClick }) {' + LineEnding +
    '  const [active, setActive] = useState(false);' + LineEnding +
    '' + LineEnding +
    '  return (' + LineEnding +
    '    <div' + LineEnding +
    '      className={`component-' + LowerCase(Name) + ' ${active ? "active" : ""}`}' + LineEnding +
    '      onClick={() => { setActive(a => !a); onClick?.(); }}' + LineEnding +
    '    >' + LineEnding +
    '      <span>{label}</span>' + LineEnding +
    '    </div>' + LineEnding +
    '  );' + LineEnding +
    '}' + LineEnding;
end;

function TplVueComponent(const Name: string): string;
begin
  Result :=
    '<!-- src/components/' + Name + '.vue -->' + LineEnding +
    '<template>' + LineEnding +
    '  <div :class="[''component-' + LowerCase(Name) + ''', { active }]"' + LineEnding +
    '       @click="toggle">' + LineEnding +
    '    <slot>{{ label }}</slot>' + LineEnding +
    '  </div>' + LineEnding +
    '</template>' + LineEnding +
    '' + LineEnding +
    '<script setup>' + LineEnding +
    'import { ref, defineProps, defineEmits } from "vue";' + LineEnding +
    '' + LineEnding +
    'const props = defineProps({' + LineEnding +
    '  label: { type: String, default: "' + Name + '" },' + LineEnding +
    '});' + LineEnding +
    '' + LineEnding +
    'const emit  = defineEmits(["click"]);' + LineEnding +
    'const active = ref(false);' + LineEnding +
    '' + LineEnding +
    'function toggle() {' + LineEnding +
    '  active.value = !active.value;' + LineEnding +
    '  emit("click", active.value);' + LineEnding +
    '}' + LineEnding +
    '</script>' + LineEnding +
    '' + LineEnding +
    '<style scoped>' + LineEnding +
    '.component-' + LowerCase(Name) + ' { cursor: pointer; }' + LineEnding +
    '.component-' + LowerCase(Name) + '.active { opacity: 0.75; }' + LineEnding +
    '</style>' + LineEnding;
end;

function TplWebComponent(const Name: string): string;
var Tag: string;
begin
  Tag := LowerCase(Name) + '-element';
  Result :=
    '// src/components/' + Name + '.js — native Web Component' + LineEnding +
    '' + LineEnding +
    'const template = document.createElement("template");' + LineEnding +
    'template.innerHTML = `' + LineEnding +
    '  <style>' + LineEnding +
    '    :host { display: block; }' + LineEnding +
    '    .root { padding: 1rem; }' + LineEnding +
    '  </style>' + LineEnding +
    '  <div class="root">' + LineEnding +
    '    <slot></slot>' + LineEnding +
    '  </div>' + LineEnding +
    '`;' + LineEnding +
    '' + LineEnding +
    'class ' + Name + 'Element extends HTMLElement {' + LineEnding +
    '  static observedAttributes = ["label"];' + LineEnding +
    '' + LineEnding +
    '  constructor() {' + LineEnding +
    '    super();' + LineEnding +
    '    this.attachShadow({ mode: "open" });' + LineEnding +
    '    this.shadowRoot.appendChild(template.content.cloneNode(true));' + LineEnding +
    '  }' + LineEnding +
    '' + LineEnding +
    '  connectedCallback() {' + LineEnding +
    '    console.log("' + Tag + ' connected");' + LineEnding +
    '  }' + LineEnding +
    '' + LineEnding +
    '  attributeChangedCallback(name, _old, val) {' + LineEnding +
    '    if (name === "label") this.shadowRoot.querySelector(".root").textContent = val;' + LineEnding +
    '  }' + LineEnding +
    '}' + LineEnding +
    '' + LineEnding +
    'customElements.define("' + Tag + '", ' + Name + 'Element);' + LineEnding +
    'export default ' + Name + 'Element;' + LineEnding;
end;

end.
