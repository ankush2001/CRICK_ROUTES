// The public website in hosting/: the landing page (/), the privacy policy, the 404 page and
// the live follow page (/follow). Plain Node, no emulator: checks the files and firebase.json.
// tests/hosting.test.js checks the same rules against the Hosting emulator's real responses.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, existsSync, statSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import vm from 'node:vm';
import { matchIdFromUrl } from '../hosting/follow-core.js';

const here = dirname(fileURLToPath(import.meta.url));
const hosting = join(here, '..', 'hosting');
const config = JSON.parse(readFileSync(join(here, '..', 'firebase.json'), 'utf8')).hosting;
const read = (file) => readFileSync(join(hosting, file), 'utf8');
const pages = readdirSync(hosting).filter((f) => f.endsWith('.html'));
const LANDING_PAGES = ['index.html', 'privacy.html', '404.html'];

/** Every header firebase.json gives a source, later rules overriding earlier ones (as Hosting does). */
function headersFor(source) {
  const out = {};
  for (const rule of config.headers) {
    if (rule.source === source || rule.source === '**') {
      for (const h of rule.headers) out[h.key] = h.value;
    }
  }
  return out;
}

test('the landing page is at / and the follow page at /follow', () => {
  assert.ok(pages.includes('index.html'));
  assert.ok(pages.includes('follow.html'));
  assert.match(read('index.html'), /Score the match\./);
  assert.match(read('follow.html'), /id="live"/);
  assert.equal(config.cleanUrls, true, '/follow serves follow.html');
  assert.deepEqual(config.rewrites, [{ source: '/m/**', destination: '/follow.html' }],
    '/m/<code> links (accepted by both the app and the page) show the follow page');
});

test('old live links (/?m=<code>) are sent to /follow with the code', () => {
  const run = (href) => {
    const url = new URL(href);
    const classes = new Set();
    const ctx = {
      location: { search: url.search, hash: url.hash, replace(to) { ctx.replaced = to; } },
      document: { documentElement: { classList: { add: (c) => classes.add(c) } } },
      replaced: null,
    };
    vm.runInNewContext(read('assets/boot.js'), ctx);
    return { replaced: ctx.replaced, js: classes.has('js') };
  };
  assert.deepEqual(run('https://crick-routes.web.app/?m=AbCdEfGhIjKlMnOpQrSt'),
    { replaced: '/follow?m=AbCdEfGhIjKlMnOpQrSt', js: false });
  assert.deepEqual(run('https://crickroutes.com/?utm=x&m=AbCdEfGhIjKlMnOpQrSt#top'),
    { replaced: '/follow?utm=x&m=AbCdEfGhIjKlMnOpQrSt#top', js: false });
  assert.deepEqual(run('https://crickroutes.com/'), { replaced: null, js: true });
  assert.deepEqual(run('https://crickroutes.com/?mode=dark'), { replaced: null, js: true }, 'only an m= parameter');
  // The landing page loads boot.js first, as a blocking script, so nothing is drawn before it.
  const head = read('index.html').split('</head>')[0];
  const scripts = [...head.matchAll(/<script\b[^>]*>/g)].map((m) => m[0]);
  assert.equal(scripts[0], '<script src="/assets/boot.js">', 'first, and neither defer nor async');
});

test('the follow page still reads the match code at its new address', () => {
  const id = 'AbCdEfGhIjKlMnOpQrSt';
  assert.equal(matchIdFromUrl(`https://crickroutes.com/follow?m=${id}`), id);
  assert.equal(matchIdFromUrl(`https://crick-routes.web.app/m/${id}`), id);
  assert.equal(matchIdFromUrl('https://crickroutes.com/follow'), null, '"follow" is not a match code');
  // Absolute paths, so /m/<code> loads the same files.
  const html = read('follow.html');
  assert.match(html, /href="\/style\.css"/);
  assert.match(html, /src="\/follow\.js"/);
});

test('the whole site stays out of search engines until the founder approves going public', () => {
  // Going public is a founder decision (docs/plans/2026-10-15-firebase-users-landing.md): it
  // means removing the `**` X-Robots-Tag, the landing pages' robots meta tags and robots.txt's
  // Disallow, and updating this test. The follow page stays noindex either way.
  assert.equal(headersFor('**')['X-Robots-Tag'], 'noindex, nofollow', 'site-wide noindex');
  for (const source of ['/follow', '/follow.html', '/m/**', '/@(follow|follow-core).js']) {
    assert.equal(headersFor(source)['X-Robots-Tag'], 'noindex, nofollow', source);
  }
  assert.match(read('follow.html'), /<meta name="robots" content="noindex, nofollow">/);
  for (const source of ['/', '/index.html', '/privacy']) {
    assert.equal(headersFor(source)['X-Robots-Tag'], 'noindex, nofollow', source);
  }
  for (const page of ['index.html', 'privacy.html']) {
    assert.match(read(page), /<meta name="robots" content="noindex, nofollow">/, page);
  }
  assert.match(read('404.html'), /<meta name="robots" content="noindex">/);
  assert.match(read('robots.txt'), /^Disallow: \/$/m);
  assert.ok(!existsSync(join(hosting, 'sitemap.xml')), 'no sitemap while the site is private');
});

