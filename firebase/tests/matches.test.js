// Matches and their append-only event log.
import { test, before, after, beforeEach } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  doc, getDoc, getDocs, setDoc, updateDoc, deleteDoc, collection, query, where, serverTimestamp,
} from 'firebase/firestore';
import { makeEnv, db, seedMatch, appendEvent, matchDoc, hoursFromNow, OWNER, SCORER, STRANGER } from './helpers.js';

let env;
before(async () => { env = await makeEnv('matches'); });
after(async () => { await env.cleanup(); });
beforeEach(async () => { await env.clearFirestore(); });

// ---------- Creating and reading matches ----------

test('an owner creates a private match with no events', async () => {
  await assertSucceeds(setDoc(doc(db(env, OWNER), 'matches', 'm1'), matchDoc()));
});

test('a match can only be created for yourself', async () => {
  await assertFails(setDoc(doc(db(env, STRANGER), 'matches', 'm1'), matchDoc()));
  await assertFails(setDoc(doc(db(env, null), 'matches', 'm1'), matchDoc()));
});

test('a new match cannot start with the follow link on (nothing public by default)', async () => {
  await assertFails(setDoc(doc(db(env, OWNER), 'matches', 'm1'),
    matchDoc({ follow: { enabled: true, expiresAt: hoursFromNow(2) } })));
});

test('a new match cannot start with events already counted', async () => {
  await assertFails(setDoc(doc(db(env, OWNER), 'matches', 'm1'), matchDoc({ lastSeq: 3 })));
});

test('a match document cannot carry player names or phone numbers', async () => {
  await assertFails(setDoc(doc(db(env, OWNER), 'matches', 'm1'), matchDoc({ players: [{ name: 'Aarav Sharma' }] })));
  await assertFails(setDoc(doc(db(env, OWNER), 'matches', 'm1'), matchDoc({ phone: '+919800000000' })));
});

test('owner and scorers can read a match; strangers and signed-out visitors cannot', async () => {
  await seedMatch(env, 'm1');
  await assertSucceeds(getDoc(doc(db(env, OWNER), 'matches', 'm1')));
  await assertSucceeds(getDoc(doc(db(env, SCORER), 'matches', 'm1')));
  await assertFails(getDoc(doc(db(env, STRANGER), 'matches', 'm1')));
  await assertFails(getDoc(doc(db(env, null), 'matches', 'm1')));
});

test('members can list their own matches; nobody can list everyone\'s', async () => {
  await seedMatch(env, 'm1');
  await assertSucceeds(getDocs(query(collection(db(env, OWNER), 'matches'), where('ownerAccountID', '==', OWNER))));
  await assertSucceeds(getDocs(query(collection(db(env, SCORER), 'matches'), where('scorerAccountIDs', 'array-contains', SCORER))));
  await assertFails(getDocs(collection(db(env, STRANGER), 'matches')));
});

// ---------- The follow link (decision #7) ----------

test('a live follow link lets anyone open that one match and its events, signed in or not', async () => {
  await seedMatch(env, 'm1', { lastSeq: 2, follow: { enabled: true, expiresAt: hoursFromNow(3) } });
  await assertSucceeds(getDoc(doc(db(env, null), 'matches', 'm1')));
  await assertSucceeds(getDoc(doc(db(env, STRANGER), 'matches', 'm1')));
  await assertSucceeds(getDocs(collection(db(env, null), 'matches', 'm1', 'events')));
});

test('a follow link never makes matches listable (unlisted)', async () => {
  await seedMatch(env, 'm1', { follow: { enabled: true, expiresAt: hoursFromNow(3) } });
  await assertFails(getDocs(collection(db(env, null), 'matches')));
  await assertFails(getDocs(query(collection(db(env, STRANGER), 'matches'), where('status', '==', 'live'))));
});

test('an expired or switched-off follow link shows nothing', async () => {
  await seedMatch(env, 'expired', { follow: { enabled: true, expiresAt: hoursFromNow(-1) } });
  await seedMatch(env, 'off', { follow: { enabled: false, expiresAt: hoursFromNow(3) } });
  await assertFails(getDoc(doc(db(env, null), 'matches', 'expired')));
  await assertFails(getDocs(collection(db(env, null), 'matches', 'expired', 'events')));
  await assertFails(getDoc(doc(db(env, null), 'matches', 'off')));
});

test('opening a match that does not exist is refused, not answered "missing"', async () => {
  // The app and the web page rely on this: offline, Firestore's cache reports an unknown
  // document as missing, so they wait for the server, whose answer for a bad or deleted link
  // is this refusal (an error), never an empty document. It also hides whether an id exists.
  await assertFails(getDoc(doc(db(env, null), 'matches', 'noSuchMatch000000000')));
  await assertFails(getDoc(doc(db(env, STRANGER), 'matches', 'noSuchMatch000000000')));
  await assertFails(getDocs(collection(db(env, null), 'matches', 'noSuchMatch000000000', 'lineup')));
});

test('the owner (or a scorer, see sync.test.js) turns the follow link on, for at most 7 days', async () => {
  await seedMatch(env, 'm1');
  await assertFails(updateDoc(doc(db(env, STRANGER), 'matches', 'm1'), { follow: { enabled: true, expiresAt: hoursFromNow(2) } }));
  await assertFails(updateDoc(doc(db(env, OWNER), 'matches', 'm1'), { follow: { enabled: true, expiresAt: hoursFromNow(24 * 8) } }));
  await assertFails(updateDoc(doc(db(env, OWNER), 'matches', 'm1'), { follow: { enabled: true, expiresAt: hoursFromNow(-1) } }));
  await assertSucceeds(updateDoc(doc(db(env, OWNER), 'matches', 'm1'), { follow: { enabled: true, expiresAt: hoursFromNow(48) } }));
  await assertSucceeds(updateDoc(doc(db(env, OWNER), 'matches', 'm1'), { follow: { enabled: false } }));
});

