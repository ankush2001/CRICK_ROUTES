// Cloud sync and live following (stream M, Leo): the documents the app's sync writes, the live
// `summary` and `teams` fields, scorers switching the follow link, and what a follow link reads.
import { test, before, after, beforeEach } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  doc, getDoc, getDocs, setDoc, updateDoc, deleteDoc, collection, query, where, orderBy, writeBatch, serverTimestamp, Timestamp,
} from 'firebase/firestore';
import {
  makeEnv, db, seedMatch, appendEvent, matchDoc, summaryDoc, hoursFromNow, OWNER, SCORER, STRANGER,
} from './helpers.js';

let env;
before(async () => { env = await makeEnv('sync'); });
after(async () => { await env.cleanup(); });
beforeEach(async () => { await env.clearFirestore(); });

const squads = [
  { id: 't_a', name: 'Rangers', shortName: 'RAN', colorHex: '#F97316', playerIDs: ['p1', 'p2'] },
  { id: 't_b', name: 'Strikers', shortName: 'STR', colorHex: '#38BDF8', playerIDs: ['p9'] },
];

// ---------- What sync writes ----------

test('the profile, private contact, team and player exactly as sync writes them', async () => {
  const fs = db(env, OWNER);
  await assertSucceeds(setDoc(doc(fs, 'users', OWNER), {
    displayName: 'Sam Carter', initials: 'SC', localAccountID: 'acc_sam',
    createdAt: Timestamp.fromMillis(1_790_000_000_000), updatedAt: serverTimestamp(),
  }, { merge: true }));
  await assertSucceeds(setDoc(doc(fs, 'users', OWNER, 'private', 'contact'), { phone: '+919800000000', updatedAt: serverTimestamp() }));
  await assertFails(getDoc(doc(db(env, STRANGER), 'users', OWNER, 'private', 'contact')));
  await assertSucceeds(setDoc(doc(fs, 'teams', `${OWNER}_t1`), {
    ownerAccountID: OWNER, memberAccountIDs: [], name: 'Rangers', shortName: 'RAN', colorHex: '#F97316',
    playerIDs: ['p1'], localID: 't1', updatedAt: serverTimestamp(),
  }));
  await assertSucceeds(setDoc(doc(fs, 'players', `${OWNER}_p1`), {
    ownerAccountID: OWNER, displayName: 'Aarav Sharma', initials: 'AS', isJunior: true, localID: 'p1',
    role: 'batter', battingHand: 'RIGHT', updatedAt: serverTimestamp(),
  }));
});

test('a new match can carry its squads (ids and team names, no player names)', async () => {
  const fs = db(env, OWNER);
  await assertSucceeds(setDoc(doc(fs, 'matches', 'm1'), matchDoc({ teams: squads, createdAt: serverTimestamp(), updatedAt: serverTimestamp() })));
  await assertFails(setDoc(doc(fs, 'matches', 'm2'), matchDoc({ teams: 'Rangers v Strikers' })));
  await assertFails(setDoc(doc(fs, 'matches', 'm3'), matchDoc({ teams: [...squads, ...squads, ...squads] })));
});

test('undo and reset entries are ordinary appended events', async () => {
  await seedMatch(env, 'm1', { lastSeq: 2 });
  const fs = db(env, SCORER);
  await assertSucceeds(appendEvent(fs, 'm1', 3, SCORER, { type: 'undo', payload: {}, summary: summaryDoc(3) }));
  await assertSucceeds(appendEvent(fs, 'm1', 4, SCORER, {
    type: 'reset', payload: { events: [{ type: 'toss', winner: 't_a', decision: 'bat' }] }, summary: summaryDoc(4),
  }));
});

// ---------- The live summary ----------

test('a scorer writes the live summary with each event', async () => {
  await seedMatch(env, 'm1', { lastSeq: 1 });
  await assertSucceeds(appendEvent(db(env, SCORER), 'm1', 2, SCORER, { summary: summaryDoc(2) }));
  await assertSucceeds(appendEvent(db(env, OWNER), 'm1', 3, OWNER, { summary: summaryDoc(3) }));
});

test('the summary must describe exactly the events up to lastSeq', async () => {
  await seedMatch(env, 'm1', { lastSeq: 1 });
  await assertFails(appendEvent(db(env, SCORER), 'm1', 2, SCORER, { summary: summaryDoc(1) }));
  await assertFails(appendEvent(db(env, SCORER), 'm1', 2, SCORER, { summary: summaryDoc(5) }));
});

