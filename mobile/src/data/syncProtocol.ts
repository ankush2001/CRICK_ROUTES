import { decodeMatch, replay } from "@crick-routes/core/src/scoring/match";
import type { Match, MatchEvent } from "@crick-routes/core/src/scoring/types";
import { initialsOf } from "./privacy";
export type Fields = Record<string, unknown>;
export type RemoteOperation =
  | { kind: "append"; event: MatchEvent }
  | { kind: "undo" }
  | { kind: "reset"; events: MatchEvent[] };
export interface RemoteEvent {
  seq: number;
  type: string;
  payload: Fields;
  clientEventID?: string;
}
const stable = (x: unknown): string =>
  JSON.stringify(x, (_k, v) =>
    v && typeof v === "object" && !Array.isArray(v)
      ? Object.fromEntries(
          Object.entries(v).sort(([a], [b]) => a.localeCompare(b)),
        )
      : v,
  );
export const sameEvents = (a: MatchEvent[], b: MatchEvent[]) =>
  stable(a) === stable(b);
export function diffEvents(
  old: MatchEvent[],
  next: MatchEvent[],
): RemoteOperation[] {
  let n = 0;
  while (
    n < old.length &&
    n < next.length &&
    stable(old[n]) === stable(next[n])
  )
    n++;
  const undos = old.length - n;
  if (undos > 2) return [{ kind: "reset", events: next }];
  return [
    ...Array.from({ length: undos }, (): RemoteOperation => ({ kind: "undo" })),
    ...next
      .slice(n)
      .map((event): RemoteOperation => ({ kind: "append", event })),
  ];
}
export function applyOperation(
  events: MatchEvent[],
  op: RemoteOperation,
): MatchEvent[] {
  return op.kind === "append"
    ? [...events, op.event]
    : op.kind === "undo"
      ? events.slice(0, -1)
      : op.events;
}
/**
 * Initials for a follow link: the same letters as PDFs and share codes (`initialsOf`), without
 * spaces. The rules accept only A–Z here, so names in other scripts fall back to Latin letters
 * in the name, else "X".
 */
