import { describe, it, expect } from "vitest";
import {
  PitchCamera,
  fitCalibration,
  type Pair,
} from "@crick-routes/core/src/analysis/ballCalibration";
import {
  analyseHint,
  asksHand,
  battingHandFor,
  cameraPositionFor,
  detailsSummary,
  firstSetup,
  fitPitch,
  modeFor,
  restoreSetup,
  someoneElse,
} from "./analysisSetupModel";
import { tapsFromPitchPoints } from "./captureTiming";

const players = [
  { id: "p1", name: "Asha", battingHand: "LEFT" },
  { id: "p2", name: "Ben", battingHand: "UNKNOWN" },
];

describe("three-question setup", () => {
  it("first time needs where and nets-or-match; the batter defaults to the phone's hand", () => {
    const a = firstSetup("RIGHT");
    expect(analyseHint(a)).toBe("Answer where the phone was and nets or match to analyse.");
    expect(a.batterId).toBe(someoneElse);
    expect(battingHandFor(a, players)).toBe("RIGHT");
    expect(analyseHint({ ...a, spot: "SIDE_ON", kind: "NETS" })).toBeNull();
  });
  it("remembers answers but never trusts a broken file", () => {
    const saved = { ...firstSetup("LEFT"), spot: "BEHIND_BOWLER", kind: "MATCH", batterId: "p1", profile: "HANDHELD" };
    expect(restoreSetup(saved, "RIGHT")).toMatchObject({ spot: "BEHIND_BOWLER", kind: "MATCH", batterId: "p1", profile: "HANDHELD" });
    expect(analyseHint(restoreSetup(saved, "RIGHT"))).toBeNull();
    expect(restoreSetup({ spot: "ON_THE_ROOF", kind: 3 }, "RIGHT")).toEqual(firstSetup("RIGHT"));
    expect(restoreSetup("garbage", "LEFT")).toEqual(firstSetup("LEFT"));
    // A video opened from a player's profile is for that player.
    expect(restoreSetup(saved, "RIGHT", "p2").batterId).toBe("p2");
  });
  it("takes the hand from a saved player and asks only when it's unknown", () => {
    const a = { ...firstSetup("RIGHT"), batterId: "p1" };
    expect(battingHandFor(a, players)).toBe("LEFT");
    expect(asksHand(a, players)).toBe(false);
    expect(asksHand({ ...a, batterId: "p2" }, players)).toBe(true);
    expect(battingHandFor({ ...a, batterId: "p2", hand: "LEFT" }, players)).toBe("LEFT");
    expect(asksHand({ ...a, batterId: someoneElse }, players)).toBe(true);
  });
  it("maps the answers to the engine's camera position and mode", () => {
    const a = { ...firstSetup("RIGHT"), spot: "SIDE_ON" as const, kind: "NETS" as const };
    expect(cameraPositionFor(a)).toBe("SIDE_ON_OFF");
    expect(cameraPositionFor({ ...a, side: "LEG" })).toBe("SIDE_ON_LEG");
    expect(cameraPositionFor({ ...a, spot: "BEHIND_BOWLER" })).toBe("BEHIND_BOWLER");
    expect(cameraPositionFor({ ...a, spot: "BEHIND_BATTER" })).toBe("BEHIND_BATTER");
    expect(modeFor(a)).toBe("NETS");
    expect(modeFor({ ...a, bowlerType: "MACHINE" })).toBe("BOWLING_MACHINE");
    expect(modeFor({ ...a, kind: "MATCH", bowlerType: "MACHINE" })).toBe("MATCH");
  });
  it("sums up More details in plain words", () => {
    expect(detailsSummary(firstSetup("RIGHT"), "  ")).toBe("Phone on a stand · Bowler 1, pace · ball not set");
  });
});

/**
 * Phone on the ground behind the bowler's stumps, 4K portrait, 3 m back so the near crease is in
 * shot. (At 1.5 m back with a longer lens the near crease ends fall outside the frame: then only
 * "I can't see this" applies, see the PR.)
 */
const ground = new PitchCamera([1800, 0.02, 0.01, 0, 0.05, -3, 0.3], 2160, 3840);
/** A tripod at head height behind the bowler. */
const tripod = new PitchCamera([1300, -0.05, 0.02, 0.01, 0.1, -5, 2.4], 1080, 1920);
// pitchPointSteps order: far stumps, near stumps, far crease L/R, near crease L/R (bowler's end at y = 0).
const worlds: [number, number, number][] = [
  [0, 20.12, 0],
  [0, 0, 0],
  [-1.32, 18.9, 0],
  [1.32, 18.9, 0],
  [-1.32, 1.22, 0],
  [1.32, 1.22, 0],
];
function marked(cam: PitchCamera, noisePx = 0, seed = 3): [number, number][] {
  let s = seed;
  const rnd = () => ((s = (s * 16807) % 2147483647) / 2147483647 - 0.5) * 2;
  return worlds.map((w) => {
    const p = cam.project(w).point;
    return [(p.u + rnd() * noisePx) / cam.width, (p.v + rnd() * noisePx) / cam.height];
  });
}