test('the summary has a fixed shape: no names, numbers or extra keys', async () => {
  await seedMatch(env, 'm1', { lastSeq: 1 });
  const fs = db(env, SCORER);
  await assertFails(appendEvent(fs, 'm1', 2, SCORER, { summary: summaryDoc(2, { players: ['Aarav Sharma'] }) }));
  await assertFails(appendEvent(fs, 'm1', 2, SCORER, { summary: summaryDoc(2, { phone: '+919800000000' }) }));
  await assertFails(appendEvent(fs, 'm1', 2, SCORER, { summary: 'Rangers 2-0' }));
});

test('a scorer cannot change the summary without an event', async () => {
  await seedMatch(env, 'm1', { lastSeq: 1, summary: summaryDoc(1) });
  await assertFails(updateDoc(doc(db(env, SCORER), 'matches', 'm1'), { summary: summaryDoc(1, { status: 'finished' }) }));
});

test('the owner edits details while a summary is in place', async () => {
  await seedMatch(env, 'm1', { lastSeq: 1, summary: summaryDoc(1) });
  await assertSucceeds(updateDoc(doc(db(env, OWNER), 'matches', 'm1'), { title: 'Final', teams: squads, updatedAt: serverTimestamp() }));
});

// ---------- Scorers and the follow link ----------

test('a scorer can switch the follow link on (at most 7 days) and off', async () => {
  await seedMatch(env, 'm1');
  const ref = doc(db(env, SCORER), 'matches', 'm1');
  await assertSucceeds(updateDoc(ref, { follow: { enabled: true, expiresAt: hoursFromNow(24) }, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(ref, { follow: { enabled: true, expiresAt: hoursFromNow(24 * 8) } }));
  await assertSucceeds(updateDoc(ref, { follow: { enabled: false }, updatedAt: serverTimestamp() }));
});

test('switching the link is all a scorer can do with it: no other field rides along', async () => {
  await seedMatch(env, 'm1');
  await assertFails(updateDoc(doc(db(env, SCORER), 'matches', 'm1'),
    { follow: { enabled: true, expiresAt: hoursFromNow(2) }, title: 'Mine now' }));
  await assertFails(updateDoc(doc(db(env, SCORER), 'matches', 'm1'),
    { follow: { enabled: true, expiresAt: hoursFromNow(2) }, scorerAccountIDs: [SCORER, STRANGER] }));
  await assertFails(updateDoc(doc(db(env, STRANGER), 'matches', 'm1'), { follow: { enabled: true, expiresAt: hoursFromNow(2) } }));
});

// ---------- What a follow link reads ----------

async function seedLiveMatch(id, follow) {
  await seedMatch(env, id, { lastSeq: 3, teams: squads, summary: summaryDoc(3), follow });
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'matches', id, 'lineup', 'p1'), { publicName: 'AS', isJunior: true, nameConsent: false, teamID: 't_a' });
  });
}

test('signed out, a live link reads the match with its summary, the events in seq order and the line-up', async () => {
  await seedLiveMatch('m1', { enabled: true, expiresAt: hoursFromNow(24) });
  const fs = db(env, null);
  const match = await assertSucceeds(getDoc(doc(fs, 'matches', 'm1')));
  if (match.data().summary.seq !== 3) throw new Error('summary missing');
  await assertSucceeds(getDocs(query(collection(fs, 'matches', 'm1', 'events'), orderBy('seq'))));
  await assertSucceeds(getDocs(collection(fs, 'matches', 'm1', 'lineup')));
});

test('an expired or switched-off link reads nothing: match, events or line-up', async () => {
  await seedLiveMatch('expired', { enabled: true, expiresAt: hoursFromNow(-1) });
  await seedLiveMatch('off', { enabled: false });
  for (const id of ['expired', 'off']) {
    const fs = db(env, null);
    await assertFails(getDoc(doc(fs, 'matches', id)));
    await assertFails(getDocs(query(collection(fs, 'matches', id, 'events'), orderBy('seq'))));
    await assertFails(getDocs(collection(fs, 'matches', id, 'lineup')));
  }
});

test('a follower can never write, even while the link is live', async () => {
  await seedLiveMatch('m1', { enabled: true, expiresAt: hoursFromNow(24) });
  await assertFails(appendEvent(db(env, STRANGER), 'm1', 4, STRANGER, { summary: summaryDoc(4) }));
  await assertFails(updateDoc(doc(db(env, null), 'matches', 'm1'), { title: 'x' }));
  await assertFails(setDoc(doc(db(env, STRANGER), 'matches', 'm1', 'lineup', 'p1'), { publicName: 'Aarav Sharma', isJunior: true }));
});