test('every page keeps a strict Content-Security-Policy', () => {
  const directives = (csp) => Object.fromEntries(csp.split(';').map((d) => d.trim().split(/\s+/)).map(([k, ...v]) => [k, v]));
  for (const source of ['/', '/index.html', '/privacy', '/privacy.html', '/404.html']) {
    const csp = directives(headersFor(source)['Content-Security-Policy']);
    assert.deepEqual(csp['default-src'], ["'none'"], source);
    assert.deepEqual(csp['script-src'], ["'self'"], `${source}: own scripts only`);
    assert.deepEqual(csp['style-src'], ["'self'"], `${source}: no inline styles`);
    assert.deepEqual(csp['img-src'], ["'self'"], source);
    assert.deepEqual(csp['frame-ancestors'], ["'none'"], source);
    assert.deepEqual(csp['form-action'], ["'none'"], source);
  }
  // The follow page needs Google's Firebase library and Firestore, and nothing else.
  const follow = directives(headersFor('/follow')['Content-Security-Policy']);
  assert.deepEqual(follow['script-src'], ["'self'", 'https://www.gstatic.com']);
  assert.deepEqual(follow['style-src'], ["'self'"]);
  assert.deepEqual(follow['frame-ancestors'], ["'none'"]);
  for (const csp of config.headers.flatMap((r) => r.headers).filter((h) => h.key === 'Content-Security-Policy')) {
    assert.doesNotMatch(csp.value, /unsafe-inline|unsafe-eval|\*;|\s\*\s/, 'no unsafe sources or wildcards');
  }
  assert.equal(headersFor('/')['Referrer-Policy'], 'no-referrer', 'a ?m= code never leaks to other sites');
  // Each landing page also carries the strict policy in a meta tag, so it holds even if a
  // host applied the headers in another order (policies can only add restrictions).
  for (const page of LANDING_PAGES) {
    const meta = read(page).match(/http-equiv="Content-Security-Policy" content="([^"]+)"/);
    assert.ok(meta, `${page} has a CSP meta tag`);
    const csp = directives(meta[1]);
    assert.deepEqual(csp['default-src'], ["'none'"], page);
    assert.ok(!csp['script-src'] || csp['script-src'].join() === "'self'", page);
  }
});

