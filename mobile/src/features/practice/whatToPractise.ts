import { evaluatePatterns } from "@crick-routes/core/src/analysis/patterns";
import type { AnalysisResult } from "@crick-routes/core/src/analysis";
import { dismissals, type DismissalLinkRecord } from "@crick-routes/core/src/scoring/dismissals";
import type { Match } from "@crick-routes/core/src/scoring/types";
import { plural } from "../../design/format";

/**
 * "What to practise" (cycle 4c, usability panel #1): the top focus areas for one batter, built
 * only from facts already recorded on this phone:
 *  - analysed net sessions (real, never simulated): detected focus-area patterns, with the
 *    number of balls, the sample size and the domain's confidence level;
 *  - scored dismissals: a way of getting out that repeats in the recent innings, with how many.
 * Every number in the text is a count taken from those inputs; nothing is estimated here.
 * Pure, so the card's states and wording are unit-tested.
 */
export interface PractiseSession {
  id: string;
  batterId?: string;
  result: AnalysisResult;
}

export type FocusItem =
  | {
      kind: "nets";
      id: string;
      title: string;
      /** "Head falls to off side in 9 of 15 balls". */
      evidence: string;
      hits: number;
      sampleSize: number;
      confidence: "HIGH" | "MEDIUM" | "LOW";
      sessionId: string;
      sessionDate: string;
      /** Balls to watch, in the session. */
      evidenceIds: string[];
      drill?: { id: string; title: string };
      recommendation?: string;
    }
  | {
      kind: "matches";
      id: string;
      title: string;
      /** "3 of your last 5 outs: caught". */
      evidence: string;
      count: number;
      of: number;
      howOut: string;
      /** Net clips already linked to these dismissals (the evidence to watch). */
      linkedClips: number;
    };

export interface Practise {
  state: "empty" | "nets" | "matches" | "both";
  items: FocusItem[];
  /** How much was looked at, for the honest caption. */
  sessionsUsed: number;
  dismissalsUsed: number;
}

const howOutWords: Record<string, string> = {
  bowled: "bowled",
  caught: "caught",
  caughtBehind: "caught behind",
  lbw: "LBW",
  runOut: "run out",
  stumped: "stumped",
  hitWicket: "hit wicket",
  obstructingField: "obstructing the field",
};

/** Dismissals looked at, and how many must share a mode before it's called a focus. */
export const recentOuts = 5;
export const repeatAtLeast = 2;
export const minOuts = 3;
/** Net sessions looked at (most recent first). */
export const recentSessions = 3;

export function whatToPractise(input: {
  /** The batter, or undefined for sessions not linked to anyone ("your" unlinked sessions). */
  playerId?: string;
  sessions: readonly PractiseSession[];
  matches: readonly Match[];
  links?: readonly DismissalLinkRecord[];
  /** "your" on Home for the phone's own player, or the player's name on a profile. */
  owner?: "you" | string;
  max?: number;
}): Practise {
  const { playerId, max = 3 } = input;
  const yourWords = !input.owner || input.owner === "you";

  // Nets: real sessions for this batter (or unlinked ones), most recent first.
  const sessions = input.sessions
    .filter((s) => !s.result.engine.isSimulated && (playerId ? s.batterId === playerId : !s.batterId))
    .sort((a, b) => b.result.createdAt.localeCompare(a.result.createdAt))
    .slice(0, recentSessions);
  const nets = new Map<string, Extract<FocusItem, { kind: "nets" }>>();
  for (const s of sessions)
    for (const p of evaluatePatterns(s.result))
      if (p.status === "detected" && p.kind === "FOCUS_AREA" && !nets.has(p.id))
        nets.set(p.id, {
          kind: "nets",
          id: `nets:${p.id}`,
          title: p.title,
          evidence: `${p.title} in ${p.evidenceIds.length} of ${plural(p.sampleSize, "ball")}`,
          hits: p.evidenceIds.length,
          sampleSize: p.sampleSize,
          confidence: p.confidence as "HIGH" | "MEDIUM" | "LOW",
          sessionId: s.id,
          sessionDate: s.result.createdAt,
          evidenceIds: p.evidenceIds,
          ...(p.drill ? { drill: { id: p.drill.id, title: p.drill.title } } : {}),
          ...(p.recommendation ? { recommendation: p.recommendation } : {}),
        });
  const confidenceRank = { HIGH: 0, MEDIUM: 1, LOW: 2 };
  const netItems = [...nets.values()].sort(
    (a, b) => confidenceRank[a.confidence] - confidenceRank[b.confidence] || b.hits / b.sampleSize - a.hits / a.sampleSize,
  );

  // Matches: this batter's most recent dismissals (retirements are excluded by core).
  const outs = playerId
    ? input.matches
        .flatMap((m) => {
          try {
            return dismissals(m);
          } catch {
            return [];
          }
        })
        .filter((d) => d.batterID === playerId)
        .sort((a, b) => b.date.localeCompare(a.date) || b.key.eventIndex - a.key.eventIndex)
        .slice(0, recentOuts)
    : [];
  const matchItems: Extract<FocusItem, { kind: "matches" }>[] = [];
  if (outs.length >= minOuts) {
    const counts = new Map<string, typeof outs>();
    for (const d of outs) counts.set(d.howOut, [...(counts.get(d.howOut) ?? []), d]);
    for (const [howOut, list] of [...counts].sort((a, b) => b[1].length - a[1].length))
      if (list.length >= repeatAtLeast) {
        const words = howOutWords[howOut] ?? howOut;
        const linked = (input.links ?? []).filter((l) =>
          list.some((d) => d.key.matchID === l.key.matchID && d.key.eventIndex === l.key.eventIndex),
        );
        matchItems.push({
          kind: "matches",
          id: `matches:${howOut}`,
          title: `Getting out ${words}`,
          evidence: `${list.length} of ${yourWords ? "your" : "their"} last ${outs.length} outs: ${words}`,
          count: list.length,
          of: outs.length,
          howOut,
          linkedClips: linked.reduce((n, l) => n + l.clips.length, 0),
        });
      }
  }

  // Interleave so both kinds of evidence show when they exist; nets first (it has a drill).
  const items: FocusItem[] = [];
  for (let i = 0; items.length < max && (i < netItems.length || i < matchItems.length); i++) {
    if (netItems[i]) items.push(netItems[i]!);
    if (items.length < max && matchItems[i]) items.push(matchItems[i]!);
  }
  const hasNets = items.some((x) => x.kind === "nets"),
    hasMatches = items.some((x) => x.kind === "matches");
  return {
    state: hasNets && hasMatches ? "both" : hasNets ? "nets" : hasMatches ? "matches" : "empty",
    items,
    sessionsUsed: sessions.length,
    dismissalsUsed: outs.length,
  };
}

/** Which batters have something to show, newest activity first (for the Home chooser). */
export function practiseCandidates(
  sessions: readonly PractiseSession[],
  matches: readonly Match[],
): string[] {
  const seen = new Map<string, string>();
  for (const s of sessions)
    if (s.batterId && !s.result.engine.isSimulated) {
      const at = s.result.createdAt;
      if ((seen.get(s.batterId) ?? "") < at) seen.set(s.batterId, at);
    }
  for (const m of matches) {
    let outs: ReturnType<typeof dismissals> = [];
    try {
      outs = dismissals(m);
    } catch {
      /* unreadable match: skipped */
    }
    for (const d of outs) if ((seen.get(d.batterID) ?? "") < d.date) seen.set(d.batterID, d.date);
  }
  return [...seen].sort((a, b) => b[1].localeCompare(a[1])).map(([id]) => id);
}
