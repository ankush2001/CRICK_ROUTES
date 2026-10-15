// firestore.indexes.json against the queries the app and the web page actually run. Plain Node
// (no emulator: the emulator doesn't enforce indexes). It scans the Expo app's Firestore adapter
// (mobile/src/data/*.ts, the client that ships) and the web page for query call sites, so a new
// query that needs an index, or that filters on a field the overrides exempt from indexing, fails
// here instead of in production. firebase/README.md "Indexes" lists each query.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { createRequire } from 'node:module';

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '..', '..');
const indexes = JSON.parse(readFileSync(join(here, '..', 'firestore.indexes.json'), 'utf8'));

// Every query the clients run, as (collection group, field filtered or ordered on, kind).
// Each one uses a single field, so Firestore's automatic single-field indexes serve it and no
// composite index is needed. Keep in step with firebase/README.md "Indexes".
const KNOWN_QUERIES = [
  { group: 'matches', field: 'ownerAccountID', kind: 'equals' },          // listMatches, deleteOwnedCloudDocuments
  { group: 'matches', field: 'scorerAccountIDs', kind: 'arrayContains' }, // listMatches
  { group: 'players', field: 'ownerAccountID', kind: 'equals' },          // restoreRoster, deleteOwnedCloudDocuments
  { group: 'teams', field: 'ownerAccountID', kind: 'equals' },            // restoreRoster, deleteOwnedCloudDocuments
  { group: 'events', field: 'seq', kind: 'orderBy' },                     // downloadCloudMatch
];

const appDir = join(root, 'mobile', 'src', 'data');
function appSources() {
  return readdirSync(appDir)
    .filter((f) => /\.tsx?$/.test(f) && !/\.test\.tsx?$/.test(f))
    .map((f) => ({ file: f, src: readFileSync(join(appDir, f), 'utf8') }));
}

function webSources() {
  const dir = join(here, '..', 'hosting');
  return readdirSync(dir).filter((f) => f.endsWith('.js')).map((f) => readFileSync(join(dir, f), 'utf8'));
}

/** Collection groups named by a `sdk.collection(db, X)` argument. */
function groupsOf(arg, src) {
  const literal = arg.match(/^["'`]([^"'`]+)["'`]$/);
  if (literal) return [literal[1].split('/').filter((s) => !s.includes('${')).at(-1)];
  // A loop variable over literal names: `for (const collection of ["teams", "players"])`.
  const loop = src.match(new RegExp(`for\\s*\\(\\s*const\\s+${arg}\\s+of\\s+\\[([^\\]]+)\\]`));
  if (loop) return [...loop[1].matchAll(/["'](\w+)["']/g)].map((m) => m[1]);
  return [`<unresolved ${arg}>`];
}

const KIND = { '==': 'equals', 'array-contains': 'arrayContains' };

function queriesInApp() {
  const found = [];
  for (const { src } of appSources()) {
    const re = /sdk\.query\(\s*sdk\.collection\(\s*db\s*,\s*([^)]+?)\s*\)\s*,\s*sdk\.(where|orderBy)\(\s*"(\w+)"(?:\s*,\s*"([^"]+)")?/g;
    for (const m of src.matchAll(re)) {
      const kind = m[2] === 'orderBy' ? 'orderBy' : KIND[m[4]] ?? `where ${m[4]}`;
      for (const group of groupsOf(m[1], src)) found.push({ group, field: m[3], kind });
    }
  }
  return found;
}

test('the file passes the Firebase CLI\'s own validation (what `deploy` checks)', () => {
  const { FirestoreApi } = createRequire(import.meta.url)('firebase-tools/lib/firestore/api.js');
  assert.doesNotThrow(() => new FirestoreApi().validateSpec(indexes));
});

test('the scan finds the queries the Expo sync code runs', () => {
  const found = queriesInApp();
  for (const q of KNOWN_QUERIES) {
    assert.ok(found.some((f) => f.group === q.group && f.field === q.field && f.kind === q.kind),
      `expected to find ${q.kind}(${q.field}) on ${q.group} in mobile/src/data`);
  }
});

test('the scan sees every filter in the app (no query written in a shape it misses)', () => {
  // Each sdk.where/orderBy/limit/cursor call must be one the scan understood; otherwise extend it.
  let calls = 0;
  for (const { src } of appSources()) {
    calls += [...src.matchAll(/\bsdk\.(where|orderBy|limit|limitToLast|startAt|startAfter|endAt|endBefore|or|and)\(/g)].length;
    assert.doesNotMatch(src, /collectionGroup\(/, 'collection-group queries need their own index review');
  }
  const scanned = appSources().reduce((n, { src }) =>
    n + [...src.matchAll(/sdk\.query\(\s*sdk\.collection\(\s*db\s*,\s*[^)]+?\s*\)\s*,\s*sdk\.(where|orderBy)\(/g)].length, 0);
  assert.equal(calls, scanned, 'a filter, limit or cursor appears outside the `sdk.query(sdk.collection(db, X), sdk.where|orderBy(...))` shape');
});

test('every query in the code is a known single-field query (else add an index and document it)', () => {
  for (const f of queriesInApp()) {
    assert.ok(KNOWN_QUERIES.some((q) => q.group === f.group && q.field === f.field && q.kind === f.kind),
      `new query ${f.kind}(${f.field}) on ${f.group}: check whether it needs a composite index, add it to ` +
      'firestore.indexes.json and firebase/README.md "Indexes", then list it here');
  }
});


test('the web follow page reads documents and whole collections only (no filtered queries)', () => {
  for (const src of webSources()) {
    assert.doesNotMatch(src, /\b(where|orderBy|limit|startAt|startAfter|endAt|endBefore)\s*\(/,
      'the follow page started querying: check indexes and the rules (follow links must stay unlisted)');
  }
});

test('no composite index is declared without a query that needs one', () => {
  // All current queries use one field each. A composite index costs storage and a write per
  // indexed document, so one appears here only together with the query that needs it.
  assert.deepEqual(indexes.indexes, []);
});

test('field overrides only exempt fields no query uses', () => {
  const queried = new Set(KNOWN_QUERIES.map((q) => `${q.group}.${q.field}`));
  for (const o of indexes.fieldOverrides) {
    assert.ok(o.collectionGroup && o.fieldPath, 'override needs collectionGroup and fieldPath');
    assert.deepEqual(o.indexes, [], `${o.collectionGroup}.${o.fieldPath}: overrides here only exempt fields`);
    for (const q of queried) {
      const [group, field] = q.split('.');
      assert.ok(!(group === o.collectionGroup && (field === o.fieldPath || field.startsWith(`${o.fieldPath}.`))),
        `${q} is queried, so it can't be exempt from indexing`);
    }
  }
});

test('the big, unqueried maps and arrays are exempt from single-field indexing', () => {
  const exempt = new Set(indexes.fieldOverrides.map((o) => `${o.collectionGroup}.${o.fieldPath}`));
  // events.payload: a whole MatchEvent (and for `reset`, every event): without this each leaf
  // value is indexed twice, and a long reset could pass the 40,000 index entries per document.
  // matches.summary: rewritten with every ball. matches.config / matches.teams: nested maps.
  for (const f of ['events.payload', 'matches.summary', 'matches.config', 'matches.teams']) {
    assert.ok(exempt.has(f), `${f} should be exempt`);
  }
});
