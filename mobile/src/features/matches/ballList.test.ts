import { describe, it, expect } from "vitest";
import { record, replay, type Match, type MatchEvent } from "@crick-routes/core/src/scoring/match";
import { createMatch } from "./matchSetup";
import { ballsByOver, isPlaceholderName, usualNextBowler } from "./ballList";

function started(opts: { overs?: number; maxOversPerBowler?: number; bowlers?: number } = {}): Match {
  let m = createMatch({
    id: "m1",
    date: "2026-10-16T00:00:00Z",
    teams: [
      { id: "a", name: "Aces", shortName: "AC" },
      { id: "b", name: "Bees", shortName: "BE" },
    ],
    overs: opts.overs ?? 6,
    playersPerSide: opts.bowlers ?? 3,
    format: "standard",
    maxOversPerBowler: opts.maxOversPerBowler,
  });
  m = record(m, { type: "toss", winner: "a", decision: "bat" });
  return record(m, {
    type: "startInnings",
    batting: "a",
    striker: m.teams[0].playerIDs[0],
    nonStriker: m.teams[0].playerIDs[1],
    bowler: m.teams[1].playerIDs[0],
  });
}
const play = (m: Match, ...events: MatchEvent[]) => events.reduce((x, e) => record(x, e), m);
const dots = (n: number): MatchEvent[] => Array.from({ length: n }, () => ({ type: "ball", batRuns: 0 }));

describe("the ball list", () => {
  it("groups an innings by over, keeping extras in their over, with runs and the bowler", () => {
    let m = started();
    const [b1, b2] = m.teams[1].playerIDs;
    m = play(m, { type: "ball", batRuns: 4, isBoundary: true }, { type: "ball", extra: "wide" }, ...dots(5));
    m = play(m, { type: "newBowler", player: b2 }, { type: "ball", batRuns: 1 });
    const groups = ballsByOver(m, 0);
    expect(groups.map((g) => [g.over, g.bowler, g.runs, g.balls.length])).toEqual([
      [1, b1, 5, 7],
      [2, b2, 1, 1],
    ]);
    expect(groups[0].balls.map((d) => d.label)).toEqual(["0.1", "0.2", "0.2", "0.3", "0.4", "0.5", "0.6"]);
    expect(ballsByOver(m, 1)).toEqual([]);
  });
});

describe("the next bowler", () => {
  it("preselects the bowler from two overs ago", () => {
    let m = started();
    const [b1, b2, b3] = m.teams[1].playerIDs;
    m = play(m, ...dots(6), { type: "newBowler", player: b2 }, ...dots(6));
    expect(usualNextBowler(replay(m))).toBe(b1);
    m = play(m, { type: "newBowler", player: b3 }, ...dots(6));
    expect(usualNextBowler(replay(m))).toBe(b2);
  });
  it("never offers the bowler who just bowled (no consecutive overs)", () => {
    let m = started();
    const b1 = m.teams[1].playerIDs[0];
    m = play(m, ...dots(6));
    const state = replay(m);
    expect(state.eligibleBowlers).not.toContain(b1);
    expect(usualNextBowler(state)).not.toBe(b1);
  });
  it("respects the overs-per-bowler limit when picking the usual bowler", () => {
    let m = started({ maxOversPerBowler: 1 });
    const [b1, b2] = m.teams[1].playerIDs;
    m = play(m, ...dots(6), { type: "newBowler", player: b2 }, ...dots(6));
    const state = replay(m);
    expect(state.eligibleBowlers).not.toContain(b1);
    expect(state.eligibleBowlers).not.toContain(b2);
    expect(usualNextBowler(state)).toBe(m.teams[1].playerIDs[2]);
  });
});

describe("placeholder names", () => {
  it("recognises the names Quick match and the first-match flow make up", () => {
    expect(isPlaceholderName("ACE Player 3")).toBe(true);
    expect(isPlaceholderName("BE Player 11")).toBe(true);
    expect(isPlaceholderName("Kohli")).toBe(false);
    expect(isPlaceholderName("Player 3")).toBe(false);
  });
});
