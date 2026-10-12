import { it, expect } from "vitest";
import { createMatch } from "./matchSetup";
import { replay, record } from "@crick-routes/core/src/scoring/match";
const options = {
  id: "m1",
  date: "2026-10-12T00:00:00Z",
  teams: [
    { id: "a", name: "Aces", shortName: "AC" },
    { id: "b", name: "Bees", shortName: "BE" },
  ],
  overs: 2,
  playersPerSide: 4,
  format: "standard" as const,
};
it("creates a valid match awaiting a toss with distinct player IDs", () => {
  const m = createMatch(options);
  expect(replay(m).prompt).toBe("toss");
  expect(new Set(m.players.map((p) => p.id)).size).toBe(8);
  expect(m.config.playersPerSide).toBe(4);
});
it("rejects duplicate teams and invalid numeric setup", () => {
  expect(() =>
    createMatch({ ...options, teams: [options.teams[0], options.teams[0]] }),
  ).toThrow();
  for (const overs of [0, NaN, 1.5])
    expect(() => createMatch({ ...options, overs })).toThrow();
});
it("applies box cricket rules and allows a valid first innings", () => {
  let m = createMatch({ ...options, format: "box" });
  expect(m.config.houseRules?.lastManStanding).toBe(true);
  m = record(m, { type: "toss", winner: "a", decision: "bat" });
  m = record(m, {
    type: "startInnings",
    batting: "a",
    striker: m.teams[0].playerIDs[0],
    nonStriker: m.teams[0].playerIDs[1],
    bowler: m.teams[1].playerIDs[0],
  });
  expect(replay(m).prompt).toBeNull();
});
it("uses selected roster IDs and snapshots player names without sharing a player across opponents", () => {
  const lineups = [
    [
      { id: "p1", name: "A" },
      { id: "p2", name: "B" },
    ],
    [
      { id: "p3", name: "C" },
      { id: "p4", name: "D" },
    ],
  ] as const;
  const m = createMatch({ ...options, playersPerSide: 2, lineups });
  expect(m.teams[0].playerIDs).toEqual(["p1", "p2"]);
  expect(m.players[0].name).toBe("A");
  expect(() =>
    createMatch({
      ...options,
      playersPerSide: 2,
      lineups: [lineups[0], lineups[0]],
    }),
  ).toThrow();
});
it("does not merge different guest players into one career across matches", () => {
  const first = createMatch(options),
    second = createMatch({ ...options, id: "another" });
  expect(
    first.players
      .map((p) => p.id)
      .some((id) => second.players.some((p) => p.id === id)),
  ).toBe(false);
});

it("preserves custom match limits and house rules across validation", () => {
  const m = createMatch({
    ...options,
    format: "custom",
    ballsPerOver: 4,
    wideRuns: 2,
    noBallRuns: 3,
    maxOversPerBowler: 1,
    venue: " Park ",
    houseRules: {
      retireAt: 10,
      lastManStanding: true,
      rebowlNoBalls: false,
      sideWall: { runs: 2 },
      roof: { out: true },
    },
  });
  expect(m.config).toMatchObject({
    ballsPerOver: 4,
    wideRuns: 2,
    noBallRuns: 3,
    maxOversPerBowler: 1,
    venue: "Park",
    format: "custom",
    houseRules: {
      retireAt: 10,
      lastManStanding: true,
      rebowlNoBalls: false,
      sideWall: { runs: 2 },
      roof: { out: true },
    },
  });
  for (const v of [NaN, 0, 1.5, 13])
    expect(() => createMatch({ ...options, ballsPerOver: v })).toThrow();
  expect(() => createMatch({ ...options, maxOversPerBowler: 3 })).toThrow();
});
