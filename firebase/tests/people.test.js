// Users (and the private phone-number subcollection), teams, players and match line-ups
// (junior-safe names).
import { test, before, after, beforeEach } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, getDoc, getDocs, setDoc, updateDoc, deleteDoc, collection } from 'firebase/firestore';
import { makeEnv, db, seedMatch, hoursFromNow, OWNER, SCORER, STRANGER } from './helpers.js';

let env;
before(async () => { env = await makeEnv('people'); });
after(async () => { await env.cleanup(); });
beforeEach(async () => { await env.clearFirestore(); });

// ---------- users/{uid} ----------

test('you can write and read your own profile, and nobody else can read it', async () => {
  await assertSucceeds(setDoc(doc(db(env, OWNER), 'users', OWNER), { displayName: 'Sam Carter', initials: 'SC', localAccountID: 'acc_1' }));
  await assertSucceeds(getDoc(doc(db(env, OWNER), 'users', OWNER)));
  await assertFails(getDoc(doc(db(env, STRANGER), 'users', OWNER)));
  await assertFails(getDoc(doc(db(env, null), 'users', OWNER)));
  await assertFails(setDoc(doc(db(env, STRANGER), 'users', OWNER), { displayName: 'Hijack' }));
});

test('a phone number or email is refused on the profile itself', async () => {
  await assertFails(setDoc(doc(db(env, OWNER), 'users', OWNER), { displayName: 'Sam', phone: '+919800000000' }));
  await assertFails(setDoc(doc(db(env, OWNER), 'users', OWNER), { displayName: 'Sam', email: 'sam@example.com' }));
});

test('the private subcollection (phone numbers) is owner-only', async () => {
  const mine = doc(db(env, OWNER), 'users', OWNER, 'private', 'contact');
  await assertSucceeds(setDoc(mine, { phoneNumber: '+919800000000' }));
  await assertSucceeds(getDoc(mine));
  await assertFails(getDoc(doc(db(env, STRANGER), 'users', OWNER, 'private', 'contact')));
  await assertFails(getDocs(collection(db(env, STRANGER), 'users', OWNER, 'private')));
  await assertFails(getDoc(doc(db(env, null), 'users', OWNER, 'private', 'contact')));
  await assertFails(setDoc(doc(db(env, STRANGER), 'users', OWNER, 'private', 'contact'), { phoneNumber: '+1' }));
});

test('you can delete your own profile and private data (delete account)', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users', OWNER), { displayName: 'Sam' });
    await setDoc(doc(ctx.firestore(), 'users', OWNER, 'private', 'contact'), { phoneNumber: '+919800000000' });
  });
  await assertFails(deleteDoc(doc(db(env, STRANGER), 'users', OWNER)));
  await assertSucceeds(deleteDoc(doc(db(env, OWNER), 'users', OWNER, 'private', 'contact')));
  await assertSucceeds(deleteDoc(doc(db(env, OWNER), 'users', OWNER)));
});

// ---------- teams ----------

test('teams are private to their owner and members', async () => {
  await assertSucceeds(setDoc(doc(db(env, OWNER), 'teams', 't1'), { ownerAccountID: OWNER, memberAccountIDs: [SCORER], name: 'Rangers' }));
  await assertSucceeds(getDoc(doc(db(env, SCORER), 'teams', 't1')));
  await assertFails(getDoc(doc(db(env, STRANGER), 'teams', 't1')));
  await assertFails(getDoc(doc(db(env, null), 'teams', 't1')));
});

test('only the owner edits a team, and cannot hand it to someone by an edit', async () => {
  await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'teams', 't1'), { ownerAccountID: OWNER, memberAccountIDs: [SCORER], name: 'Rangers' }));
  await assertFails(updateDoc(doc(db(env, SCORER), 'teams', 't1'), { name: 'Mine' }));
  await assertFails(updateDoc(doc(db(env, OWNER), 'teams', 't1'), { ownerAccountID: STRANGER }));
  await assertSucceeds(updateDoc(doc(db(env, OWNER), 'teams', 't1'), { name: 'Riverside Rangers' }));
  await assertFails(setDoc(doc(db(env, STRANGER), 'teams', 't2'), { ownerAccountID: OWNER, name: 'Fake' }));
});

// ---------- players ----------

const player = (o = {}) => ({ ownerAccountID: OWNER, displayName: 'Aarav Sharma', initials: 'AS', isJunior: true, ...o });

