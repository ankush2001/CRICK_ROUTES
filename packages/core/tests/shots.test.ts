import { expect, it } from "vitest";
import fixture from "../../../contract/scoring/fixtures/correction-ball-edit.json";
import { decodeMatch, record, replay } from "../src/scoring/match";
import {
  normalizeAngle,
  shotPlacement,
  shotRegion,
  viewAngle,
  placedShots,
  shotZones,
} from "../src/scoring/shots";
it("normalizes fractional negative angles with Swift half-away rounding and mirrors left hand", () => {
  expect(normalizeAngle(-182.5)).toBe(177);
  expect(normalizeAngle(-180)).toBe(180);
  expect(normalizeAngle(540)).toBe(180);
  expect(viewAngle(58, "LEFT")).toBe(-58);
  expect(viewAngle(58, "UNKNOWN")).toBe(58);
  expect(() => normalizeAngle(Infinity)).toThrow();
});
it("assigns boundary angles to exactly one fielding region", () => {
  const angles = [-180, -125, -75, -40, -15, 0, 15, 40, 75, 110, 180];
  expect(angles.map((a) => shotRegion(a).id)).toEqual([
    "thirdMan",
    "squareLeg",
    "midWicket",
    "midOn",
    "straight",
    "straight",
    "midOff",
    "cover",
    "point",
    "thirdMan",
    "thirdMan",
  ]);
});
it("keeps future stroke annotations loadable while rejecting malformed placement", () => {
  expect(
    shotPlacement({
      angleDeg: -182.5,
      distance: "outer",
      type: "futureStroke",
    }),
  ).toEqual({ angleDeg: 177, distance: "outer", type: "other" });
  expect(shotPlacement({ angleDeg: 40, distance: "inner" })).toEqual({
    angleDeg: 40,
    distance: "inner",
    type: null,
  });
  expect(() =>
    shotPlacement({ angleDeg: 0, distance: "futureDistance" }),
  ).toThrow();
});
it("derives corrected wagon-wheel runs without changing the score or confusing running fours with boundaries", () => {
  let match = decodeMatch({
    ...fixture.match,
    events: fixture.match.events.slice(0, 2),
  });
  match = record(match, {
    type: "ball",
    batRuns: 4,
    shot: { angleDeg: 58, distance: "outer", type: "drive" },
  });
  match = record(match, {
    type: "ball",
    batRuns: 4,
    isBoundary: true,
    shot: { angleDeg: -58, distance: "boundary", type: "flick" },
  });
  match = record(match, {
    type: "correction",
    edit: "ball",
    target: 2,
    at: "2026-10-12T00:00:00Z",
    ball: {
      batRuns: 6,
      isBoundary: true,
      shot: { angleDeg: 58, distance: "boundary", type: "loft" },
    },
  });
  const shots = placedShots(match);
  const zones = shotZones(shots);
  expect(shots.map((s) => [s.batter, s.runs])).toEqual([
    ["asha", 6],
    ["asha", 4],
  ]);
  expect(zones.totalRuns).toBe(10);
  expect(zones.totalShots).toBe(2);
  expect(zones.offSideShare).toBe(0.6);
  expect(zones.ranked.map((z) => [z.region.id, z.fours, z.sixes])).toEqual([
    ["cover", 0, 1],
    ["midWicket", 1, 0],
  ]);
  expect(zones.zones).toHaveLength(9);
  expect(replay(match).innings[0].runs).toBe(10);
  expect(shotZones([]).offSideShare).toBeNull();
});
