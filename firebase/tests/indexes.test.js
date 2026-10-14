// firestore.indexes.json against the queries the app and the web page actually run. Plain Node
// (no emulator: the emulator doesn't enforce indexes). It scans the iOS sync code and the web
// page for query call sites, so a new query that needs an index, or that filters on a field the
// overrides exempt from indexing, fails here instead of in production. docs/FIREBASE.md
// "Indexes" lists each query and the index that serves it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { createRequire } from 'node:module';

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '..', '..');
const indexes = JSON.parse(readFileSync(join(here, '..', 'firestore.indexes.json'), 'utf8'));

// Every query the clients run, as (collection group, fields filtered or ordered on, kind).
// Each one uses a single field, so Firestore's automatic single-field indexes serve it and no
// composite index is needed. Keep in step with docs/FIREBASE.md "Indexes".
const KNOWN_QUERIES = [
  { group: 'matches', field: 'ownerAccountID', kind: 'equals' },          // SyncEngine.pullRemote, SyncCloudCleanup
  { group: 'matches', field: 'scorerAccountIDs', kind: 'arrayContains' }, // SyncEngine.pullRemote
  { group: 'players', field: 'ownerAccountID', kind: 'equals' },          // SyncEngine.pullRemote, SyncCloudCleanup
  { group: 'teams', field: 'ownerAccountID', kind: 'equals' },            // SyncEngine.pullRemote, SyncCloudCleanup
  { group: 'events', field: 'seq', kind: 'orderBy' },                     // SyncEngine.events(of:), LiveMatchFeed
];

function swiftSources() {
  const dir = join(root, 'ios', 'CrickRoutes', 'Data');
  return readdirSync(dir).filter((f) => f.endsWith('.swift')).map((f) => readFileSync(join(dir, f), 'utf8'));
}

function webSources() {
  const dir = join(here, '..', 'hosting');
  return readdirSync(dir).filter((f) => f.endsWith('.js')).map((f) => readFileSync(join(dir, f), 'utf8'));
}

/** Collection group of a SyncPaths call or a literal collection name. */
function groupOf(expr) {
  const literal = expr.match(/^"(\w+)"$/);
  if (literal) return literal[1];
  const path = expr.match(/SyncPaths\.(\w+)\(/);
  return path ? { events: 'events', lineup: 'lineup' }[path[1]] ?? path[1] : expr;
}

function queriesInSwift() {
  const found = [];
  for (const src of swiftSources()) {
    for (const m of src.matchAll(/\.query\(\s*("\w+")\s*,\s*\.(equals|arrayContains)\(\s*"(\w+)"/g)) {
      found.push({ group: groupOf(m[1]), field: m[3], kind: m[2] });
    }
    // list(...) / listen(collection: ...) with an orderBy field.
    for (const m of src.matchAll(/\b(?:list|listen)\(\s*(?:collection:\s*)?([^,()]+(?:\([^()]*\))?)\s*,\s*orderBy:\s*"(\w+)"/g)) {
      found.push({ group: groupOf(m[1].trim()), field: m[2], kind: 'orderBy' });
    }
  }
  return found;
}

test('the file passes the Firebase CLI\'s own validation (what `deploy` checks)', () => {
  const { FirestoreApi } = createRequire(import.meta.url)('firebase-tools/lib/firestore/api.js');
  assert.doesNotThrow(() => new FirestoreApi().validateSpec(indexes));
});

test('the scan finds the queries the sync code runs', () => {
  const found = queriesInSwift();
  for (const q of KNOWN_QUERIES) {
    assert.ok(found.some((f) => f.group === q.group && f.field === q.field && f.kind === q.kind),
      `expected to find ${q.kind}(${q.field}) on ${q.group} in ios/CrickRoutes/Data`);
  }
});

test('every query in the code is a known single-field query (else add an index and document it)', () => {
  for (const f of queriesInSwift()) {
    assert.ok(KNOWN_QUERIES.some((q) => q.group === f.group && q.field === f.field && q.kind === f.kind),
      `new query ${f.kind}(${f.field}) on ${f.group}: check whether it needs a composite index, add it to ` +
      'firestore.indexes.json and docs/FIREBASE.md "Indexes", then list it here');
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
