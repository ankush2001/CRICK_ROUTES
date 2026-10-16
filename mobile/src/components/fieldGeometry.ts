import {
  normalizeAngle,
  shotRegion,
  viewAngle,
  type ShotDistance,
  type ShotPlacement,
} from "@crick-routes/core/src/scoring/shots";

/**
 * Geometry of the top-down field used by the shot sheet and the wagon wheels (a port of the
 * SwiftUI `FieldGeometry`).
 *
 * Seen from behind the batter: straight down the ground is **up**, the striker stands at the
 * bottom end of the pitch in the middle of the oval. A right-hander's off side is on the right;
 * a left-hander's field is mirrored (core `viewAngle`), so the angle stored is always in the
 * batter frame (contract/scoring/README.md, "Shot placement").
 */

export interface Point {
  x: number;
  y: number;
}

/** Width ÷ height of the drawing (as the SwiftUI field). */
export const fieldAspect = 0.92;
/** The 30-yard circle and the start of the boundary band, as fractions of the oval. */
export const innerScale = 0.5;
export const bandScale = 0.86;
/** Room outside the rope for a six's ring. */
export const fieldMargin = 14;

export function fieldGeometry(width: number, height = width / fieldAspect) {
  const centre = { x: width / 2, y: height / 2 },
    a = width / 2 - fieldMargin,
    b = height / 2 - fieldMargin,
    pitchLength = b * 0.3,
    pitchWidth = Math.max(10, a * 0.09),
    origin = { x: centre.x, y: centre.y + pitchLength / 2 };

  /** Distance from the striker along `dir` to the oval scaled by `scale` round the centre. */
  function reach(dir: Point, scale: number): number {
    const sa = a * scale,
      sb = b * scale,
      ox = origin.x - centre.x,
      oy = origin.y - centre.y;
    const A = (dir.x * dir.x) / (sa * sa) + (dir.y * dir.y) / (sb * sb),
      B = 2 * ((ox * dir.x) / (sa * sa) + (oy * dir.y) / (sb * sb)),
      C = (ox * ox) / (sa * sa) + (oy * oy) / (sb * sb) - 1;
    const disc = Math.max(0, B * B - 4 * A * C);
    return Math.max(0, (-B + Math.sqrt(disc)) / (2 * A));
  }

  const along = (view: number, t: number): Point => {
    const d = direction(view);
    return { x: origin.x + d.x * t, y: origin.y + d.y * t };
  };

  return {
    width,
    height,
    centre,
    a,
    b,
    pitchLength,
    pitchWidth,
    origin,
    reach,
    /** The point at `scale` of the oval in drawing direction `view` (0 = up, + = right). */
    point(view: number, scale: number): Point {
      return along(view, reach(direction(view), scale));
    },
    /** Where a recorded shot ends: inside the ring, in the outfield, at the rope, or past it (a six). */
    end(shot: ShotPlacement, hand?: string | null, six = false): Point {
      const view = viewAngle(shot.angleDeg, hand),
        d = direction(view),
        inner = reach(d, innerScale),
        rope = reach(d, 1);
      if (six) return along(view, rope + fieldMargin * 0.6);
      const t =
        shot.distance === "inner"
          ? inner * 0.72
          : shot.distance === "outer"
            ? inner + (reach(d, bandScale) - inner) * 0.6
            : rope * 0.965;
      return along(view, t);
    },
    /** A tap on the drawing as a batter-frame angle and distance (the stroke is the caller's). */
    placementAt(p: Point, hand?: string | null): { angleDeg: number; distance: ShotDistance } {
      const dx = p.x - origin.x,
        dy = p.y - origin.y,
        dist = Math.hypot(dx, dy);
      // A tap on the batter: straight, in the ring (atan2 of a zero vector is meaningless).
      if (dist < 1) return { angleDeg: 0, distance: "inner" };
      const view = (Math.atan2(dx, -dy) * 180) / Math.PI,
        d = direction(view);
      return {
        angleDeg: normalizeAngle(viewAngle(view, hand)),
        distance:
          dist <= reach(d, innerScale)
            ? "inner"
            : dist <= reach(d, bandScale)
              ? "outer"
              : "boundary",
      };
    },
  };
}

export type FieldGeometry = ReturnType<typeof fieldGeometry>;

/** Unit direction for a drawing angle in degrees (0 = up the screen, positive = right). */
export function direction(view: number): Point {
  const r = (view * Math.PI) / 180;
  return { x: Math.sin(r), y: -Math.cos(r) };
}

/** Distance from `p` to the segment `a`–`b`. */
export function segmentDistance(p: Point, a: Point, b: Point): number {
  const vx = b.x - a.x,
    vy = b.y - a.y,
    len = vx * vx + vy * vy;
  const t = len === 0 ? 0 : Math.max(0, Math.min(1, ((p.x - a.x) * vx + (p.y - a.y) * vy) / len));
  return Math.hypot(p.x - (a.x + t * vx), p.y - (a.y + t * vy));
}

/**
 * The line nearest a tap (within `slop` points), for "tap a line to see the ball". Lines are
 * thin, so a generous slop stands in for a 44 pt hit area. Later shots win a tie (drawn on top).
 */
export function nearestLine(p: Point, origin: Point, ends: readonly Point[], slop = 22): number | null {
  let best: number | null = null,
    bestDistance = slop;
  for (let i = 0; i < ends.length; i++) {
    const d = segmentDistance(p, origin, ends[i]);
    if (d <= bestDistance) {
      best = i;
      bestDistance = d;
    }
  }
  return best;
}

/** How a line is drawn: shape carries the meaning, colour only reinforces it (UI_DIRECTION 2.7). */
export type LineKind = "dot" | "runs" | "four" | "six" | "wicket";
export function lineKind(runs: number, boundary: boolean, wicket = false): LineKind {
  if (wicket) return "wicket";
  if (boundary && runs >= 6) return "six";
  if (boundary) return "four";
  return runs > 0 ? "runs" : "dot";
}
export const lineWidth: Record<LineKind, number> = { dot: 1, runs: 1.5, four: 2, six: 3, wicket: 1.5 };

/** "Cover, boundary" — a placement in words (VoiceOver values, captions). */
export function placementWords(shot: Pick<ShotPlacement, "angleDeg" | "distance">): string {
  return `${shotRegion(shot.angleDeg).title}, ${distanceWords[shot.distance].toLowerCase()}`;
}
export const distanceWords: Record<ShotDistance, string> = {
  inner: "Inner ring",
  outer: "Outfield",
  boundary: "Boundary",
};
