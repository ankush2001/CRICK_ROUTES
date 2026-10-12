import { deflateSync, inflateSync, strToU8, strFromU8 } from "fflate";
import Ajv2020 from "ajv/dist/2020";
import schema from "../../../../contract/scoring/match.schema.json";
import { decodeMatch } from "./match";
import {
  type Match,
  type MatchEvent,
  type ScoringTeam,
  type ScoringPlayer,
  type Ball,
  type Wicket,
  normalBall,
} from "./types";
import { shotPlacement, type ShotDistance, type StrokeType } from "./shots";

export interface TeamShare {
  team: ScoringTeam;
  players: ScoringPlayer[];
}
export interface HandoverInfo {
  fromAccountID?: string | null;
  issuedAt: string;
}
export type SharePayload =
  | ({ kind: "team" } & TeamShare)
  | { kind: "match"; match: Match }
  | { kind: "handover"; match: Match; info: HandoverInfo };
export class ShareCodeError extends Error {
  constructor(public code: string) {
    super(code);
    this.name = "ShareCodeError";
  }
}
function fail(code = "malformed"): never {
  throw new ShareCodeError(code);
}
const PREFIX = "crickroutes://import?";
export const QR_CAPACITY = 2953,
  MAX_PASTE_LENGTH = 400_000,
  MAX_BODY_BYTES = 4_000_000;
const alphabet =
  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
