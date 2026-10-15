// Load test for the scoring + live follow path, against the Firestore EMULATOR with the real
// rules (docs/FIREBASE.md "Load test"). Emulator numbers are not production numbers: the
// emulator is one local Java process, without Firestore's network, replication or limits.
// Use the results to compare changes and catch regressions (a rules change that doubles the
// cost of an append, a denial where there should be none), not to size production.
//
//   npm run load                                  # defaults below
//   SCORERS=20 FOLLOWERS=100 BALLS=60 npm run load
//   CONTENDED=2 npm run load                      # also race two scorers on 2 matches
//   JSON=1 npm run load                           # machine-readable summary on the last line
//
// What it does, per match: the owner creates it through the rules, writes a line-up, turns the
// live link on, then appends BALLS events exactly as the app's sync does (the event and the
// match's lastSeq + live summary in ONE batch). Followers listen signed out, like the two real
// clients: "web" followers listen to the match document and its line-up (firebase/hosting),
// "app" followers to the match, its events ordered by seq, and its line-up (LiveMatchFeed).
// Latency is measured in this one process, so there's no clock skew:
// - append: commit() round trip for one event batch;
// - fan-out: from just before commit() to a follower seeing that lastSeq (or that event).
import { performance } from 'node:perf_hooks';
import { doc, collection, query, orderBy, onSnapshot, setDoc, updateDoc, getDoc, Timestamp, serverTimestamp, setLogLevel } from 'firebase/firestore';
import { makeEnv, db, appendEvent, summaryDoc } from '../tests/helpers.js';

const env = (name, fallback) => Number(process.env[name] ?? fallback);
const CONFIG = {
  scorers: env('SCORERS', 10),        // matches scored at once, one scorer each
  followers: env('FOLLOWERS', 50),    // spread evenly over the matches; half web, half app
  balls: env('BALLS', 30),            // events per match
  contended: env('CONTENDED', 1),     // extra matches where two phones race to append
  paceMs: env('PACE_MS', 0),          // pause between balls per scorer (0 = as fast as it goes)
  players: env('PLAYERS', 11),        // line-up documents per team (two teams)
};

const sentAt = new Map();      // `${matchId}:${seq}` -> performance.now() before commit
const appendMs = [];
const fanoutWebMs = [];
const fanoutAppMs = [];
const followerReads = [];      // per follower: document reads its listeners delivered
let denials = { expected: 0, unexpected: 0 };
let errors = [];

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const pct = (xs, p) => {
  if (xs.length === 0) return NaN;
  const s = [...xs].sort((a, b) => a - b);
  return s[Math.min(s.length - 1, Math.ceil((p / 100) * s.length) - 1)];
};
const fmt = (x) => (Number.isFinite(x) ? +x.toFixed(1) : null);  // null (shown as -) when there's nothing to measure
/** getDoc that retries when the busy emulator makes the SDK report "offline" (the app would
 *  retry too); counts how often it had to. */
let readRetries = 0;
async function readServer(ref) {
  for (let attempt = 1; ; attempt++) {
    try {
      return await getDoc(ref);
    } catch (e) {
      if (e?.code !== 'unavailable' || attempt >= 5) throw e;
      readRetries++;
      await sleep(250 * attempt);
    }
  }
}
const isDenied = (e) => e?.code === 'permission-denied' || /PERMISSION_DENIED/.test(String(e?.message));

// A ball as the app writes it: the event's contract JSON (a typical delivery).
function ballPayload(seq) {
  return {
    type: 'ball', id: `ev_${seq}`, timestamp: '2026-10-14T10:00:00Z',
    ball: { striker: 'pA1', nonStriker: 'pA2', bowler: 'pB1', runs: seq % 6 === 0 ? 4 : seq % 3, extras: null,
      wicket: null, shot: { zone: 'cover', x: 0.42, y: 0.31 } },
  };
}

async function setUpMatch(envRef, matchId, owner, scorers) {
  const fs = db(envRef, owner);
  await setDoc(doc(fs, 'matches', matchId), {
    ownerAccountID: owner, scorerAccountIDs: scorers, lastSeq: 0, title: `Load ${matchId}`, status: 'live',
    config: { oversPerInnings: 20, playersPerSide: CONFIG.players, teamA: 't_a', teamB: 't_b' },
    teamNames: { t_a: 'Rangers', t_b: 'Strikers' },
    teams: [
      { id: 't_a', name: 'Rangers', shortName: 'RAN', colorHex: '#225588', playerIDs: Array.from({ length: CONFIG.players }, (_, i) => `pA${i + 1}`) },
      { id: 't_b', name: 'Strikers', shortName: 'STR', colorHex: '#882222', playerIDs: Array.from({ length: CONFIG.players }, (_, i) => `pB${i + 1}`) },
    ],
    schemaVersion: 1, createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
  });
  for (const team of ['A', 'B']) {
    for (let i = 1; i <= CONFIG.players; i++) {
      await setDoc(doc(fs, 'matches', matchId, 'lineup', `p${team}${i}`),
        { publicName: `${team}${String.fromCharCode(64 + i)}`, isJunior: true, nameConsent: false, teamID: `t_${team.toLowerCase()}` });
    }
  }
  await updateDoc(doc(fs, 'matches', matchId), {
    follow: { enabled: true, expiresAt: Timestamp.fromMillis(Date.now() + 23 * 3600 * 1000) }, updatedAt: serverTimestamp(),
  });
}

