// The live follow page's logic (hosting/follow-core.js). Plain Node: no emulator or browser
// needed, but it runs with the rules tests in the same Ubuntu CI job.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  matchIdFromUrl, linkState, nameOf, dismissalText, chaseText, scoreboard, expiryText, snapshotKind,
} from '../hosting/follow-core.js';

const NOW = Date.UTC(2026, 9, 1, 12, 0, 0);
const hours = (h) => NOW + h * 3600 * 1000;

const lineup = {
  p1: { publicName: 'AS', isJunior: true, nameConsent: false, teamID: 't_a' },
  p2: { publicName: 'RK', isJunior: true, nameConsent: false, teamID: 't_a' },
  p9: { publicName: 'Vikram Rao', isJunior: false, nameConsent: true, teamID: 't_b' },
  p8: { publicName: 'MJ', isJunior: true, nameConsent: false, teamID: 't_b' },
};

function match(overrides = {}) {
  return {
    title: 'Rangers v Strikers',
    config: { teamA: 't_a', teamB: 't_b', oversPerInnings: 2 },
    teams: [
      { id: 't_a', name: 'Rangers', shortName: 'RAN', playerIDs: ['p1', 'p2'] },
      { id: 't_b', name: 'Strikers', shortName: 'STR', playerIDs: ['p9', 'p8'] },
    ],
    teamNames: { t_a: 'Rangers', t_b: 'Strikers' },
    lastSeq: 9,
    follow: { enabled: true, expiresAt: hours(24) },
    summary: {
      v: 1, seq: 9, status: 'live', result: null, oversPerInnings: 2, ballsPerOver: 6,
      innings: [
        { batting: 't_a', bowling: 't_b', runs: 12, wickets: 1, balls: 12, overs: '2.0', target: null, complete: true,
          extras: { wd: 1, nb: 0, b: 0, lb: 0 },
          batters: [
            { p: 'p1', r: 8, b: 7, f4: 2, s6: 0, rh: false, out: { k: 'caught', f: 'p8', by: 'p9' } },
            { p: 'p2', r: 3, b: 5, f4: 0, s6: 0, rh: false, out: null },
          ],
          bowlers: [{ p: 'p9', o: '2.0', m: 0, r: 12, w: 1 }] },
        { batting: 't_b', bowling: 't_a', runs: 5, wickets: 0, balls: 4, overs: '0.4', target: 13, complete: false,
          extras: { wd: 0, nb: 0, b: 0, lb: 0 },
          batters: [{ p: 'p9', r: 5, b: 3, f4: 1, s6: 0, rh: false, out: null }, { p: 'p8', r: 0, b: 1, f4: 0, s6: 0, rh: false, out: null }],
          bowlers: [{ p: 'p1', o: '0.4', m: 0, r: 5, w: 0 }] },
      ],
      striker: 'p9', nonStriker: 'p8', bowler: 'p1', thisOver: ['4', '•', '1', '•'],
    },
    ...overrides,
  };
}

test('the match id comes from the link and must look like one', () => {
  assert.equal(matchIdFromUrl('https://crick-routes.web.app/?m=AbCdEfGhIjKlMnOpQrSt'), 'AbCdEfGhIjKlMnOpQrSt');
  assert.equal(matchIdFromUrl('https://crick-routes.web.app/m/AbCdEfGhIjKlMnOpQrSt'), 'AbCdEfGhIjKlMnOpQrSt');
  assert.equal(matchIdFromUrl('https://crick-routes.web.app/'), null);
  assert.equal(matchIdFromUrl('https://crick-routes.web.app/?m=../users/x'), null);
  assert.equal(matchIdFromUrl('https://crick-routes.web.app/?m=short'), null);
  assert.equal(matchIdFromUrl('not a url'), null);
});

test('the link is live until it expires or is switched off', () => {
  assert.equal(linkState(match(), NOW), 'live');
  assert.equal(linkState(match(), hours(25)), 'expired');
  assert.equal(linkState(match({ follow: { enabled: false } }), NOW), 'expired');
  assert.equal(linkState(match({ follow: undefined }), NOW), 'expired');
  // Firestore Timestamps work too.
  assert.equal(linkState(match({ follow: { enabled: true, expiresAt: { toMillis: () => hours(1) } } }), NOW), 'live');
  assert.match(expiryText(match(), 'en-GB', 'UTC'), /^Link works until 2 Oct/);
});