test('players are private to the account that owns them', async () => {
  await assertSucceeds(setDoc(doc(db(env, OWNER), 'players', 'p1'), player()));
  await assertSucceeds(getDoc(doc(db(env, OWNER), 'players', 'p1')));
  await assertFails(getDoc(doc(db(env, SCORER), 'players', 'p1')));
  await assertFails(getDoc(doc(db(env, null), 'players', 'p1')));
});

test('a player record never carries a phone number (they stay on the phone that added them)', async () => {
  await assertFails(setDoc(doc(db(env, OWNER), 'players', 'p1'), player({ phone: '+919800000000' })));
  await assertFails(setDoc(doc(db(env, OWNER), 'players', 'p1'), player({ mobile: '9800000000' })));
});

test('a player must say whether they are a junior, with valid initials', async () => {
  const { isJunior, ...noJuniorFlag } = player();
  await assertFails(setDoc(doc(db(env, OWNER), 'players', 'p1'), noJuniorFlag));
  await assertFails(setDoc(doc(db(env, OWNER), 'players', 'p1'), player({ initials: 'Aarav' })));
});

// ---------- matches/{id}/lineup: what a follow link shows ----------

test('a junior is shown by initials only, even with name consent', async () => {
  await seedMatch(env, 'm1');
  const fs = db(env, OWNER);
  await assertSucceeds(setDoc(doc(fs, 'matches', 'm1', 'lineup', 'p1'), { publicName: 'AS', isJunior: true }));
  await assertFails(setDoc(doc(fs, 'matches', 'm1', 'lineup', 'p2'), { publicName: 'Aarav Sharma', isJunior: true }));
  await assertFails(setDoc(doc(fs, 'matches', 'm1', 'lineup', 'p3'), { publicName: 'Aarav Sharma', isJunior: true, nameConsent: true }));
});

test('an adult is shown by initials unless they agreed to show their name', async () => {
  await seedMatch(env, 'm1');
  const fs = db(env, OWNER);
  await assertFails(setDoc(doc(fs, 'matches', 'm1', 'lineup', 'p1'), { publicName: 'Sam Carter', isJunior: false }));
  await assertSucceeds(setDoc(doc(fs, 'matches', 'm1', 'lineup', 'p1'), { publicName: 'SC', isJunior: false }));
  await assertSucceeds(setDoc(doc(fs, 'matches', 'm1', 'lineup', 'p2'), { publicName: 'Sam Carter', isJunior: false, nameConsent: true }));
});

test('a line-up entry cannot smuggle in a phone number or full name field', async () => {
  await seedMatch(env, 'm1');
  const fs = db(env, OWNER);
  await assertFails(setDoc(doc(fs, 'matches', 'm1', 'lineup', 'p1'), { publicName: 'AS', isJunior: true, phone: '+91' }));
  await assertFails(setDoc(doc(fs, 'matches', 'm1', 'lineup', 'p1'), { publicName: 'AS', isJunior: true, displayName: 'Aarav Sharma' }));
});

test('only the owner writes the line-up; scorers and strangers cannot', async () => {
  await seedMatch(env, 'm1');
  await assertFails(setDoc(doc(db(env, SCORER), 'matches', 'm1', 'lineup', 'p1'), { publicName: 'AS', isJunior: true }));
  await assertFails(setDoc(doc(db(env, STRANGER), 'matches', 'm1', 'lineup', 'p1'), { publicName: 'AS', isJunior: true }));
});

test('the line-up is readable through a live follow link and hidden otherwise', async () => {
  await seedMatch(env, 'live', { follow: { enabled: true, expiresAt: hoursFromNow(2) } });
  await seedMatch(env, 'private');
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'matches', 'live', 'lineup', 'p1'), { publicName: 'AS', isJunior: true });
    await setDoc(doc(ctx.firestore(), 'matches', 'private', 'lineup', 'p1'), { publicName: 'AS', isJunior: true });
  });
  await assertSucceeds(getDocs(collection(db(env, null), 'matches', 'live', 'lineup')));
  await assertFails(getDocs(collection(db(env, null), 'matches', 'private', 'lineup')));
});

// ---------- Anything else ----------

test('collections the rules do not name are closed', async () => {
  await assertFails(setDoc(doc(db(env, OWNER), 'anything', 'x'), { a: 1 }));
  await assertFails(getDoc(doc(db(env, OWNER), 'anything', 'x')));
});
