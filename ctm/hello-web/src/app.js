// hello-web.js — CTM Web DSL module
"use strict";

/**
 * @module hello-web
 */

// ── State ────────────────────────────────────────────
const state = {
  count: 0,
};

// ── DOM helpers ──────────────────────────────────────
const $ = (sel, ctx = document) => ctx.querySelector(sel);
const $$ = (sel, ctx = document) => [...ctx.querySelectorAll(sel)];

// ── Event bus ────────────────────────────────────────
const events = new EventTarget();
const emit = (name, detail) => events.dispatchEvent(new CustomEvent(name, { detail }));
const on = (name, fn) => events.addEventListener(name, e => fn(e.detail));

// ── API helper ───────────────────────────────────────
async function api(path, opts = {}) {
  const res = await fetch(path, {
    headers: { "Content-Type": "application/json", ...opts.headers },
    ...opts,
    body: opts.body ? JSON.stringify(opts.body) : undefined,
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}: ${await res.text()}`);
  return res.json();
}

// ── Router ───────────────────────────────────────────
function router() {
  const route = window.location.hash.slice(1) || "/";
  console.log("Route:", route);
}
window.addEventListener("hashchange", router);

// ── Init ─────────────────────────────────────────────
document.addEventListener("DOMContentLoaded", () => {
  console.log("hello-web ready");
  router();
});