function base64(bytes: Uint8Array): string {
  let out = "";
  for (let i = 0; i < bytes.length; i += 3) {
    const n =
      (bytes[i] << 16) | ((bytes[i + 1] ?? 0) << 8) | (bytes[i + 2] ?? 0);
    out += alphabet[(n >>> 18) & 63] + alphabet[(n >>> 12) & 63];
    if (i + 1 < bytes.length) out += alphabet[(n >>> 6) & 63];
    if (i + 2 < bytes.length) out += alphabet[n & 63];
  }
  return out;
}
function unbase64(text: string): Uint8Array {
  if (!/^[A-Za-z0-9_-]*$/.test(text) || text.length % 4 === 1) fail();
  const out = new Uint8Array(Math.floor((text.length * 3) / 4));
  let bits = 0,
    acc = 0,
    at = 0;
  for (const char of text) {
    acc = (acc << 6) | alphabet.indexOf(char);
    bits += 6;
    if (bits >= 8) {
      bits -= 8;
      out[at++] = (acc >>> bits) & 255;
    }
  }
  if (bits && acc & ((1 << bits) - 1)) fail();
  return out;
}
export function crc32(bytes: Uint8Array): string {
  let c = 0xffffffff;
  for (const b of bytes) {
    c ^= b;
    for (let i = 0; i < 8; i++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  }
  return ((c ^ 0xffffffff) >>> 0).toString(16).padStart(8, "0");
}
const checksum = (kind: string, data: string) =>
  crc32(strToU8(`1|${kind}|${data}`));
const ajv = new Ajv2020({ strict: false });
const teamCheck = ajv.compile({
  $defs: schema.$defs,
  $ref: "#/$defs/ScoringTeam",
});
const playerCheck = ajv.compile({
  $defs: schema.$defs,
  $ref: "#/$defs/ScoringPlayer",
});
function teamShare(value: unknown, trim = false): TeamShare {
  if (!value || typeof value !== "object") fail();
  const v = value as TeamShare;
  if (!teamCheck(v.team) || !Array.isArray(v.players)) fail();
  const players = v.players.map((p) =>
    trim
      ? {
          id: p.id,
          name: p.name,
          ...(p.role != null ? { role: p.role } : {}),
          ...(p.battingHand != null ? { battingHand: p.battingHand } : {}),
          ...(p.bowlingStyle != null ? { bowlingStyle: p.bowlingStyle } : {}),
        }
      : p,
  );
  if (
    players.some((p) => !playerCheck(p)) ||
    new Set(players.map((p) => p.id)).size !== players.length
  )
    fail();
  const selected = v.team.playerIDs.map(
    (id) => players.find((p) => p.id === id) ?? fail(),
  );
  return { team: JSON.parse(JSON.stringify(v.team)), players: selected };
}
const extras = { wide: "w", noBall: "n", bye: "b", legBye: "l" } as const;
const wickets = {
  bowled: "b",
  caught: "c",
  lbw: "l",
  runOut: "r",
  stumped: "s",
  hitWicket: "h",
  retiredOut: "o",
  obstructingField: "f",
} as const;
const distances = { inner: "i", outer: "o", boundary: "b" } as const;
const strokes = {
  drive: "dr",
  cut: "ct",
  pull: "pu",
  hook: "hk",
  flick: "fl",
  glance: "gl",
  sweep: "sw",
  reverseSweep: "rs",
  loft: "lo",
  defence: "de",
  edge: "ed",
  other: "ot",
} as const;
const walls = { sideWall: "s", backWall: "k", roof: "r" } as const;
function reverse<T extends Record<string, string>>(
  map: T,
  value: string,
): keyof T {
  return (Object.keys(map).find((k) => map[k] === value) as keyof T) ?? fail();
}
export interface CompactMatch {
  config: Match["config"];
  teams: ScoringTeam[];
  players: ScoringPlayer[];
  ids: string[];
  ev: string;
  handover?: HandoverInfo | null;
}
export function compactMatch(
  input: Match,
  handover?: HandoverInfo,
): CompactMatch {
  const match = decodeMatch(input),
    ids: string[] = [];
  const ref = (id: string) => {
    let i = ids.indexOf(id);
    if (i < 0) {
      i = ids.length;
      ids.push(id);
    }
    return i;
  };
  const team = (id: string) =>
    id === match.config.teamA
      ? "a"
      : id === match.config.teamB
        ? "b"
        : fail("unencodable");
  const tokens = match.events.map((e) => {
    switch (e.type) {
      case "toss":
        return `T${team(e.winner)}${e.decision === "bat" ? "t" : "l"}`;
      case "startInnings":
        return `S${team(e.batting)}${ref(e.striker)},${ref(e.nonStriker)},${ref(e.bowler)}`;
      case "newBatter":
        return `N${ref(e.player)}`;
      case "newBowler":
        return `O${ref(e.player)}`;
      case "retiredHurt":
        return `R${ref(e.player)}`;
      case "swapStrike":
        return "X";
      case "endInnings":
        return "E";
      case "correction": {
        const { type, ...correction } = e;
        return "C" + base64(strToU8(JSON.stringify(correction)));
      }
      case "ball": {
        let t = `B${e.batRuns ?? 0}`;
        if (e.extra) t += `x${extras[e.extra]}${e.extraRuns ?? 0}`;
        else if (e.extraRuns) t += `x-${e.extraRuns}`;
        if (e.isBoundary) t += "!";
        if (e.wicket) {
          t += `W${wickets[e.wicket.kind]}${ref(e.wicket.batter)}`;
          if (e.wicket.fielder) t += `,${ref(e.wicket.fielder)}`;
        }
        if (e.shot) {
          const s = shotPlacement(e.shot);
          t += `@${s.angleDeg},${distances[s.distance]}`;
          if (s.type) t += `,${strokes[s.type]}`;
        }
        if (e.wall) t += `#${walls[e.wall]}`;
        return t;
      }
    }
  });
  return {
    config: match.config,
    teams: match.teams,
    players: match.players,
    ids,
    ev: tokens.join(" "),
    handover: handover ?? null,
  };
}
class Cursor {
  private at = 0;
  constructor(private token: string) {}
  get done() {
    return this.at >= this.token.length;
  }
  get peek() {
    return this.token[this.at];
  }
  char() {
    return this.token[this.at++] ?? fail();
  }
  expect(value: string) {
    if (this.char() !== value) fail();
  }
  int() {
    const raw = /^-?\d{1,9}/.exec(this.token.slice(this.at))?.[0] ?? fail();
    this.at += raw.length;
    return Number(raw);
  }
}
export function expandMatch(value: unknown): Match {
  if (!value || typeof value !== "object") fail();
  const v = value as CompactMatch;
  if (
    !v.config ||
    !Array.isArray(v.ids) ||
    v.ids.some((p) => typeof p !== "string") ||
    typeof v.ev !== "string"
  )
    fail();
  const team = (code: string) =>
    code === "a" ? v.config.teamA : code === "b" ? v.config.teamB : fail();
  const player = (index: number) => v.ids[index] ?? fail();
  const events = v.ev
    .split(" ")
    .filter(Boolean)
    .map((token): MatchEvent => {
      const s = new Cursor(token),
        head = s.char();
      let e: MatchEvent;
      switch (head) {
        case "T": {
          const winner = team(s.char()),
            decision = s.char();
          if (decision !== "t" && decision !== "l") fail();
          e = {
            type: "toss",
            winner,
            decision: decision === "t" ? "bat" : "bowl",
          };
          break;
        }
        case "S": {
          const batting = team(s.char()),
            striker = player(s.int());
          s.expect(",");
          const nonStriker = player(s.int());
          s.expect(",");
          e = {
            type: "startInnings",
            batting,
            striker,
            nonStriker,
            bowler: player(s.int()),
          };
          break;
        }
        case "N":
        case "O":
        case "R":
          e = {
            type:
              head === "N"
                ? "newBatter"
                : head === "O"
                  ? "newBowler"
                  : "retiredHurt",
            player: player(s.int()),
          };
          break;
        case "X":
          e = { type: "swapStrike" };
          break;
        case "E":
          e = { type: "endInnings" };
          break;
        case "C": {
          const c = JSON.parse(strFromU8(unbase64(token.slice(1))));
          return { ...c, type: "correction" };
        }
        case "B": {
          const b: Ball = normalBall({ batRuns: s.int() });
          while (!s.done) {
            switch (s.char()) {
              case "x": {
                const code = s.char();
                if (code !== "-") b.extra = reverse(extras, code);
                b.extraRuns = s.int();
                break;
              }
              case "!":
                b.isBoundary = true;
                break;
              case "W": {
                const kind = reverse(wickets, s.char());
                const w: Wicket = {
                  kind,
                  batter: player(s.int()),
                  fielder: null,
                };
                if (s.peek === ",") {
                  s.char();
                  w.fielder = player(s.int());
                }
                b.wicket = w;
                break;
              }
              case "@": {
                const angleDeg = s.int();
                s.expect(",");
                const distance = reverse(distances, s.char()) as ShotDistance;
                let type: StrokeType | null = null;
                if (s.peek === ",") {
                  s.char();
                  const code = s.char() + s.char();
                  type =
                    (Object.keys(strokes).find(
                      (k) => strokes[k as StrokeType] === code,
                    ) as StrokeType) ?? "other";
                }
                b.shot = shotPlacement({ angleDeg, distance, type });
                break;
              }
              case "#":
                b.wall = reverse(walls, s.char());
                break;
              default:
                fail();
            }
          }
          e = { ...b, type: "ball" };
          break;
        }
        default:
          return fail();
      }
      if (!s.done) fail();
      return e;
    });
  return decodeMatch({
    config: v.config,
    teams: v.teams,
    players: v.players,
    events,
  });
}
export function encodeShare(
  payload: SharePayload,
  maxLength: number | null = QR_CAPACITY,
): string {
  const body =
    payload.kind === "team"
      ? teamShare(payload, true)
      : compactMatch(
          payload.match,
          payload.kind === "handover" ? payload.info : undefined,
        );
  const bytes = strToU8(JSON.stringify(body));
  if (bytes.length > MAX_BODY_BYTES) fail("tooLarge");
  const data = base64(deflateSync(bytes, { level: 6 }));
  const code = `${PREFIX}v=1&k=${payload.kind}&d=${data}&c=${checksum(payload.kind, data)}`;
  if (
    code.length > MAX_PASTE_LENGTH ||
    (maxLength !== null && code.length > maxLength)
  )
    fail("tooLarge");
  return code;
}
export function decodeShare(text: string): SharePayload {
  text = text.trim();
  if (!text.startsWith(PREFIX)) fail("notACrickRoutesCode");
  if (text.length > MAX_PASTE_LENGTH) fail("tooLarge");
  const fields = new Map<string, string>();
  for (const pair of text.slice(PREFIX.length).split("&")) {
    const split = pair.indexOf("=");
    if (split < 1) fail();
    const key = pair.slice(0, split),
      value = pair.slice(split + 1);
    if (!value || fields.has(key)) fail();
    fields.set(key, value);
  }
  const version = fields.get("v");
  if (!version || !/^\d+$/.test(version)) fail();
  if (Number(version) !== 1) fail("unsupportedVersion");
  const kind = fields.get("k"),
    data = fields.get("d"),
    check = fields.get("c");
  if (!kind || !data || !check) fail();
  if (check.toLowerCase() !== checksum(kind, data)) fail("checksumMismatch");
  if (!["team", "match", "handover"].includes(kind)) fail("unknownKind");
  try {
    // Fixed output buffer bounds memory for highly compressed oversized payloads. One extra byte detects overflow.
    const bytes = inflateSync(unbase64(data), {
      out: new Uint8Array(MAX_BODY_BYTES + 1),
    });
    if (bytes.length > MAX_BODY_BYTES) fail("tooLarge");
    const body = JSON.parse(strFromU8(bytes));
    if (kind === "team") return { kind, ...teamShare(body) };
    const match = expandMatch(body);
    if (kind === "match") return { kind, match };
    const info = body.handover;
    if (
      !info ||
      typeof info.issuedAt !== "string" ||
      !Number.isFinite(Date.parse(info.issuedAt)) ||
      (info.fromAccountID != null && typeof info.fromAccountID !== "string")
    )
      fail();
    return { kind: "handover", match, info };
  } catch (error) {
    if (error instanceof ShareCodeError) throw error;
    return fail();
  }
}
export function planTeamImport(
  share: TeamShare,
  roster: ScoringPlayer[],
  teams: ScoringTeam[],
  targetId: string | null,
  newTeamId: () => string,
) {
  const incoming = teamShare(share),
    target = targetId ? teams.find((t) => t.id === targetId) : undefined;
  if (targetId && !target) fail("unknownTeam");
  const key = (name: string) => name.toLowerCase().replace(/\s/g, "");
  const matched: Record<string, string> = {},
    newPlayers: ScoringPlayer[] = [],
    order: string[] = [];
  for (const p of incoming.players) {
    const existing =
      roster.find((r) => r.id === p.id) ??
      (target
        ? roster.find(
            (r) =>
              target.playerIDs.includes(r.id) && key(r.name) === key(p.name),
          )
        : undefined);
    if (existing) {
      matched[p.id] = existing.id;
      order.push(existing.id);
    } else {
      newPlayers.push(p);
      order.push(p.id);
    }
  }
  const team = target
    ? { ...target, playerIDs: [...new Set([...target.playerIDs, ...order])] }
    : {
        ...incoming.team,
        id: teams.some((t) => t.id === incoming.team.id)
          ? newTeamId()
          : incoming.team.id,
        playerIDs: [...new Set(order)],
      };
  return { team, newPlayers, matched };
}