test('no inline scripts, inline styles, event handlers or third-party files on any page', () => {
  for (const page of pages) {
    const html = read(page);
    for (const tag of html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script>/g)) {
      assert.match(tag[1], /\bsrc="\//, `${page}: scripts come from this site`);
      assert.equal(tag[2].trim(), '', `${page}: no inline script`);
    }
    assert.doesNotMatch(html, /<style\b/i, `${page}: no <style>`);
    assert.doesNotMatch(html, /\sstyle="/i, `${page}: no style attributes`);
    assert.doesNotMatch(html, /\son[a-z]+="/i, `${page}: no inline event handlers`);
    const loaded = [...html.matchAll(/<(script|link|img|source|iframe)\b[^>]*>/gi)].map((m) => m[0])
      .filter((tag) => !/rel="canonical"/.test(tag));  // the canonical URL is a name, not a download
    for (const tag of loaded) assert.doesNotMatch(tag, /(src|href|srcset)="https?:/i, `${page}: every file is self-hosted: ${tag}`);
    assert.doesNotMatch(html, /google-analytics|googletagmanager|gtag\(|facebook|plausible|hotjar/i, `${page}: no trackers`);
  }
  for (const file of ['assets/site.js', 'assets/boot.js']) {
    assert.doesNotMatch(read(file), /fetch\(|XMLHttpRequest|sendBeacon|localStorage|document\.cookie|innerHTML/, `${file}: no network, storage or HTML injection`);
  }
});

test('every local file a page links to exists, and every image has alt text', () => {
  for (const page of pages) {
    const html = read(page);
    for (const [, attr] of html.matchAll(/\s(?:src|href|srcset)="(\/[^"#?]*)/g)) {
      if (attr === '/' || ['/privacy', '/follow'].includes(attr)) continue;
      assert.ok(existsSync(join(hosting, attr)), `${page} → ${attr}`);
    }
    for (const img of html.matchAll(/<img\b[^>]*>/g)) {
      assert.match(img[0], /\salt="/, `${page}: ${img[0]}`);
      assert.match(img[0], /\swidth="\d+" height="\d+"/, `${page}: images reserve their space`);
    }
  }
  assert.ok(existsSync(join(hosting, 'privacy.html')));
});

test('the landing page has its meta tags and icons, and no links to places that do not exist yet', () => {
  const html = read('index.html');
  assert.match(html, /<html lang="en">/);
  assert.match(html, /<meta name="viewport"/);
  const description = html.match(/<meta name="description" content="([^"]+)"/)[1];
  assert.ok(description.length <= 160, 'description fits a search result');
  for (const prop of ['og:title', 'og:description']) {
    assert.match(html, new RegExp(`property="${prop}" content="[^"]+"`), prop);
  }
  // The domain isn't confirmed yet: no canonical, og:url or og:image pointing at it.
  for (const page of LANDING_PAGES) {
    assert.doesNotMatch(read(page), /crickroutes\.com/, `${page}: no links to an unconfirmed domain`);
    assert.doesNotMatch(read(page), /rel="canonical"/, `${page}: no canonical until the domain is set`);
  }
  assert.match(html, /rel="apple-touch-icon"/);
  assert.ok(existsSync(join(hosting, 'favicon.ico')));
  assert.equal(html.match(/<h1\b/g).length, 1, 'one h1');
  assert.match(html, /<main id="main">/);
  assert.match(html, /class="skip" href="#main"/);
});

test('no forms, email or store links: "coming soon" until they exist', () => {
  for (const page of LANDING_PAGES) {
    const html = read(page);
    assert.doesNotMatch(html, /<form\b/i, page);
    assert.doesNotMatch(html, /<input\b/i, page);
    assert.doesNotMatch(html, /mailto:/i, `${page}: no contact address is confirmed yet`);
    assert.doesNotMatch(html, /apps\.apple\.com|play\.google\.com|testflight/i, `${page}: no store links yet`);
  }
  const html = read('index.html');
  assert.match(html, /Coming soon/);
  assert.match(html, /href="\/privacy"/);
});

test('the privacy page is marked as a draft until the founder approves it', () => {
  const html = read('privacy.html');
  assert.match(html, /<title>Privacy policy \(draft\)/);
  assert.match(html, /Draft for review\./);
});

test('the copy stays honest: beta is labelled, nothing we have not measured is claimed', () => {
  const text = (page) => read(page).replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ');
  const landing = text('index.html');
  for (const page of ['index.html', 'privacy.html']) {
    const words = text(page);
    // Words promise.md §4 says to avoid until the evaluation set backs them.
    assert.doesNotMatch(words, /\b(precise|precision|pro-level|AI-powered|AI coach|guaranteed|100%|speed gun|unlimited|testimonial)\b/i, page);
    assert.doesNotMatch(words, /\d+(\.\d+)?\s?% (accurate|accuracy)/i, `${page}: no accuracy percentage`);
    assert.doesNotMatch(words, /\b(is|are|very|highly|super) accurate\b/i, `${page}: no accuracy claim`);
  }
  assert.match(landing, /Beta/);
  assert.match(landing, /radar gun/, 'speed says it has not been checked against a radar gun');
  assert.match(landing, /not measurable/);
  assert.match(landing, /Not in the app yet/);
  assert.doesNotMatch(landing, /Download on the App Store|Available on the App Store|Get it on Google Play/i, 'not in the stores yet');
  // Things the shipped Expo app doesn't do (yet) stay out of the feature sections.
  const features = landing.split('Coming next')[0];
  assert.doesNotMatch(features, /wagon wheel|share card|leaderboard|How accurate is this/i, 'not in the Expo app on main');
  // Pitch placement and speed have beta code but no device or accuracy acceptance yet
  // (docs/migration/parity.md), so they are "in testing" under Coming next, not features.
  assert.doesNotMatch(features, /ball speed|how fast|where (the|each) ball (pitched|landed)|radar gun/i, 'pitch and speed stay under Coming next');
  assert.match(landing.split('Coming next')[1], /In testing/);
  // Practice-clip links are chosen by the player, not matched automatically.
  assert.match(features, /You choose the clip/);
  assert.match(features, /No account needed/);
});

test('on phones, anchor links land below the sticky top bar', () => {
  const css = read('assets/site.css');
  const bar = Number(css.match(/\.topbar-in \{[^}]*min-height: (\d+)px/)[1]);
  const pad = Number(css.match(/html \{[^}]*scroll-padding-top: (\d+)px/)[1]);
  assert.ok(pad >= bar, `scroll-padding-top ${pad}px clears the ${bar}px top bar`);
});

test('the images are optimised', () => {
  const imgs = readdirSync(join(hosting, 'assets', 'img'));
  for (const f of imgs) {
    const size = statSync(join(hosting, 'assets', 'img', f)).size;
    assert.ok(size < 120_000, `${f} is ${size} bytes`);
  }
  // Everything the landing page loads up front (not the lazy screenshots) stays small.
  const html = read('index.html');
  const eager = [...html.matchAll(/<img\b[^>]*>/g)].map((m) => m[0]).filter((t) => !/loading="lazy"/.test(t))
    .map((t) => t.match(/src="(\/[^"]+)"/)[1]);
  const css = statSync(join(hosting, 'assets', 'site.css')).size;
  const total = eager.reduce((sum, src) => sum + statSync(join(hosting, src)).size, html.length + css);
  assert.ok(total < 120_000, `first view is ${total} bytes`);
});