/** One phone scoring a match on its own: no denials expected. */
async function score(envRef, matchId, uid) {
  const fs = db(envRef, uid);
  for (let seq = 1; seq <= CONFIG.balls; seq++) {
    const key = `${matchId}:${seq}`;
    const t0 = performance.now();
    sentAt.set(key, t0);
    try {
      await appendEvent(fs, matchId, seq, uid, { payload: ballPayload(seq), summary: summaryDoc(seq), extra: { clientEventID: `dev-${uid}-${seq}` } });
      appendMs.push(performance.now() - t0);
    } catch (e) {
      if (isDenied(e)) denials.unexpected++; else errors.push(`${matchId}#${seq}: ${e.message}`);
      return;
    }
    if (CONFIG.paceMs) await sleep(CONFIG.paceMs);
  }
}

/** Two phones racing on one match. The rules let only one write each number; the loser is
 *  refused, re-reads lastSeq and tries the next number (the app instead stops and asks the user,
 *  but racing keeps the load on). Every refusal here is expected. */
async function race(envRef, matchId, uids) {
  let done = false;
  await Promise.all(uids.map(async (uid) => {
    const fs = db(envRef, uid);
    let seq = 1;
    while (!done) {
      const key = `${matchId}:${seq}`;
      const t0 = performance.now();
      if (!sentAt.has(key)) sentAt.set(key, t0);
      try {
        await appendEvent(fs, matchId, seq, uid, { payload: ballPayload(seq), summary: summaryDoc(seq), extra: { clientEventID: `dev-${uid}-${seq}` } });
        appendMs.push(performance.now() - t0);
        if (seq >= CONFIG.balls) done = true;
        seq++;
      } catch (e) {
        if (!isDenied(e)) { errors.push(`${matchId}#${seq}: ${e.message}`); return; }
        denials.expected++;
        const snap = await readServer(doc(fs, 'matches', matchId));
        seq = (snap.data()?.lastSeq ?? seq) + 1;
        if (seq > CONFIG.balls) done = true;
      }
    }
  }));
}

/** A signed-out follower. Resolves once it has seen the first snapshot, with `stop` and
 *  `caughtUp()` (it has seen all BALLS events). */
function follow(envRef, matchId, kind) {
  const fs = db(envRef, null);
  let reads = 0;
  let seen = 0;        // web: highest lastSeq seen; app: events seen
  const unsubs = [];
  const record = (seq, into) => {
    const t0 = sentAt.get(`${matchId}:${seq}`);
    if (t0 != null) into.push(performance.now() - t0);
  };
  return new Promise((resolve) => {
    unsubs.push(onSnapshot(doc(fs, 'matches', matchId), (snap) => {
      reads++;
      const last = snap.data()?.lastSeq ?? 0;
      if (kind === 'web') for (let s = seen + 1; s <= last; s++) record(s, fanoutWebMs);
      if (kind === 'web') seen = Math.max(seen, last);
      resolve(handle);
    }, (e) => { if (isDenied(e)) denials.unexpected++; else errors.push(`follower ${matchId}: ${e.message}`); resolve(handle); }));
    unsubs.push(onSnapshot(collection(fs, 'matches', matchId, 'lineup'), (snap) => { reads += snap.docChanges().length; }, () => {}));
    if (kind === 'app') {
      unsubs.push(onSnapshot(query(collection(fs, 'matches', matchId, 'events'), orderBy('seq')), (snap) => {
        reads += snap.docChanges().length;
        for (const change of snap.docChanges()) {
          if (change.type === 'added') { record(change.doc.data().seq, fanoutAppMs); seen++; }
        }
      }, (e) => { if (isDenied(e)) denials.unexpected++; else errors.push(`app follower ${matchId}: ${e.message}`); }));
    }
    const handle = {
      stop() { unsubs.forEach((u) => u()); followerReads.push({ kind, reads }); },
      caughtUp: () => seen >= CONFIG.balls,
    };
  });
}