export function initials(name: string) {
  const shared = initialsOf(name).replace(/ /g, "");
  return /^[A-Z]{1,3}$/.test(shared) ? shared : latinInitials(name);
}
function latinInitials(name: string) {
  return (
    name
      .normalize("NFKD")
      .replace(/[\u0300-\u036f]/g, "")
      .split(/[^A-Za-z']+/)
      // A leading apostrophe ("'Ace") would make initials the rules reject (^[A-Z]...).
      .map((w) => w.replace(/^'+/, ""))
      .filter(Boolean)
      .map((w) => w[0])
      .slice(0, 3)
      .join("")
      .toUpperCase() || "X"
  );
}
function publicEvent(event: MatchEvent): Fields {
  const out = { ...event } as Fields;
  if (event.type === "correction") {
    delete out.by;
    if (event.byName) out.byName = initials(event.byName);
  }
  return JSON.parse(JSON.stringify(out)) as Fields;
}
export function eventPayload(op: RemoteOperation): Fields {
  return op.kind === "append"
    ? publicEvent(op.event)
    : op.kind === "reset"
      ? { events: op.events.map(publicEvent) }
      : {};
}
export const operationType = (op: RemoteOperation) =>
  op.kind === "append" ? op.event.type : op.kind;
export function decodeOperation(event: RemoteEvent): RemoteOperation {
  if (event.type === "undo") return { kind: "undo" };
  if (event.type === "reset") {
    if (!Array.isArray(event.payload.events))
      throw new Error("Unreadable reset operation");
    return { kind: "reset", events: event.payload.events as MatchEvent[] };
  }
  if (event.payload.type !== event.type)
    throw new Error("Unreadable event type");
  return { kind: "append", event: event.payload as MatchEvent };
}
export function matchDetails(match: Match, uid: string): Fields {
  const {
    ownerAccountID: owner,
    scorerAccountIDs: scorers,
    ...config
  } = match.config;
  void owner;
  void scorers;
  return {
    ownerAccountID: uid,
    scorerAccountIDs: [],
    title: match.teams
      .map((t) => t.name)
      .join(" v ")
      .slice(0, 120),
    status: status(match),
    config,
    teamNames: Object.fromEntries(match.teams.map((t) => [t.id, t.name])),
    teams: match.teams,
    schemaVersion: 1,
  };
}
function status(match: Match) {
  const state = replay(match);
  return state.result ? "finished" : state.innings.length ? "live" : "setup";
}
export function lineup(match: Match) {
  return Object.fromEntries(
    match.players.map((p) => [
      p.id,
      {
        publicName: initials(p.name),
        isJunior: true,
        nameConsent: false,
        ...(match.teams.find((t) => t.playerIDs.includes(p.id))
          ? { teamID: match.teams.find((t) => t.playerIDs.includes(p.id))!.id }
          : {}),
      },
    ]),
  );
}
export function matchSummary(match: Match, seq: number) {
  const s = replay(match);
  return {
    v: 1,
    seq,
    status: status(match),
    result: s.result,
    oversPerInnings: match.config.oversPerInnings,
    ballsPerOver: match.config.ballsPerOver ?? 6,
    innings: s.innings.map((i) => ({
      batting: i.battingTeam,
      bowling: i.bowlingTeam,
      runs: i.runs,
      wickets: i.wickets,
      balls: i.legalBalls,
      overs: i.oversText,
      target: i.target,
      complete: i.isComplete,
      extras: {
        wd: i.extras.wides,
        nb: i.extras.noBalls,
        b: i.extras.byes,
        lb: i.extras.legByes,
      },
      batters: i.batting.map((b) => ({
        p: b.player,
        r: b.runs,
        b: b.balls,
        f4: b.fours,
        s6: b.sixes,
        rh: b.retiredHurt,
        out: b.dismissal
          ? { k: b.dismissal, f: b.fielder, by: b.dismissedBy }
          : null,
      })),
      bowlers: i.bowling.map((b) => ({
        p: b.player,
        o: b.oversText,
        m: b.maidens,
        r: b.runs,
        w: b.wickets,
      })),
    })),
    striker: s.striker,
    nonStriker: s.nonStriker,
    bowler: s.bowler,
    thisOver: (s.innings.at(-1)?.overs.at(-1)?.balls ?? []).map((b) =>
      b.wicket
        ? "W"
        : b.extra === "wide"
          ? `${1 + (b.extraRuns ?? 0)}wd`
          : b.extra === "noBall"
            ? `${1 + (b.batRuns ?? 0) + (b.extraRuns ?? 0)}nb`
            : String((b.batRuns ?? 0) + (b.extraRuns ?? 0)),
    ),
  };
}
/**
 * The web follow link for a cloud match: `<base>/follow?m=<id>`. `base` is
 * EXPO_PUBLIC_FOLLOW_BASE_URL when set (for example a custom domain), else the project's
 * default Hosting site. Links shared before the page moved (`<base>/?m=<id>`) keep working:
 * the site forwards them to /follow (firebase/hosting/assets/boot.js).
 */
export function followLink(
  id: string,
  base: unknown,
  projectId: string | undefined,
): string {
  const clean = parseFollowID(id);
  let root =
    typeof base === "string" && base.trim()
      ? base.trim()
      : projectId
        ? `https://${projectId}.web.app`
        : "";
  if (!root)
    throw new Error("The live follow site isn't configured in this build.");
  if (!/^https:\/\/[^/?#\s]+(\/[^?#\s]*)?$/.test(root))
    throw new Error("The live follow site address must start with https://.");
  root = root.replace(/\/+$/, "");
  if (root.endsWith("/follow")) root = root.slice(0, -"/follow".length);
  return `${root}/follow?m=${clean}`;
}
/**
 * What a match snapshot means to someone following it. Offline, Firestore answers from its
 * cache, and a match it has never seen reads as missing: that's "waiting", not an expired link.
 * The server's answer for a deleted, expired or switched-off link is a permission error.
 */
export function followSnapshotState(
  exists: boolean,
  fromCache: boolean,
): "match" | "offline" | "waiting" | "gone" {
  if (exists) return fromCache ? "offline" : "match";
  return fromCache ? "waiting" : "gone";
}
export function parseFollowID(text: string) {
  let id = text.trim();
  if (!/^[A-Za-z0-9]{12,40}$/.test(id)) {
    try {
      const u = new URL(id);
      id =
        u.searchParams.get("m") ??
        u.searchParams.get("match") ??
        u.pathname.split("/").filter(Boolean).at(-1) ??
        "";
    } catch {
      throw new Error("Paste a valid follow link or cloud match ID.");
    }
  }
  if (!/^[A-Za-z0-9]{12,40}$/.test(id))
    throw new Error("Paste a valid follow link or cloud match ID.");
  return id;
}
export function rebuildCloudMatch(
  doc: Fields,
  people: { id: string; fields: Fields }[],
  log: RemoteEvent[],
): Match {
  const seq = doc.lastSeq;
  if (!Number.isSafeInteger(seq) || Number(seq) < 0)
    throw new Error("Unreadable cloud sequence");
  const ordered = [...log].sort((a, b) => a.seq - b.seq);
  if (
    ordered.length < Number(seq) ||
    ordered.slice(0, Number(seq)).some((e, i) => e.seq !== i + 1)
  )
    throw new Error("Cloud event history is incomplete.");
  const events = ordered
    .slice(0, Number(seq))
    .map(decodeOperation)
    .reduce(applyOperation, [] as MatchEvent[]);
  const teams = doc.teams as Match["teams"];
  if (!Array.isArray(teams)) throw new Error("Unreadable cloud teams");
  const ids = [...new Set(teams.flatMap((t) => t.playerIDs))];
  const names = new Map(people.map((p) => [p.id, p.fields.publicName]));
  return decodeMatch({
    config: {
      ...(doc.config as object),
      ownerAccountID: `cloud:${doc.ownerAccountID}`,
      scorerAccountIDs: ((doc.scorerAccountIDs ?? []) as string[]).map(
        (id) => `cloud:${id}`,
      ),
    },
    teams,
    players: ids.map((id) => ({
      id,
      name: typeof names.get(id) === "string" ? names.get(id) : id,
    })),
    events,
  });
}
/** Escaping is injective: imported IDs containing slashes must not overwrite other roster rows. */
export function rosterDocumentID(uid: string, localId: string): string {
  if (!uid || uid.includes("/") || !localId)
    throw new Error("Invalid roster identity.");
  const id = `${uid}_${encodeURIComponent(localId)}`;
  if (id.length > 1500)
    throw new Error("This imported roster ID is too long for cloud storage.");
  return id;
}
