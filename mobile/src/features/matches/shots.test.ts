import { describe, it, expect } from "vitest";
import { record, replay, type Match, type MatchEvent } from "@crick-routes/core/src/scoring/match";
import { createMatch } from "./matchSetup";
import { asksForShot, setShot, shotRequestFor, wheelShots } from "./shots";
import { shotWords, wheelSummary } from "../../components/wagonWheelText";

function started(): Match {
  let m = createMatch({
    id: "m1",
    date: "2026-10-13T00:00:00Z",
    teams: [
      { id: "a", name: "Aces", shortName: "AC" },
      { id: "b", name: "Bees", shortName: "BE" },
    ],
    overs: 2,
    playersPerSide: 3,
    format: "standard",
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

describe("which balls ask where they went", () => {
  const four = { batRuns: 4, isBoundary: true },
    two = { batRuns: 2 };
  it("follows the preference", () => {
    expect(asksForShot("off", four)).toBe(false);
    expect(asksForShot("boundaries", four)).toBe(true);
    expect(asksForShot("boundaries", { batRuns: 6, isBoundary: true })).toBe(true);
    expect(asksForShot("boundaries", two)).toBe(false);
    expect(asksForShot("every", two)).toBe(true);
    expect(asksForShot("every", { batRuns: 1 })).toBe(true);
  });
  it("never asks for a dot, a wide, byes, a wall or a retirement", () => {
    for (const ball of [
      { batRuns: 0 },
      { extra: "wide" as const, extraRuns: 2 },
      { extra: "bye" as const, extraRuns: 2 },
      { batRuns: 2, wall: "sideWall" as const },
      { batRuns: 0, wicket: { kind: "retiredOut" as const, batter: "x" } },
    ])
      expect(asksForShot("every", ball)).toBe(false);
  });
  it("asks for runs off the bat on a no-ball", () => {
    expect(asksForShot("every", { batRuns: 2, extra: "noBall" })).toBe(true);
  });
  it("points at the ball just recorded and the batter who hit it", () => {
    const m = started(),
      striker = m.teams[0].playerIDs[0];
    const event: MatchEvent = { type: "ball", batRuns: 4, isBoundary: true };
    const next = record(m, event);
    expect(shotRequestFor(next, event, "boundaries")).toEqual({
      eventIndex: next.events.length - 1,
      batter: striker,
      runs: 4,
      boundary: true,
    });
    expect(shotRequestFor(next, event, "off")).toBeNull();
    // After a single the strike changes, but the request is still for the striker of that ball.
    const single: MatchEvent = { type: "ball", batRuns: 1 };
    const after = record(next, single);
    expect(shotRequestFor(after, single, "every")?.batter).toBe(striker);
    expect(replay(after).striker).not.toBe(striker);
  });
});

describe("setShot", () => {
  it("annotates a ball without changing the score or adding an event", () => {
    const m = balls(started(), { batRuns: 4, isBoundary: true }, { batRuns: 1 }, { extra: "wide" });
    const before = replay(m);
    const next = setShot(m, 2, cover)!;
    expect(next.events).toHaveLength(m.events.length);
    expect(next.events[2]).toMatchObject({ type: "ball", batRuns: 4, shot: cover });
    // Only the stored ball changes: every number on the scorecard is the same.
    const [was, now] = [before.innings[0], replay(next).innings[0]];
    expect([now.runs, now.wickets, now.legalBalls, now.extras]).toEqual([was.runs, was.wickets, was.legalBalls, was.extras]);
    expect([now.batting, now.bowling]).toEqual([was.batting, was.bowling]);
    expect(replay(next).striker).toBe(before.striker);
    // The original isn't mutated.
    expect(m.events[2]).not.toHaveProperty("shot");
    // It can be cleared again.
    const cleared = setShot(next, 2, null)!;
    expect(cleared.events[2]).not.toHaveProperty("shot");
    expect(wheelShots(cleared)).toEqual([]);
  });
  it("refuses a wide, a non-ball and an index out of range", () => {
    const m = balls(started(), { batRuns: 4, isBoundary: true }, { extra: "wide" });
    expect(setShot(m, 3, cover)).toBeNull();
    expect(setShot(m, 0, cover)).toBeNull();
    expect(setShot(m, 99, cover)).toBeNull();
  });
  it("normalises the placement it stores", () => {
    const m = balls(started(), { batRuns: 2 });
    const next = setShot(m, 2, { angleDeg: 540.4, distance: "outer", type: null })!;
    expect(next.events[2]).toMatchObject({ shot: { angleDeg: 180, distance: "outer", type: null } });
  });
  it("puts the placement on the latest correction of a corrected ball", () => {
    const m = balls(started(), { batRuns: 2 }, { batRuns: 0 });
    const corrected = record(m, {
      type: "correction",
      edit: "ball",
      target: 2,
      at: "2026-10-13T00:00:00Z",
      ball: { batRuns: 3 },
    });
    const next = setShot(corrected, 2, { angleDeg: -100, distance: "outer", type: "pull" })!;
    expect(next.events[2]).not.toHaveProperty("shot");
    expect(next.events.at(-1)).toMatchObject({ type: "correction", ball: { batRuns: 3, shot: { angleDeg: -100 } } });
    expect(wheelShots(next)).toMatchObject([{ eventIndex: 2, runs: 3, label: "0.1" }]);
  });
});

describe("wagon wheel words", () => {
  it("lists placed shots with the batter and over", () => {
    const m = started(),
      [first, second] = m.teams[0].playerIDs;
    const next = balls(
      m,
      { batRuns: 1, shot: { angleDeg: -60, distance: "inner", type: "flick" } },
      { batRuns: 4, isBoundary: true, shot: cover },
      { batRuns: 2 },
    );
    const shots = wheelShots(next);
    expect(shots.map((s) => [s.batter, s.label, s.runs])).toEqual([
      [first, "0.1", 1],
      [second, "0.2", 4],
    ]);
    expect(shotWords(shots[0])).toBe("0.1: 1 run, mid-wicket, flick, inner ring");
    expect(shotWords(shots[1])).toBe("0.2: Four, cover, drive, boundary");
  });
  it("summarises a wheel by region, biggest first", () => {
    const shot = (runs: number, angleDeg: number, isBoundary = false) => ({
      eventIndex: 0,
      innings: 0,
      label: "1.1",
      batter: "k",
      bowler: null,
      runs,
      isBoundary,
      wicket: null,
      shot: { angleDeg, distance: "outer" as const, type: null },
    });
    expect(
      wheelSummary("Kohli", [shot(4, 58, true), shot(6, 60, true), shot(2, -60), shot(1, -100), shot(4, 58, true)]),
    ).toBe(
      "Kohli, 17 runs from 5 placed shots: 14 through cover, 2 through mid-wicket, 1 through square leg. 82 percent of runs on the off side.",
    );
    expect(wheelSummary("Kohli", [])).toBe("Kohli: no placed shots yet.");
    expect(wheelSummary("Innings 1", [shot(0, 0)])).toBe("Innings 1, 0 runs from 1 placed shot.");
  });
});