// ---------- Deleting ----------

test('the owner deletes a match and its line-up in one batch; its events stay, unreadable', async () => {
  await seedLiveMatch('m1', { enabled: true, expiresAt: hoursFromNow(24) });
  const fs = db(env, OWNER);
  const batch = writeBatch(fs);
  batch.delete(doc(fs, 'matches', 'm1', 'lineup', 'p1'));
  batch.delete(doc(fs, 'matches', 'm1'));
  await assertSucceeds(batch.commit());
  await assertFails(deleteDoc(doc(fs, 'matches', 'm1', 'events', '1')));
  await assertFails(getDocs(collection(db(env, null), 'matches', 'm1', 'events')));
  await assertFails(getDocs(collection(fs, 'matches', 'm1', 'events')));
});

// ---------- What the Expo app's account deletion runs (mobile/src/data/cloudFirestore.ts) ----------

test('delete account, step by step as the Expo app runs it, then the live link and data are gone', async () => {
  await seedLiveMatch('m1', { enabled: true, expiresAt: hoursFromNow(24) });
  const fs = db(env, OWNER);
  await assertSucceeds(setDoc(doc(fs, 'users', OWNER), { displayName: 'Sam Carter', initials: 'SC', localAccountID: 'acc_sam', createdAt: Timestamp.now(), updatedAt: serverTimestamp() }));
  await assertSucceeds(setDoc(doc(fs, 'users', OWNER, 'private', 'contact'), { phone: '+919800000000' }));
  await assertSucceeds(setDoc(doc(fs, 'teams', `${OWNER}_t1`), { ownerAccountID: OWNER, memberAccountIDs: [], name: 'Rangers', localID: 't1', updatedAt: serverTimestamp() }));
  await assertSucceeds(setDoc(doc(fs, 'players', `${OWNER}_p1`), { ownerAccountID: OWNER, displayName: 'Aarav Sharma', initials: 'AS', isJunior: true, localID: 'p1', bowlingStyle: 'rightArmFast', updatedAt: serverTimestamp() }));

  // 1. Owned matches: the line-up in batches, then the match document on its own.
  const owned = await assertSucceeds(getDocs(query(collection(fs, 'matches'), where('ownerAccountID', '==', OWNER))));
  for (const m of owned.docs) {
    const lineup = await assertSucceeds(getDocs(collection(fs, 'matches', m.id, 'lineup')));
    const batch = writeBatch(fs);
    lineup.docs.forEach((p) => batch.delete(p.ref));
    await assertSucceeds(batch.commit());
    await assertSucceeds(deleteDoc(m.ref));
  }
  // 2. Teams and players, 3. private docs, 4. the profile.
  for (const name of ['teams', 'players']) {
    const docs = await assertSucceeds(getDocs(query(collection(fs, name), where('ownerAccountID', '==', OWNER))));
    const batch = writeBatch(fs);
    docs.docs.forEach((d) => batch.delete(d.ref));
    await assertSucceeds(batch.commit());
  }
  const priv = await assertSucceeds(getDocs(collection(fs, 'users', OWNER, 'private')));
  const batch = writeBatch(fs);
  priv.docs.forEach((d) => batch.delete(d.ref));
  await assertSucceeds(batch.commit());
  await assertSucceeds(deleteDoc(doc(fs, 'users', OWNER)));

  // The live link stops at once, for followers and for the remaining scorer.
  await assertFails(getDoc(doc(db(env, null), 'matches', 'm1')));
  await assertFails(getDocs(collection(db(env, null), 'matches', 'm1', 'lineup')));
  await assertFails(getDoc(doc(db(env, SCORER), 'matches', 'm1')));
  await env.withSecurityRulesDisabled(async (ctx) => {
    const left = await getDocs(collection(ctx.firestore(), 'matches', 'm1', 'lineup'));
    if (!left.empty) throw new Error('line-up left behind');
    if ((await getDoc(doc(ctx.firestore(), 'users', OWNER))).exists()) throw new Error('profile left behind');
  });
});

test('a scorer cannot run the owner\'s deletion on a shared match', async () => {
  await seedLiveMatch('m1', { enabled: true, expiresAt: hoursFromNow(24) });
  const fs = db(env, SCORER);
  await assertFails(deleteDoc(doc(fs, 'matches', 'm1', 'lineup', 'p1')));
  await assertFails(deleteDoc(doc(fs, 'matches', 'm1')));
});
