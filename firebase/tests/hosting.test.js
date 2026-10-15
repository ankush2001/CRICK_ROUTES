// The website as Firebase Hosting serves it: routes, redirects and headers from firebase.json,
// checked against the Hosting emulator that `npm test` starts. Run on its own
// (`node --test tests/hosting.test.js`) without the emulator, it skips.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const here = dirname(fileURLToPath(import.meta.url));
const { host, port } = JSON.parse(readFileSync(join(here, '..', 'firebase.json'), 'utf8')).emulators.hosting;
const BASE = `http://${host}:${port}`;
const CODE = 'AbCdEfGhIjKlMnOpQrSt';

async function reachable() {
  try { await fetch(BASE, { method: 'HEAD' }); return true; } catch { return false; }
}
const running = await reachable();
// Under `npm test` (emulators:exec sets the hub) the emulator must be there: fail, don't skip.
if (!running && process.env.FIREBASE_EMULATOR_HUB) throw new Error(`Hosting emulator not reachable at ${BASE}`);
const opts = { skip: running ? false : 'Hosting emulator not running (use npm test)' };

const get = (path) => fetch(BASE + path, { redirect: 'manual' });

test('/ is the landing page: noindex for now, strict CSP, never cached stale', opts, async () => {
  const res = await get('/');
  assert.equal(res.status, 200);
  assert.match(await res.text(), /Score the match\./);
  assert.match(res.headers.get('x-robots-tag'), /noindex, nofollow/, 'private until the founder approves going public');
  const csp = res.headers.get('content-security-policy');
  assert.match(csp, /default-src 'none'/);
  assert.match(csp, /script-src 'self';/);
  assert.doesNotMatch(csp, /gstatic|googleapis/);
  assert.equal(res.headers.get('referrer-policy'), 'no-referrer');
  assert.equal(res.headers.get('cache-control'), 'no-cache');
});

test('an old link (/?m=<code>) still gets the page that forwards it to /follow', opts, async () => {
  const res = await get(`/?m=${CODE}`);
  assert.equal(res.status, 200);
  assert.match(await res.text(), /<script src="\/assets\/boot\.js"><\/script>/);
});

test('/follow is the live follow page: noindex, Firebase allowed in its CSP', opts, async () => {
  for (const path of [`/follow?m=${CODE}`, `/m/${CODE}`]) {
    const res = await get(path);
    assert.equal(res.status, 200, path);
    assert.match(await res.text(), /<title>Live score · Crick Routes<\/title>/, path);
    assert.equal(res.headers.get('x-robots-tag'), 'noindex, nofollow', path);
    const csp = res.headers.get('content-security-policy');
    assert.match(csp, /script-src 'self' https:\/\/www\.gstatic\.com;/, path);
    assert.match(csp, /connect-src 'self' https:\/\/firestore\.googleapis\.com/, path);
    assert.match(csp, /frame-ancestors 'none'/, path);
  }
  const old = await get('/follow.html');
  assert.equal(old.status, 301);
  assert.equal(old.headers.get('location'), '/follow');
  for (const path of ['/follow.js', '/follow-core.js', '/style.css']) {
    assert.equal((await get(path)).status, 200, path);
  }
  assert.equal((await get('/follow.js')).headers.get('x-robots-tag'), 'noindex, nofollow');
});

test('the privacy policy, assets and 404 page are served', opts, async () => {
  const privacy = await get('/privacy');
  assert.equal(privacy.status, 200);
  assert.match(await privacy.text(), /<h1>Privacy policy<\/h1>/);
  assert.match(privacy.headers.get('content-security-policy'), /default-src 'none'/);
  assert.match(privacy.headers.get('x-robots-tag'), /noindex/);
  for (const path of ['/assets/site.css', '/assets/site.js', '/assets/boot.js', '/assets/img/logo-96.webp', '/favicon.ico', '/robots.txt']) {
    assert.equal((await get(path)).status, 200, path);
  }
  assert.equal((await get('/assets/img/logo-96.webp')).headers.get('cache-control'), 'public, max-age=86400');
  const missing = await get('/no-such-page');
  assert.equal(missing.status, 404);
  assert.match(await missing.text(), /That one went past the edge/);
});
