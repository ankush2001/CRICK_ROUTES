import { clone, deliveries, type Ball, type Match, type MatchEvent } from "@crick-routes/core/src/scoring/match";
import { shotPlacement, type ShotPlacement } from "@crick-routes/core/src/scoring/shots";
import type { ShotPrompt } from "../../data/preferencesRepository";
import type { WheelShot } from "../../components/wagonWheelText";

/** The ball the "Where did it go?" sheet is for. It is recorded already, so the pad never waits. */
export interface ShotRequest {
  eventIndex: number;
  batter: string;
  runs: number;
  boundary: boolean;
}

export const shotPromptWords: Record<ShotPrompt, string> = {
  off: "Off",
  boundaries: "Boundaries only",
  every: "Every scoring shot",
};

/**
 * Whether the sheet opens after this ball. Only runs off the bat count (a dot, a wide or byes
 * never ask), and box-cricket wall hits never ask (the wall key already says where it went).
 */
export function asksForShot(mode: ShotPrompt, ball: Ball): boolean {
  if (mode === "off" || ball.extra === "wide" || ball.wall || ball.wicket?.kind === "retiredOut") return false;
  if (!(ball.batRuns ?? 0)) return false;
  return mode === "every" || !!ball.isBoundary;
}

/** The request for the ball just recorded at the end of `match`, or null when it isn't asked. */
export function shotRequestFor(match: Match, recorded: MatchEvent, mode: ShotPrompt): ShotRequest | null {
  if (recorded.type !== "ball" || !asksForShot(mode, recorded)) return null;
  const eventIndex = match.events.length - 1,
    d = deliveries(match).find((x) => x.eventIndex === eventIndex);
  if (!d) return null;
  return {
    eventIndex,
    batter: d.striker,
    runs: d.ball.batRuns ?? 0,
    boundary: !!d.ball.isBoundary,
  };
}

/**
 * Sets (or with `null` clears) where the ball at `eventIndex` went. A placement never changes
 * the score, so nothing is replayed and no correction is added (the ball isn't marked Edited).
 * Returns null, changing nothing, unless that event is a ball the striker could have hit: not a
 * wide and not a retirement. On a corrected ball the placement goes on the latest correction of
 * it, since that is the ball replay uses.
 *
 * Mirrors Swift `Match.setShot(_:forEventAt:)` (CRScoring/Shot.swift). Core TS has no `setShot`
 * yet; this belongs in `packages/core/src/scoring/shots.ts` (Omar's area).
 */
export function setShot(match: Match, eventIndex: number, shot: ShotPlacement | null): Match | null {
  const recorded = match.events[eventIndex];
  if (!recorded || recorded.type !== "ball" || recorded.wicket?.kind === "retiredOut") return null;
  const placed = shot ? shotPlacement(shot) : null;
  const withShot = (ball: Ball): Ball => {
    const { shot: _old, ...rest } = ball;
    return placed ? { ...rest, shot: placed } : rest;
  };
  const next = clone(match);
  for (let i = next.events.length - 1; i > eventIndex; i--) {
    const e = next.events[i];
    if (e.type === "correction" && e.edit === "ball" && e.target === eventIndex) {
      if (e.ball.extra === "wide") return null;
      next.events[i] = { ...e, ball: withShot(e.ball) };
      return next;
    }
  }
  if (recorded.extra === "wide") return null;
  next.events[eventIndex] = { ...withShot(recorded), type: "ball" } as MatchEvent;
  return next;
}

/** Every placed ball in the match, with who faced it and the over label. */
export function wheelShots(match: Match): WheelShot[] {
  return deliveries(match).flatMap((d) =>
    d.ball.shot && d.ball.wicket?.kind !== "retiredOut"
      ? [
          {
            eventIndex: d.eventIndex,
            innings: d.innings,
            label: d.label,
            batter: d.striker,
            bowler: d.bowler,
            runs: d.ball.batRuns ?? 0,
            isBoundary: !!d.ball.isBoundary,
            wicket: d.ball.wicket?.kind ?? null,
            shot: shotPlacement(d.ball.shot),
          },
        ]
      : [],
  );
}
