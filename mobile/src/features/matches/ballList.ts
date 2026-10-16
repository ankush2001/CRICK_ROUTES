import { deliveries, replay, type Delivery, type Match, type MatchState } from "@crick-routes/core/src/scoring/match";

/** One over in the ball list: who bowled it, what it cost, and its balls in order. */
export interface OverGroup {
  /** 1-based, as on the scorecard. */
  over: number;
  bowler: string | null;
  runs: number;
  wickets: number;
  balls: Delivery[];
}

/** An innings' balls grouped by over (wides and no-balls stay in the over they were bowled in). */
export function ballsByOver(match: Match, innings: number): OverGroup[] {
  const state = replay(match),
    overs = state.innings[innings]?.overs ?? [];
  const groups: OverGroup[] = [];
  for (const d of deliveries(match)) {
    if (d.innings !== innings) continue;
    let g = groups.at(-1);
    if (!g || g.over !== d.over) {
      const o = overs[d.over - 1];
      g = { over: d.over, bowler: o?.bowler ?? d.bowler, runs: o?.runs ?? 0, wickets: o?.wickets ?? 0, balls: [] };
      groups.push(g);
    }
    g.balls.push(d);
  }
  return groups;
}

/**
 * The bowler preselected for the next over: whoever bowled the over before last (bowlers
 * usually alternate ends), when the rules allow it; otherwise the first eligible bowler. Core's
 * `eligibleBowlers` already applies the over limit and the no-consecutive-overs rule.
 */
export function usualNextBowler(state: MatchState): string | null {
  const inn = state.innings.at(-1),
    eligible = state.eligibleBowlers;
  if (!inn || !eligible.length) return null;
  const bowled = inn.overs.filter((o) => o.balls.length);
  const twoBack = bowled.at(-2)?.bowler;
  return twoBack && eligible.includes(twoBack) ? twoBack : eligible[0];
}

/** "ACE Player 3": the placeholder names /first-match and Quick match give unnamed players. */
export const isPlaceholderName = (name: string) => /^[A-Z0-9]{1,3} Player \d+$/.test(name.trim());