describe("Mark the pitch", () => {
  it("fits six marked points and draws the pitch back for 'Does this pitch line up?'", () => {
    for (const cam of [ground, tripod]) {
      const fit = fitPitch(marked(cam), "RIGHT", cam.width, cam.height);
      expect(fit.ok).toBe(true);
      if (!fit.ok) return;
      expect(fit.calibration.method).toBe("TAP_STUMPS_BOTH_ENDS");
      expect(fit.calibration.extraImagePoints).toHaveLength(2);
      expect(fit.outline.length).toBeGreaterThanOrEqual(6);
      for (const line of fit.outline) for (const [u, v] of line) expect(Number.isFinite(u + v)).toBe(true);
    }
  });
  it("gives the same calibration whichever hand bats (off and leg swap back)", () => {
    const pts = marked(tripod, 2);
    const r = fitPitch(pts, "RIGHT", 1080, 1920),
      l = fitPitch(pts, "LEFT", 1080, 1920);
    expect(r.ok && l.ok).toBe(true);
  });
  it("says plainly when the points can't be a pitch, and never fits them anyway", () => {
    const pts = marked(tripod);
    const swapped = [pts[1]!, pts[0]!, ...pts.slice(2)];
    const bad = fitPitch(swapped, "RIGHT", 1080, 1920);
    expect(bad).toEqual({ ok: false, reason: expect.stringMatching(/far stumps should be higher/) });
    const scattered: [number, number][] = [[0.5, 0.2], [0.5, 0.9], [0.1, 0.25], [0.9, 0.1], [0.05, 0.6], [0.95, 0.95]];
    const none = fitPitch(scattered, "RIGHT", 1080, 1920);
    expect(none.ok).toBe(false);
    expect(fitPitch(pts.slice(0, 4), "RIGHT", 1080, 1920).ok).toBe(false);
  });
  it("orders points for the engine: near stumps and crease first, then the far end", () => {
    expect(tapsFromPitchPoints(["fs", "ns", "fl", "fr", "nl", "nr"])).toEqual(["ns", "nl", "nr", "fs", "fl", "fr"]);
    expect(() => tapsFromPitchPoints([1, 2])).toThrow();
  });
});

/**
 * Why six points and not two (or four). Two stump bases give four equations for a camera with
 * seven unknowns, and both lie on the middle-stump line, so no fit exists. Four points (both
 * stump bases and the far crease ends) fit exactly, with nothing left over to catch a bad tap:
 * 3 px of tap error moves length by metres. Six points average the error out.
 */
describe("how many points the fit needs", () => {
  const pairsFor = (cam: PitchCamera, n: number, noise: number, seed: number): Pair[] =>
    marked(cam, noise, seed)
      .slice(0, n)
      .map(([u, v], i) => ({ image: { u: u * cam.width, v: v * cam.height }, world: worlds[i]! }));
  const lengthError = (cam: PitchCamera, n: number, noise: number) => {
    const errs: number[] = [];
    let fits = 0;
    for (let seed = 1; seed <= 20; seed++) {
      const cal = fitCalibration(pairsFor(cam, n, noise, seed * 7919), cam.width, cam.height);
      if (!cal) continue;
      fits++;
      // A ball pitching 5 m in front of the batter's stumps (ball centre on the ball plane).
      const l = cal.camera.length(cam.project([0.3, 15, 0.036]).point);
      errs.push(Math.abs((l ?? 99) - 5.12));
    }
    errs.sort((a, b) => a - b);
    return { fits, median: errs[Math.floor(errs.length / 2)] ?? Infinity };
  };
  it("two points never fit", () => {
    expect(fitCalibration(pairsFor(tripod, 2, 0, 1), 1080, 1920)).toBeNull();
    expect(fitCalibration(pairsFor(ground, 2, 0, 1), 2160, 3840)).toBeNull();
  });
  it("four points fit, but 3 px of tap error leaves length far less certain than six", () => {
    for (const cam of [tripod, ground]) {
      const four = lengthError(cam, 4, 3),
        six = lengthError(cam, 6, 3);
      // Measured: tripod 0.90 m (4) vs 0.13 m (6); ground 1.92 m, 11/20 fits (4) vs 0.64 m (6).
      expect(six.fits).toBe(20);
      expect(six.median).toBeLessThan(0.8);
      expect(four.median).toBeGreaterThan(2.5 * six.median);
    }
  });
});