test('an expired link shows nothing of the match', () => {
  const board = scoreboard(match(), lineup, hours(48));
  assert.equal(board.state, 'expired');
  assert.deepEqual(board.innings, []);
  assert.equal(board.current, null);
});

test('names come only from the line-up: juniors are initials', () => {
  assert.equal(nameOf(lineup, 'p1'), 'AS');
  assert.equal(nameOf(lineup, 'p9'), 'Vikram Rao', 'an adult who agreed to show their name');
  assert.equal(nameOf(lineup, 'p_missing'), 'Player', 'never a raw id');
  const board = scoreboard(match(), lineup, NOW);
  const names = board.innings.flatMap((i) => [...i.batters, ...i.bowlers].map((p) => p.name));
  assert.deepEqual(names, ['AS', 'RK', 'Vikram Rao', 'Vikram Rao', 'MJ', 'AS']);
});

test('dismissals read like the app scorecard', () => {
  assert.equal(dismissalText({ out: { k: 'caught', f: 'p8', by: 'p9' } }, lineup), 'c MJ b Vikram Rao');
  assert.equal(dismissalText({ out: { k: 'caught', f: 'p9', by: 'p9' } }, lineup), 'c & b Vikram Rao');
  assert.equal(dismissalText({ out: { k: 'bowled', f: null, by: 'p9' } }, lineup), 'b Vikram Rao');
  assert.equal(dismissalText({ out: { k: 'lbw', f: null, by: 'p9' } }, lineup), 'lbw b Vikram Rao');
  assert.equal(dismissalText({ out: { k: 'runOut', f: 'p8', by: null } }, lineup), 'run out (MJ)');
  assert.equal(dismissalText({ out: { k: 'stumped', f: 'p8', by: 'p9' } }, lineup), 'st MJ b Vikram Rao');
  assert.equal(dismissalText({ out: null, rh: true }, lineup), 'retired hurt');
  assert.equal(dismissalText({ out: null, rh: false }, lineup), 'not out');
});

test('a chase says what is needed off how many balls', () => {
  const summary = match().summary;
  assert.equal(chaseText(summary.innings[1], summary), 'Need 8 off 8 balls');
  assert.equal(chaseText({ ...summary.innings[1], balls: 11, runs: 12 }, summary), 'Need 1 off 1 ball');
  assert.equal(chaseText(summary.innings[0], summary), null);
  assert.equal(chaseText({ ...summary.innings[1], complete: true }, summary), 'Target 13');
});

test('the scoreboard shows totals, who is in, and this over', () => {
  const board = scoreboard(match(), lineup, NOW);
  assert.equal(board.state, 'live');
  assert.equal(board.status, 'Live');
  assert.deepEqual(board.innings.map((i) => `${i.team} ${i.score} (${i.overs})`), ['Rangers 12-1 (2.0)', 'Strikers 5-0 (0.4)']);
  assert.equal(board.innings[0].batters[0].how, 'c MJ b Vikram Rao');
  assert.equal(board.innings[0].extras, 'Extras 1 (wd 1, nb 0, b 0, lb 0)');
  assert.deepEqual(board.current.striker, { name: 'Vikram Rao', runs: 5, balls: 3 });
  assert.deepEqual(board.current.bowler, { name: 'AS', figures: '0.4-0-5-0' });
  assert.deepEqual(board.thisOver, ['4', '•', '1', '•']);
  assert.equal(board.innings[1].batters[0].onStrike, true);
});

test('a finished match shows the result and no live panel', () => {
  const m = match();
  m.summary = { ...m.summary, status: 'finished', result: 'Strikers won by 2 wickets (2 balls left)' };
  const board = scoreboard(m, lineup, NOW);
  assert.equal(board.status, 'Finished');
  assert.equal(board.result, 'Strikers won by 2 wickets (2 balls left)');
  assert.equal(board.current, null);
});

test('before the first ball, or while the summary catches up, it says so', () => {
  assert.equal(scoreboard(match({ summary: undefined }), lineup, NOW).status, 'Waiting for the first ball');
  assert.equal(scoreboard(match({ summary: { v: 1, seq: 9, status: 'unreadable' } }), lineup, NOW).status, 'The score is being updated');
});

test('offline, a match the cache has never seen is "waiting", not "expired"', () => {
  assert.equal(snapshotKind(true, false), 'match');
  assert.equal(snapshotKind(true, true), 'offline');   // the last score received, maybe stale
  assert.equal(snapshotKind(false, true), 'waiting');  // no answer from the server yet
  assert.equal(snapshotKind(false, false), 'gone');    // the server says it isn't there
});
