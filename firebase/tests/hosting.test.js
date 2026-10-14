// firebase.json's Hosting headers for the live follow page: the strict security headers on
// everything, HTML always revalidated, and short caching for the scripts and styles (their names
// aren't fingerprinted, so a long or `immutable` cache would keep old code after a deploy).
// Plain Node; globs are matched with minimatch, close to what Hosting does.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { createRequire } from 'node:module';

// minimatch comes with firebase-tools (pinned); v3 exports the function, later versions a named one.
const mm = createRequire(import.meta.url)('minimatch');
const minimatch = mm.minimatch ?? mm;

const here = dirname(fileURLToPath(import.meta.url));
const config = JSON.parse(readFileSync(join(here, '..', 'firebase.json'), 'utf8'));
const rules = config.hosting.headers;
const files = readdirSync(join(here, '..', 'hosting')).map((f) => `/${f}`);
const paths = ['/', ...files];

/** The headers Hosting would send for `path`, as a list of [key, value, source]. */
function headersFor(path) {
  return rules.filter((r) => minimatch(path, r.source)).flatMap((r) => r.headers.map((h) => [h.key, h.value, r.source]));
}

function cacheControl(path) {
  return headersFor(path).filter(([k]) => k === 'Cache-Control');
}

test('every path gets the security headers, with the strict CSP', () => {
  for (const path of paths) {
    const keys = new Map(headersFor(path).map(([k, v]) => [k, v]));
    for (const k of ['Content-Security-Policy', 'Referrer-Policy', 'X-Robots-Tag', 'X-Content-Type-Options', 'Permissions-Policy']) {
      assert.ok(keys.has(k), `${path} is missing ${k}`);
    }
    const csp = keys.get('Content-Security-Policy');
    assert.match(csp, /default-src 'self'/);
    assert.match(csp, /script-src 'self' https:\/\/www\.gstatic\.com;/);
    assert.match(csp, /frame-ancestors 'none'/);
    assert.doesNotMatch(csp, /unsafe-inline|unsafe-eval/);
    assert.equal(keys.get('Referrer-Policy'), 'no-referrer');
  }
});

test('each path has exactly one Cache-Control (no overlapping rules to guess between)', () => {
  for (const path of paths) {
    assert.equal(cacheControl(path).length, 1, `${path}: ${JSON.stringify(cacheControl(path))}`);
  }
});

test('the page itself is always revalidated, so a deploy shows up at once', () => {
  for (const path of paths.filter((p) => p === '/' || p.endsWith('.html'))) {
    assert.equal(cacheControl(path)[0][1], 'no-cache', path);
  }
});

test('scripts and styles are cached briefly, never as immutable (their names have no hash)', () => {
  for (const path of paths.filter((p) => /\.(js|css)$/.test(p))) {
    const value = cacheControl(path)[0][1];
    assert.doesNotMatch(value, /immutable/, path);
    const maxAge = Number(value.match(/max-age=(\d+)/)?.[1]);
    assert.ok(maxAge > 0 && maxAge <= 3600, `${path}: ${value}`);
  }
});
