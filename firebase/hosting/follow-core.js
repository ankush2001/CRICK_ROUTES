// The live follow page's logic, with no browser or Firebase code, so it's tested in Node
// (firebase/tests/web.test.js). The score itself is never worked out here: the scorer's phone
// replays the ball-by-ball events through CRScoring and writes the result as `summary` on the
// match document with every ball. This file only turns that summary into words, taking names
// from the line-up, where juniors are always initials (decisions #7 and #9).

const MATCH_ID = /^[A-Za-z0-9]{12,40}$/;

/** The cloud match id from a follow link (`?m=<id>`), or null. */
export function matchIdFromUrl(href) {
  let url;
  try { url = new URL(href); } catch { return null; }
  const id = url.searchParams.get('m') ?? url.pathname.split('/').filter(Boolean).pop() ?? '';
  return MATCH_ID.test(id) ? id : null;
}

function millis(value) {
  if (value == null) return null;
  if (typeof value === 'number') return value;
  if (typeof value.toMillis === 'function') return value.toMillis();  // Firestore Timestamp
  if (value instanceof Date) return value.getTime();
  if (typeof value.seconds === 'number') return value.seconds * 1000;
  return null;
}

/** 'live' while the link is on and not past its expiry; otherwise 'expired'. */
export function linkState(match, nowMs) {
  const follow = match?.follow;
  const expires = millis(follow?.expiresAt);
  if (!follow || follow.enabled !== true || expires == null || nowMs >= expires) return 'expired';
  return 'live';
}

/** "Link works until 3 Oct, 18:30" (in the viewer's time zone). */
export function expiryText(match, locale = undefined, timeZone = undefined) {
  const expires = millis(match?.follow?.expiresAt);
  if (expires == null) return '';
  const when = new Intl.DateTimeFormat(locale, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit', timeZone })
    .format(new Date(expires));
  return `Link works until ${when}`;
}

/** A player's public name from the line-up (initials unless an adult agreed to their name). */
export function nameOf(lineup, id) {
  if (!id) return '—';
  const name = lineup?.[id]?.publicName;
  return typeof name === 'string' && name.length > 0 ? name : 'Player';
}

export function teamName(match, teamId) {
  const squad = (match?.teams ?? []).find((t) => t.id === teamId);
  return squad?.name ?? match?.teamNames?.[teamId] ?? 'Team';
}

function teamShort(match, teamId) {
  const squad = (match?.teams ?? []).find((t) => t.id === teamId);
  return squad?.shortName || teamName(match, teamId);
}

/** "c AS b RK", "lbw b RK", "run out (AS)", "not out", like the app's scorecard. */
export function dismissalText(batter, lineup) {
  const out = batter?.out;
  if (!out) return batter?.rh ? 'retired hurt' : 'not out';
  const bowler = out.by ? nameOf(lineup, out.by) : '—';
  const fielder = out.f ? nameOf(lineup, out.f) : null;
  switch (out.k) {
    case 'bowled': return `b ${bowler}`;
    case 'caught':
      if (out.f && out.f === out.by) return `c & b ${bowler}`;
      return fielder ? `c ${fielder} b ${bowler}` : `caught b ${bowler}`;
    case 'lbw': return `lbw b ${bowler}`;
    case 'runOut': return fielder ? `run out (${fielder})` : 'run out';
    case 'stumped': return fielder ? `st ${fielder} b ${bowler}` : `stumped b ${bowler}`;
    case 'hitWicket': return `hit wicket b ${bowler}`;
    case 'retiredOut': return 'retired out';
    case 'obstructingField': return 'obstructing the field';
    default: return 'out';
  }
}

/** "Need 23 off 14 balls" for a chase in progress, "Target 133" once it's over, else null. */
export function chaseText(innings, summary) {
  if (innings?.target == null) return null;
  if (innings.complete) return `Target ${innings.target}`;
  const ballsLeft = Math.max(0, (summary?.oversPerInnings ?? 0) * (summary?.ballsPerOver ?? 6) - (innings.balls ?? 0));
  const need = Math.max(0, innings.target - (innings.runs ?? 0));
  return `Need ${need} off ${ballsLeft} ${ballsLeft === 1 ? 'ball' : 'balls'}`;
}

/**
 * Everything the page shows, as plain data. `match` is the match document, `lineup` maps
 * player id → line-up document.
 */
export function scoreboard(match, lineup, nowMs) {
  const state = linkState(match, nowMs);
  const summary = match?.summary;
  const board = {
    state,
    title: match?.title || `${teamName(match, match?.config?.teamA)} v ${teamName(match, match?.config?.teamB)}`,
    expiry: expiryText(match),
    status: 'Waiting for the first ball',
    result: null,
    innings: [],
    current: null,
    thisOver: [],
  };
  if (state !== 'live') return board;
  if (!summary || summary.status === 'unreadable') {
    board.status = summary ? 'The score is being updated' : 'Waiting for the first ball';
    return board;
  }
  board.result = summary.result ?? null;
  board.status = summary.status === 'finished' ? 'Finished' : summary.status === 'setup' ? 'Not started yet' : 'Live';
  board.innings = (summary.innings ?? []).map((inn) => ({
    team: teamName(match, inn.batting),
    short: teamShort(match, inn.batting),
    score: `${inn.runs}-${inn.wickets}`,
    overs: inn.overs,
    chase: chaseText(inn, summary),
    extras: inn.extras ? `Extras ${inn.extras.wd + inn.extras.nb + inn.extras.b + inn.extras.lb} (wd ${inn.extras.wd}, nb ${inn.extras.nb}, b ${inn.extras.b}, lb ${inn.extras.lb})` : '',
    batters: (inn.batters ?? []).map((b) => ({
      name: nameOf(lineup, b.p), runs: b.r, balls: b.b, fours: b.f4, sixes: b.s6, how: dismissalText(b, lineup),
      onStrike: summary.status === 'live' && b.p === summary.striker && !inn.complete,
    })),
    bowlers: (inn.bowlers ?? []).map((w) => ({ name: nameOf(lineup, w.p), figures: `${w.o}-${w.m}-${w.r}-${w.w}` })),
  }));
  const last = (summary.innings ?? []).at(-1);
  if (summary.status === 'live' && last && !last.complete) {
    const line = (id) => (last.batters ?? []).find((b) => b.p === id);
    const bat = (id) => id && { name: nameOf(lineup, id), runs: line(id)?.r ?? 0, balls: line(id)?.b ?? 0 };
    const bowler = (last.bowlers ?? []).find((w) => w.p === summary.bowler);
    board.current = {
      striker: bat(summary.striker),
      nonStriker: bat(summary.nonStriker),
      bowler: summary.bowler ? { name: nameOf(lineup, summary.bowler), figures: bowler ? `${bowler.o}-${bowler.m}-${bowler.r}-${bowler.w}` : '' } : null,
    };
    board.thisOver = Array.isArray(summary.thisOver) ? summary.thisOver.map(String) : [];
  }
  return board;
}

/**
 * What a match snapshot from Firestore means. Offline, Firestore answers from its cache: a
 * document it has never seen then reads as "doesn't exist", which isn't the same as a link that
 * expired or was turned off (the server refuses those). So:
 * - 'match': there's data from the server to show;
 * - 'offline': there's data, but from the cache (the last score received, maybe stale);
 * - 'waiting': nothing yet and no answer from the server: keep waiting, don't say "expired";
 * - 'gone': the server says there's no such match (or it was deleted).
 */
export function snapshotKind(exists, fromCache) {
  if (exists) return fromCache ? 'offline' : 'match';
  return fromCache ? 'waiting' : 'gone';
}