// ---------- Owner edits ----------

test('the owner edits details and scorers but cannot give the match away or rewind lastSeq', async () => {
  await seedMatch(env, 'm1', { lastSeq: 2 });
  const fs = db(env, OWNER);
  await assertSucceeds(updateDoc(doc(fs, 'matches', 'm1'), { title: 'Final', scorerAccountIDs: [SCORER, 'uid_other'] }));
  await assertFails(updateDoc(doc(fs, 'matches', 'm1'), { ownerAccountID: STRANGER }));
  await assertFails(updateDoc(doc(fs, 'matches', 'm1'), { lastSeq: 0 }));
  await assertFails(updateDoc(doc(fs, 'matches', 'm1'), { lastSeq: 3 })); // no event 3 alongside
});

test('scorers and strangers cannot edit match details', async () => {
  await seedMatch(env, 'm1');
  await assertFails(updateDoc(doc(db(env, SCORER), 'matches', 'm1'), { title: 'Mine now' }));
  await assertFails(updateDoc(doc(db(env, SCORER), 'matches', 'm1'), { scorerAccountIDs: [SCORER, STRANGER] }));
  await assertFails(updateDoc(doc(db(env, STRANGER), 'matches', 'm1'), { title: 'Hijack' }));
});

test('only the owner deletes the match document', async () => {
  await seedMatch(env, 'm1');
  await assertFails(deleteDoc(doc(db(env, SCORER), 'matches', 'm1')));
  await assertSucceeds(deleteDoc(doc(db(env, OWNER), 'matches', 'm1')));
});

// ---------- Append-only events ----------

test('the owner and a listed scorer append the next event', async () => {
  await seedMatch(env, 'm1');
  await assertSucceeds(appendEvent(db(env, OWNER), 'm1', 1, OWNER));
  await assertSucceeds(appendEvent(db(env, SCORER), 'm1', 2, SCORER));
});

test('someone who is not a scorer cannot append', async () => {
  await seedMatch(env, 'm1');
  await assertFails(appendEvent(db(env, STRANGER), 'm1', 1, STRANGER));
  await assertFails(appendEvent(db(env, null), 'm1', 1, 'nobody'));
});

test('events must be gap-free: no skipping, no reusing a number', async () => {
  await seedMatch(env, 'm1', { lastSeq: 2 });
  const fs = db(env, SCORER);
  await assertFails(appendEvent(fs, 'm1', 4, SCORER)); // skips 3
  await assertFails(appendEvent(fs, 'm1', 2, SCORER, { bump: 3 })); // 2 already exists
  await assertSucceeds(appendEvent(fs, 'm1', 3, SCORER));
});

test('an event without the matching lastSeq bump is refused', async () => {
  await seedMatch(env, 'm1');
  await assertFails(appendEvent(db(env, OWNER), 'm1', 1, OWNER, { bump: null }));
});

test('the event id must be its sequence number', async () => {
  await seedMatch(env, 'm1');
  const fs = db(env, OWNER);
  await assertFails(setDoc(doc(fs, 'matches', 'm1', 'events', 'abc'), {
    seq: 1, type: 'ball', payload: {}, authorAccountID: OWNER, createdAt: serverTimestamp(),
  }));
});

test('an event must be signed by its author and stamped with server time', async () => {
  await seedMatch(env, 'm1');
  await assertFails(appendEvent(db(env, SCORER), 'm1', 1, OWNER)); // pretends to be the owner
  await assertFails(appendEvent(db(env, SCORER), 'm1', 1, SCORER, { extra: { createdAt: new Date(0) } }));
});

test('unknown event fields and contact details in the payload are refused', async () => {
  await seedMatch(env, 'm1');
  await assertFails(appendEvent(db(env, OWNER), 'm1', 1, OWNER, { extra: { rewrite: true } }));
  await assertFails(appendEvent(db(env, OWNER), 'm1', 1, OWNER, { payload: { phone: '+919800000000' } }));
});

test('any event type is accepted, so correction events need no rules change', async () => {
  await seedMatch(env, 'm1', { lastSeq: 1 });
  await assertSucceeds(appendEvent(db(env, SCORER), 'm1', 2, SCORER, {
    type: 'correction', payload: { replacesSeq: 1, ball: { runs: 4 } },
  }));
});

test('nobody can change or delete an event, not even the owner', async () => {
  await seedMatch(env, 'm1', { lastSeq: 1 });
  for (const uid of [OWNER, SCORER, STRANGER]) {
    const ref = doc(db(env, uid), 'matches', 'm1', 'events', '1');
    await assertFails(updateDoc(ref, { payload: { runs: 6 } }));
    await assertFails(setDoc(ref, { seq: 1, type: 'ball', payload: { runs: 6 }, authorAccountID: uid, createdAt: serverTimestamp() }));
    await assertFails(deleteDoc(ref));
  }
});

test('a scorer removed from the list can no longer append', async () => {
  await seedMatch(env, 'm1');
  await assertSucceeds(updateDoc(doc(db(env, OWNER), 'matches', 'm1'), { scorerAccountIDs: [] }));
  await assertFails(appendEvent(db(env, SCORER), 'm1', 1, SCORER));
});

test('events are readable by members, not by strangers without a live link', async () => {
  await seedMatch(env, 'm1', { lastSeq: 1 });
  await assertSucceeds(getDocs(collection(db(env, SCORER), 'matches', 'm1', 'events')));
  await assertFails(getDocs(collection(db(env, STRANGER), 'matches', 'm1', 'events')));
});
