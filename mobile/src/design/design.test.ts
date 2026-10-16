import { describe, it, expect } from "vitest";
import { floodlit, day, sunlight, withAlpha, type Palette } from "./palette";
import { feedbackFor } from "./scoringFeedback";
import { describeBall } from "../components/ballNotation";
import { aggregateLevel, confidenceText, singleLevel } from "../components/confidence";

/** WCAG 2.x relative luminance and contrast for solid #RRGGBB colours. */
function luminance(hex: string) {
  const [r, g, b] = [1, 3, 5].map((i) => {
    const v = parseInt(hex.slice(i, i + 2), 16) / 255;
    return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
const contrast = (a: string, b: string) => {
  const [x, y] = [luminance(a), luminance(b)].sort((p, q) => q - p);
  return (x + 0.05) / (y + 0.05);
};

describe("palettes", () => {
  const text: (keyof Palette)[] = [
    "textPrimary",
    "textSecondary",
    "textTertiary",
    "accent",
    "wicket",
    "boundary",
    "warning",
    "simulated",
  ];
  const surfaces: (keyof Palette)[] = ["background", "surface", "surfaceHigh"];
  for (const [name, p] of Object.entries({ floodlit, day, sunlight })) {
    it(`${name}: every text colour is at least 4.5:1 on every surface`, () => {
      for (const fg of text)
        for (const bg of surfaces)
          expect(
            contrast(p[fg], p[bg]),
            `${name} ${fg} on ${bg}`,
          ).toBeGreaterThanOrEqual(4.5);
    });
    it(`${name}: text on volt and on the OUT key is readable`, () => {
      expect(contrast(p.onAccent, p.accent)).toBeGreaterThanOrEqual(4.5);
      expect(contrast(p.onWicket, p.wicket)).toBeGreaterThanOrEqual(4.5);
    });
    it(`${name}: outlines are at least 3:1`, () => {
      for (const bg of surfaces)
        expect(contrast(p.strokeStrong, p[bg])).toBeGreaterThanOrEqual(3);
    });
  }
  for (const [name, p] of Object.entries({ floodlit, day, sunlight })) {
    it(`${name}: marks on the pitch and turf are at least 3:1 (Maya B2)`, () => {
      for (const ground of ["pitch", "turf"] as const) {
        expect(contrast(p.marker, p[ground]), `${name} marker on ${ground}`).toBeGreaterThanOrEqual(3);
        // Contact-result markers and the selected (volt) ball sit on the pitch.
        for (const mark of ["boundary", "warning", "wicket", "pads", "noContact", "accent"] as const)
          if (ground === "pitch")
            expect(contrast(p[mark], p.pitch), `${name} ${mark} on pitch`).toBeGreaterThanOrEqual(3);
      }
    });
  }
  it("sunlight scoring text reaches 7:1", () => {
    for (const fg of ["textPrimary", "textSecondary", "accent", "wicket"] as const)
      expect(contrast(sunlight[fg], sunlight.background)).toBeGreaterThanOrEqual(7);
  });
  it("adds an alpha channel", () => {
    expect(withAlpha("#FFB547", 0.1)).toBe("#FFB5471A");
    expect(withAlpha("#FFFFFF14", 1)).toBe("#FFFFFFFF");
  });
});

describe("scoring haptics decision", () => {
  it("fires for a four, a six and a wicket", () => {
    expect(feedbackFor({ type: "ball", batRuns: 4, isBoundary: true })).toBe("boundary");
    expect(feedbackFor({ type: "ball", batRuns: 6, isBoundary: true })).toBe("boundary");
    expect(
      feedbackFor({ type: "ball", batRuns: 0, wicket: { kind: "bowled", batter: "p1" } }),
    ).toBe("wicket");
  });
  it("stays quiet for other runs, run-out fours, extras and non-ball events", () => {
    for (const r of [0, 1, 2, 3, 5])
      expect(feedbackFor({ type: "ball", batRuns: r, isBoundary: false })).toBeNull();
    expect(feedbackFor({ type: "ball", batRuns: 4, isBoundary: false })).toBeNull();
    expect(feedbackFor({ type: "ball", extra: "wide" })).toBeNull();
    expect(feedbackFor({ type: "ball", extra: "bye", extraRuns: 4, isBoundary: true })).toBeNull();
    expect(feedbackFor({ type: "swapStrike" })).toBeNull();
    expect(feedbackFor({ type: "endInnings" })).toBeNull();
  });
});

describe("confidence words", () => {
  it("takes levels from the domain and says the sample size", () => {
    expect(aggregateLevel(18, 0.7)).toBe("medium");
    expect(aggregateLevel(25, 0.85)).toBe("high");
    expect(aggregateLevel(4, 0.9)).toBe("low");
    expect(aggregateLevel(0, 0.9)).toBe("notMeasurable");
    expect(singleLevel(0.59)).toBe("low");
    expect(singleLevel(0.8)).toBe("high");
    expect(confidenceText("medium", 18)).toMatchObject({
      shown: "Medium · 18 balls",
      spoken: "Medium confidence, based on 18 balls",
      bars: 2,
    });
    expect(confidenceText("notMeasurable").spoken).toBe("Not measurable");
    expect(confidenceText("high", 1, true).spoken).toBe(
      "High confidence, based on 1 ball. Simulated",
    );
  });
});

describe("scorer's notation", () => {
  it("names every kind of ball in words", () => {
    expect(describeBall({ batRuns: 0 })).toMatchObject({ kind: "dot", label: "Dot ball" });
    expect(describeBall({ batRuns: 1 })).toMatchObject({ kind: "runs", text: "1", label: "1 run" });
    expect(describeBall({ batRuns: 2 })).toMatchObject({ label: "2 runs" });
    expect(describeBall({ batRuns: 4, isBoundary: true })).toMatchObject({ kind: "four", label: "Four" });
    expect(describeBall({ batRuns: 4, isBoundary: false })).toMatchObject({ kind: "runs", label: "4 runs" });
    expect(describeBall({ batRuns: 6, isBoundary: true })).toMatchObject({ kind: "six", label: "Six" });
    expect(
      describeBall({ wicket: { kind: "runOut", batter: "p" } }),
    ).toMatchObject({ kind: "wicket", text: "W", label: "Wicket, run out" });
    expect(describeBall({ extra: "wide" })).toMatchObject({ kind: "wide", text: "", label: "Wide" });
    expect(describeBall({ extra: "wide", extraRuns: 2 })).toMatchObject({ label: "Wide plus 2 runs" });
    expect(describeBall({ extra: "noBall", batRuns: 4 })).toMatchObject({ kind: "noBall", text: "4" });
    expect(describeBall({ extra: "bye", extraRuns: 2 })).toMatchObject({ kind: "bye", label: "2 byes" });
    expect(describeBall({ extra: "legBye", extraRuns: 1 })).toMatchObject({ kind: "legBye", label: "1 leg bye" });
    expect(describeBall({ wall: "roof", batRuns: 2 })).toMatchObject({ kind: "wall", label: "Roof, 2" });
    expect(describeBall({ batRuns: 1 }, true).label).toBe("1 run, edited");
  });
});