async function main() {
  setLogLevel('silent');  // contended appends are refused on purpose; they're counted, not logged
  const envRef = await makeEnv(`load-${Date.now()}`);
  const solo = Array.from({ length: CONFIG.scorers }, (_, i) => ({ id: `loadSolo${String(i).padStart(12, '0')}`, owner: `uid_owner_${i}` }));
  const raced = Array.from({ length: CONFIG.contended }, (_, i) => ({ id: `loadRace${String(i).padStart(12, '0')}`, owner: `uid_race_owner_${i}`, scorer: `uid_race_scorer_${i}` }));

  const tSetup = performance.now();
  await Promise.all([
    ...solo.map((m) => setUpMatch(envRef, m.id, m.owner, [])),
    ...raced.map((m) => setUpMatch(envRef, m.id, m.owner, [m.scorer])),
  ]);
  const setupMs = performance.now() - tSetup;

  const all = [...solo, ...raced];
  const followers = await Promise.all(Array.from({ length: CONFIG.followers }, (_, i) =>
    follow(envRef, all[i % all.length].id, i % 2 === 0 ? 'web' : 'app')));

  const t0 = performance.now();
  await Promise.all([
    ...solo.map((m) => score(envRef, m.id, m.owner)),
    ...raced.map((m) => race(envRef, m.id, [m.owner, m.scorer])),
  ]);
  const scoringMs = performance.now() - t0;
  // Give followers up to 30 s to receive the last ball (the emulator's listeners can lag).
  const tDrain = performance.now();
  while (performance.now() - tDrain < 30_000 && !followers.every((f) => f.caughtUp())) await sleep(100);
  const drainMs = performance.now() - tDrain;
  const caughtUp = followers.filter((f) => f.caughtUp()).length;
  followers.forEach((f) => f.stop());

  // Every match should end at exactly BALLS events, gap-free (the rules guarantee it).
  let wrongEnds = 0;
  await envRef.withSecurityRulesDisabled(async (ctx) => {
    for (const m of all) {
      const snap = await readServer(doc(ctx.firestore(), 'matches', m.id));
      if (snap.data()?.lastSeq !== CONFIG.balls) wrongEnds++;
    }
  });

  const events = appendMs.length;
  const avgReads = (kind) => {
    const xs = followerReads.filter((f) => f.kind === kind).map((f) => f.reads);
    return xs.length ? xs.reduce((a, b) => a + b, 0) / xs.length : NaN;
  };
  const result = {
    config: CONFIG,
    setupSeconds: +(setupMs / 1000).toFixed(2),
    scoringSeconds: +(scoringMs / 1000).toFixed(2),
    eventsWritten: events,
    eventsPerSecond: +(events / (scoringMs / 1000)).toFixed(1),
    appendMs: { p50: fmt(pct(appendMs, 50)), p95: fmt(pct(appendMs, 95)), p99: fmt(pct(appendMs, 99)), max: fmt(Math.max(...appendMs)) },
    fanoutWebMs: { n: fanoutWebMs.length, p50: fmt(pct(fanoutWebMs, 50)), p95: fmt(pct(fanoutWebMs, 95)) },
    fanoutAppMs: { n: fanoutAppMs.length, p50: fmt(pct(fanoutAppMs, 50)), p95: fmt(pct(fanoutAppMs, 95)) },
    followersCaughtUp: `${caughtUp}/${followers.length}`,
    drainSeconds: +(drainMs / 1000).toFixed(2),
    readsPerFollower: { web: fmt(avgReads('web')), app: fmt(avgReads('app')) },
    ruleDenials: denials,
    matchesNotAtBalls: wrongEnds,
    errors: errors.length,
    readRetries,
  };

  console.log('\nCrick Routes load test (Firestore emulator; not production numbers)');
  console.log(`  ${CONFIG.scorers} solo scorers + ${CONFIG.contended} contended matches (2 scorers), ${CONFIG.followers} followers, ${CONFIG.balls} balls/match, pace ${CONFIG.paceMs} ms`);
  console.log(`  setup ${result.setupSeconds}s; scoring ${result.scoringSeconds}s; ${events} events -> ${result.eventsPerSecond} events/s`);
  console.log(`  append (event + lastSeq/summary batch)  p50 ${result.appendMs.p50 ?? '-'} ms  p95 ${result.appendMs.p95 ?? '-'} ms  p99 ${result.appendMs.p99 ?? '-'} ms  max ${result.appendMs.max ?? '-'} ms`);
  console.log(`  fan-out to web followers (match doc)    p50 ${result.fanoutWebMs.p50 ?? '-'} ms  p95 ${result.fanoutWebMs.p95 ?? '-'} ms  (n=${result.fanoutWebMs.n})`);
  console.log(`  fan-out to app followers (events)       p50 ${result.fanoutAppMs.p50 ?? '-'} ms  p95 ${result.fanoutAppMs.p95 ?? '-'} ms  (n=${result.fanoutAppMs.n})`);
  console.log(`  followers that got every ball: ${result.followersCaughtUp}, ${result.drainSeconds}s after the last append`);
  console.log(`  reads per follower (snapshot docs)      web ${result.readsPerFollower.web ?? '-'}  app ${result.readsPerFollower.app ?? '-'}`);
  console.log(`  rule denials: ${denials.expected} expected (contention), ${denials.unexpected} unexpected`);
  console.log(`  matches not ending at ${CONFIG.balls} events: ${wrongEnds}; other errors: ${errors.length}; read retries (emulator busy): ${readRetries}`);
  for (const e of errors.slice(0, 5)) console.log(`    ${e}`);
  if (process.env.JSON) console.log(JSON.stringify(result));

  await envRef.cleanup();
  // Unexpected denials, errors, a match off its count or a follower that never got the last
  // ball mean the rules, the write path or live following broke.
  process.exit(denials.unexpected || errors.length || wrongEnds || caughtUp < followers.length ? 1 : 0);
}

main().catch((e) => { console.error(e?.stack ?? e); process.exit(1); });
