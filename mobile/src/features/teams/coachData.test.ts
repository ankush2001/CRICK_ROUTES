import { describe, it, expect } from "vitest";
import { record, type Match, type MatchEvent } from "@crick-routes/core/src/scoring/match";
import { careerStats } from "@crick-routes/core/src/scoring/stats";
import type { StoredMatch } from "../../data/matchRepository";
import { createMatch } from "../matches/matchSetup";
import { careerWheel, teamMatches, topPerformers } from "./coachData";

function started(id: string, date: string, format: "standard" | "box" = "standard"): Match {
  let m = createMatch({
    id,
    date,
    teams: [
      { id: "a", name: "Aces", shortName: "AC" },
      { id: "b", name: "Bees", shortName: "BE" },
    ],
    overs: 2,
    playersPerSide: 3,
    format,
    lineups: [
      ["p1", "p2", "p3"].map((id) => ({ id, name: `Player ${id}` })),
      ["q1", "q2", "q3"].map((id) => ({ id, name: `Player ${id}` })),
    ],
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
const balls = (m: Match, ...events: Omit<Extract<MatchEvent, { type: "ball" }>, "type">[]) =>
  events.reduce((x, e) => record(x, { type: "ball", ...e }), m);
const cover = { angleDeg: 58, distance: "boundary" as const, type: "drive" as const };
const leg = { angleDeg: -60, distance: "inner" as const, type: "flick" as const };

describe("career wagon wheel", () => {
  it("collects one batter's placed shots across matches and leaves out balls with no direction", () => {
    const one = started("m1", "2026-10-01T10:00:00Z"),
      striker = one.teams[0].playerIDs[0];
    // A placed four, an unplaced two, then a placed single (strike rotates after it).
    const m1 = balls(one, { batRuns: 4, isBoundary: true, shot: cover }, { batRuns: 2 }, { batRuns: 1, shot: leg });
    const m2 = balls(started("m2", "2026-10-08T10:00:00Z"), { batRuns: 2, shot: leg });
    const wheel = careerWheel([m1, m2], striker, "standard");
    expect(wheel.shots.map((s) => s.runs)).toEqual([4, 1, 2]);
    expect(wheel.matches).toBe(2);
    // Runs on the wheel never exceed what the scorecard says the batter scored.
    const wheelRuns = wheel.shots.reduce((n, s) => n + s.runs, 0);
    expect(wheelRuns).toBe(7);
    expect(careerStats([m1, m2], striker, "standard").batting.runs).toBe(9);
  });
  it("is empty for a batter with no placed shots", () => {
    const m = balls(started("m1", "2026-10-01T10:00:00Z"), { batRuns: 4, isBoundary: true });
    expect(careerWheel([m], m.teams[0].playerIDs[0], "all")).toEqual({ shots: [], matches: 0, skippedMatchIds: [] });
  });
  it("follows the format filter the same way career statistics do", () => {
    const std = balls(started("s", "2026-10-01T10:00:00Z"), { batRuns: 4, isBoundary: true, shot: cover });
    const box = balls(started("x", "2026-10-02T10:00:00Z", "box"), { batRuns: 1, shot: leg });
    const p = std.teams[0].playerIDs[0];
    expect(box.teams[0].playerIDs[0]).toBe(p);
    expect(careerWheel([std, box], p, "standard").shots.map((s) => s.runs)).toEqual([4]);
    expect(careerWheel([std, box], p, "houseRules").shots.map((s) => s.runs)).toEqual([1]);
    expect(careerWheel([std, box], p, "all").shots).toHaveLength(2);
  });
});

describe("team view data", () => {
  const stored = (m: Match): StoredMatch => ({ match: m, revision: 1 });
  it("lists the team's matches newest first and skips other teams' matches", () => {
    const older = started("old", "2026-10-01T10:00:00Z"),
      newer = started("new", "2026-10-09T10:00:00Z");
    const other = { ...started("other", "2026-10-10T10:00:00Z") };
    other.config = { ...other.config, teamA: "x", teamB: "y" };
    expect(teamMatches([stored(older), stored(other), stored(newer)], "a").map((r) => r.match.config.id)).toEqual([
      "new",
      "old",
    ]);
  });
  it("ranks the squad by runs and wickets from the team's scored balls", () => {
    const m = balls(started("m1", "2026-10-01T10:00:00Z"), { batRuns: 4, isBoundary: true }, { batRuns: 1 }, { batRuns: 6, isBoundary: true });
    const [p1, p2] = m.teams[0].playerIDs;
    const team = { ...m.teams[0] };
    const top = topPerformers(team, m.players, [stored(m)]);
    expect(top.matches).toBe(1);
    expect(top.runs.map((r) => [r.player.id, r.value])).toEqual([
      [p2, 6],
      [p1, 5],
    ]);
    // Nobody in this squad bowled, so no wicket-takers are invented.
    expect(top.wickets).toEqual([]);
  });
});
