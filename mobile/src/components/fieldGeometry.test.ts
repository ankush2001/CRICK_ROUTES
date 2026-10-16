import { describe, it, expect } from "vitest";
import { shotRegion, viewAngle } from "@crick-routes/core/src/scoring/shots";
import {
  bandScale,
  direction,
  fieldGeometry,
  innerScale,
  lineKind,
  nearestLine,
  placementWords,
} from "./fieldGeometry";

const g = fieldGeometry(320);
/** The screen point at `view` degrees, `t` of the way from the striker to the oval at `scale`. */
const at = (view: number, scale: number, t: number) => {
  const d = direction(view),
    r = g.reach(d, scale) * t;
  return { x: g.origin.x + d.x * r, y: g.origin.y + d.y * r };
};

describe("field geometry", () => {
  it("puts the striker below the centre and straight up the screen", () => {
    expect(g.origin.x).toBeCloseTo(160);
    expect(g.origin.y).toBeGreaterThan(g.centre.y);
    const up = direction(0);
    expect(up.x).toBeCloseTo(0);
    expect(up.y).toBeCloseTo(-1);
    // The rope is further away straight down the ground than behind the keeper.
    expect(g.reach(direction(0), 1)).toBeGreaterThan(g.reach(direction(180), 1));
  });

  it("turns a tap into a batter-frame angle for a right-hander", () => {
    // Straight back past the bowler.
    expect(g.placementAt(at(0, 1, 0.3)).angleDeg).toBe(0);
    // Right of the striker is the off side: square on the off side is +90 (point).
    expect(g.placementAt(at(90, 1, 0.5)).angleDeg).toBe(90);
    expect(shotRegion(g.placementAt(at(90, 1, 0.5)).angleDeg).id).toBe("point");
    // Up and to the right is cover; up and to the left is mid-wicket.
    expect(shotRegion(g.placementAt(at(58, 1, 0.8)).angleDeg).id).toBe("cover");
    expect(shotRegion(g.placementAt(at(-58, 1, 0.8)).angleDeg).id).toBe("midWicket");
    // Behind the keeper.
    expect(g.placementAt(at(180, 1, 0.5)).angleDeg).toBe(180);
  });

  it("mirrors the field for a left-hander, so the stored angle is the same shot", () => {
    // A left-hander's cover drive goes up and to the LEFT of the screen, and is stored as +58.
    const tap = at(-58, 1, 0.8);
    expect(g.placementAt(tap, "LEFT").angleDeg).toBe(58);
    expect(shotRegion(g.placementAt(tap, "LEFT").angleDeg).id).toBe("cover");
    // The same tap for a right-hander is mid-wicket.
    expect(g.placementAt(tap, "RIGHT").angleDeg).toBe(-58);
    // Drawing a stored shot uses the same reflection.
    const end = g.end({ angleDeg: 58, distance: "boundary", type: null }, "LEFT");
    expect(end.x).toBeLessThan(g.origin.x);
    expect(viewAngle(58, "LEFT")).toBe(-58);
  });

  it("reads the distance from how far out the tap is", () => {
    expect(g.placementAt(at(30, innerScale, 0.6)).distance).toBe("inner");
    expect(g.placementAt(at(30, innerScale, 0.99)).distance).toBe("inner");
    expect(g.placementAt(at(30, bandScale, 0.9)).distance).toBe("outer");
    expect(g.placementAt(at(30, 1, 0.97)).distance).toBe("boundary");
    // Past the rope still counts as reaching it.
    expect(g.placementAt(at(30, 1, 1.05)).distance).toBe("boundary");
  });

  it("rounds to whole degrees and handles a tap on the batter", () => {
    const p = g.placementAt(at(12.4, 1, 0.5));
    expect(Number.isInteger(p.angleDeg)).toBe(true);
    expect(p.angleDeg).toBe(12);
    expect(g.placementAt(g.origin)).toEqual({ angleDeg: 0, distance: "inner" });
  });

  it("round-trips: a drawn shot's end, tapped, gives back the same placement", () => {
    for (const hand of ["RIGHT", "LEFT", null])
      for (const angleDeg of [-150, -100, -58, -28, 0, 28, 58, 92, 140])
        for (const distance of ["inner", "outer", "boundary"] as const) {
          const end = g.end({ angleDeg, distance, type: null }, hand);
          expect(g.placementAt(end, hand)).toEqual({ angleDeg, distance });
        }
  });

  it("draws a six past the rope and keeps it inside the drawing", () => {
    const shot = { angleDeg: 0, distance: "boundary" as const, type: null };
    const four = g.end(shot),
      six = g.end(shot, null, true);
    expect(six.y).toBeLessThan(four.y);
    expect(six.y).toBeGreaterThan(0);
  });
});

describe("tapping a line", () => {
  it("finds the nearest line within the slop and ignores far taps", () => {
    const ends = [g.end({ angleDeg: 58, distance: "boundary", type: null }), g.end({ angleDeg: -100, distance: "outer", type: null })];
    expect(nearestLine(ends[0], g.origin, ends)).toBe(0);
    expect(nearestLine({ x: ends[1].x + 5, y: ends[1].y }, g.origin, ends)).toBe(1);
    expect(nearestLine({ x: 2, y: 2 }, g.origin, ends)).toBeNull();
  });
});

describe("line style and words", () => {
  it("encodes runs by shape, not colour only", () => {
    expect(lineKind(0, false)).toBe("dot");
    expect(lineKind(2, false)).toBe("runs");
    expect(lineKind(4, true)).toBe("four");
    expect(lineKind(6, true)).toBe("six");
    expect(lineKind(4, false)).toBe("runs"); // four run, not a boundary
    expect(lineKind(1, false, true)).toBe("wicket");
  });
  it("says where a ball went", () => {
    expect(placementWords({ angleDeg: 58, distance: "boundary" })).toBe("Cover, boundary");
    expect(placementWords({ angleDeg: -100, distance: "inner" })).toBe("Square leg, inner ring");
  });
});
