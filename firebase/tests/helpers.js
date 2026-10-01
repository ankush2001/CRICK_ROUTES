// Shared setup for the Firestore rules tests. Run with `npm test` (starts the emulator).
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { Timestamp, doc, setDoc, writeBatch, serverTimestamp } from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));

// A `demo-` project id never touches a real Firebase project.
export async function makeEnv(name) {
  const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080').split(':');
  return initializeTestEnvironment({
    projectId: `demo-crick-routes-${name}`,
    firestore: {
      rules: readFileSync(join(here, '..', 'firestore.rules'), 'utf8'),
      host,
      port: Number(port),
    },
  });
}

export const OWNER = 'uid_owner';
export const SCORER = 'uid_scorer';
export const STRANGER = 'uid_stranger';

export function db(env, uid) {
  return uid ? env.authenticatedContext(uid).firestore() : env.unauthenticatedContext().firestore();
}

export function hoursFromNow(h) {
  return Timestamp.fromMillis(Date.now() + h * 3600 * 1000);
}

export function matchDoc(overrides = {}) {
  return {
    ownerAccountID: OWNER,
    scorerAccountIDs: [SCORER],
    lastSeq: 0,
    title: 'Rangers v Strikers',
    status: 'live',
    config: { oversPerInnings: 20, playersPerSide: 11 },
    teamNames: { a: 'Rangers', b: 'Strikers' },
    schemaVersion: 1,
    ...overrides,
  };
}

/** Seeds a match (bypassing rules) with `lastSeq` events already in place. */
export async function seedMatch(env, id, overrides = {}) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const fs = ctx.firestore();
    const data = matchDoc(overrides);
    await setDoc(doc(fs, 'matches', id), data);
    for (let seq = 1; seq <= data.lastSeq; seq++) {
      await setDoc(doc(fs, 'matches', id, 'events', String(seq)), {
        seq, type: 'ball', payload: { runs: 1 }, authorAccountID: OWNER, createdAt: Timestamp.now(),
      });
    }
  });
}

/** Appends event `seq` the way the app does: the event and the match's lastSeq in one batch
 *  (and, like the app's sync, the live `summary` when one is given). */
export function appendEvent(fs, matchId, seq, uid, { type = 'ball', payload = { runs: 1 }, bump = seq, extra = {}, summary } = {}) {
  const batch = writeBatch(fs);
  batch.set(doc(fs, 'matches', matchId, 'events', String(seq)), {
    seq, type, payload, authorAccountID: uid, createdAt: serverTimestamp(), ...extra,
  });
  if (bump !== null) {
    const update = { lastSeq: bump, updatedAt: serverTimestamp() };
    if (summary !== undefined) update.summary = summary;
    batch.update(doc(fs, 'matches', matchId), update);
  }
  return batch.commit();
}

/** A live summary as the app writes it (`SyncSummary`): ids only, for events up to `seq`. */
export function summaryDoc(seq, overrides = {}) {
  return {
    v: 1, seq, status: 'live', result: null, oversPerInnings: 20, ballsPerOver: 6,
    innings: [{ batting: 't_a', bowling: 't_b', runs: seq, wickets: 0, balls: seq, overs: `0.${seq}`, target: null,
      complete: false, extras: { wd: 0, nb: 0, b: 0, lb: 0 },
      batters: [{ p: 'p1', r: seq, b: seq, f4: 0, s6: 0, rh: false, out: null }],
      bowlers: [{ p: 'p9', o: `0.${seq}`, m: 0, r: seq, w: 0 }] }],
    striker: 'p1', nonStriker: 'p2', bowler: 'p9', thisOver: ['1'],
    ...overrides,
  };
}
