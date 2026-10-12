import { describe, it, expect } from "vitest";
import {
  PitchCamera,
  fitCalibration,
  type Pair,
} from "../src/analysis/ballCalibration";
import { fly, measureSpeed } from "../src/analysis/ballSpeed";
const cam = new PitchCamera(
  [1300, -0.05, 0.02, 0.01, 0.1, -5, 2.4],
  1080,
  1920,
);
const worlds: [number, number, number][] = [
  [0, 0, 0],
  [-1.32, 1.22, 0],
  [1.32, 1.22, 0],
  [0, 20.12, 0],
  [-1.32, 18.9, 0],
  [1.32, 18.9, 0],
  [0, 0, 0.711],
  [0, 20.12, 0.711],
];
const pairs: Pair[] = worlds.map((world) => ({
  world,
  image: cam.project(world).point,
}));
describe("Swift ball measurement port", () => {
  it("recovers camera and bounce distance from both ends, with uncertainty", () => {
    const c = fitCalibration(pairs, 1080, 1920)!;
    expect(c).not.toBeNull();
    expect(c.rmsErrorPx).toBeLessThan(1e-6);
    expect(c.camera.params[0]).toBeCloseTo(1300, 4);
    const bounce = cam.project([0.1, 15, 0.036]).point;
    expect(c.camera.length(bounce)).toBeCloseTo(5.12, 6);
    expect(c.lengthSigma(bounce)).toBeGreaterThan(0);
    expect(c.camera.homography("RIGHT")).toHaveLength(9);
  });
  it("rejects degenerate taps", () => {
    expect(
      fitCalibration(
        pairs.map((p) => ({ ...p, image: { u: 540, v: 960 } })),
        1080,
        1920,
      ),
    ).toBeNull();
  });
  it("keeps missing bounces unmeasured", () => {
    const c = fitCalibration(pairs, 1080, 1920)!;
    expect(
      measureSpeed(
        { points: [], extendedCount: 0, bounce: null, noBounce: "outOfFrame" },
        c,
        240,
      ),
    ).toEqual({ gap: "ballOutOfFrame" });
  });
  it("recovers generated flight with honest nonzero range and capped confidence", () => {
    const c = fitCalibration(pairs, 1080, 1920)!;
    const params = [0.1, 1, 2, 0, 30, -1, -8];
    let lo = 0,
      hi = 1;
    for (let i = 0; i < 45; i++) {
      const mid = (lo + hi) / 2;
      if (fly(params, [0, mid], 0.006949038461538462).pos[1][2] > 0.036)
        lo = mid;
      else hi = mid;
    }
    const end = (lo + hi) / 2,
      times = Array.from(
        { length: Math.floor(end * 240) + 1 },
        (_, i) => i / 240,
      );
    times.push(end);
    const path = fly(params, times, 0.006949038461538462).pos,
      points = path.map((p, i) => ({
        ...cam.project(p).point,
        time: times[i],
        diameter: 12,
        contrast: 60,
      }));
    const result = measureSpeed(
      { points, extendedCount: 0, bounce: points.at(-1)!, noBounce: null },
      c,
      240,
      "LEATHER",
    );
    expect(result).toHaveProperty("speed");
    if ("speed" in result) {
      expect(result.speed.kph).toBeCloseTo(Math.hypot(30, 1) * 3.6, 0);
      expect(result.speed.highKph - result.speed.lowKph).toBeGreaterThan(11);
      expect(result.speed.confidence).toBeLessThanOrEqual(0.75);
    }
  });
});
import fixture from "./fixtures/swift-ball-conformance.json";
import {
  prepareBallAnalysis,
  finishBallAnalysis,
  type BallRequest,
  type BallOutput,
} from "../src/analysis/ballAnalysis";
import type { AnalysisResult } from "../src/analysis/contract.generated";
import { decodeAnalysis } from "../src/analysis";
it("conforms to independently compiled original Swift calibration and full speed budget", () => {
  const pairs = fixture.taps.map((p) => ({
    world: p.world as [number, number, number],
    image: { u: p.image[0], v: p.image[1] },
  }));
  const cal = fitCalibration(pairs, 1080, 1920)!;
  cal.camera.params.forEach((v, i) =>
    expect(v).toBeCloseTo(fixture.cameraParams[i], 6),
  );
  cal.covariance.forEach((v, i) =>
    expect(v).toBeCloseTo(fixture.covariance[i], 3),
  );
  expect(cal.flightRegion()).toEqual(fixture.region);
  const result = measureSpeed(
    {
      points: fixture.points,
      extendedCount: 0,
      bounce: fixture.points.at(-1)!,
      noBounce: null,
    },
    cal,
    240,
    "LEATHER",
  );
  expect(result).toEqual({ speed: fixture.speed });
});
function request(factor = 1): BallRequest {
  return {
    sessionId: "ball-fixture",
    mode: "NETS",
    bowlers: [{ id: "pace", type: "PACE" }],
    battingHand: "RIGHT",
    captureProfile: "HIGH_FPS",
    cameraPosition: "BEHIND_BOWLER",
    slowMotionFactor: factor,
    ballType: "LEATHER",
  };
}
function pose(req: BallRequest): AnalysisResult {
  return {
    analysisVersion: "1.3",
    sessionId: req.sessionId,
    createdAt: "2026-10-12T00:00:00Z",
    status: "FAILED",
    engine: {
      id: "ondevice-pose-mlkit",
      version: "0.1.0",
      isSimulated: false,
      capabilities: ["POSE", "DELIVERY_SEGMENTATION"],
    },
    input: {
      width: 1080,
      height: 1920,
      fps: 240,
      durationSeconds: 20 * req.slowMotionFactor,
      battingHand: req.battingHand,
      cameraPosition: req.cameraPosition,
      captureProfile: req.captureProfile,
    },
    context: { mode: req.mode, bowlers: req.bowlers },
    deliveries: [],
    overallConfidence: 0,
    warnings: [],
    failure: {
      code: "NO_BATTER_DETECTED",
      message: "Too small",
      recovery: "Move nearer",
    },
  };
}
function output(factor = 1): BallOutput {
  return {
    timeBase: "realSeconds",
    width: 1080,
    height: 1920,
    videoFPS: 240 / factor,
    durationSeconds: 20 * factor,
    candidatesChecked: 1,
    tracks: [
      {
        points: fixture.points,
        extendedCount: 0,
        bounce: fixture.points.at(-1)!,
        noBounce: null,
      },
    ],
  };
}
function prepared() {
  const calibration = fitCalibration(pairs, 1080, 1920)!;
  return {
    calibration,
    region: calibration.flightRegion(),
    target: calibration.camera.project([0, 20.12, 0]).point,
    fps: 240,
  };
}
it("gates low frame rate, wide lenses and missing calibration", () => {
  const metadata = { width: 1080, height: 1920, fps: 30, durationSeconds: 20 };
  expect(prepareBallAnalysis(request(), metadata)).toMatchObject({
    skipped: "lowFPS",
  });
  expect(
    prepareBallAnalysis(
      { ...request(8), capture: { source: "IMPORT", lensMode: "WIDE" } },
      metadata,
    ),
  ).toMatchObject({ skipped: "lensNotCorrected" });
  expect(prepareBallAnalysis(request(8), metadata)).toMatchObject({
    skipped: "noCalibration",
  });
});
it("uses actual ball observations when pose fails and reports file timings once for slow motion", () => {
  const req = request(8),
    result = decodeAnalysis(
      finishBallAnalysis(output(8), prepared(), pose(req), req),
    );
  expect(result.deliveries).toHaveLength(1);
  expect(result.failure).toBeUndefined();
  expect(result.deliveries[0].ball?.speedKph?.value).toBe(fixture.speed.kph);
  expect(result.deliveries[0].timing.bounce).toBeCloseTo(
    fixture.points.at(-1)!.time * 8,
    3,
  );
  expect(result.engine.capabilities).toContain("BALL_SPEED");
  expect(result.status).toBe("INSUFFICIENT_DATA");
});
it("rejects inconsistent timing bases and native dimensions", () => {
  const req = request();
  expect(() =>
    finishBallAnalysis(
      { ...output(), timeBase: "fileSeconds" } as unknown as BallOutput,
      prepared(),
      pose(req),
      req,
    ),
  ).toThrow("metadata");
  expect(() =>
    finishBallAnalysis(
      { ...output(), width: 1920 },
      prepared(),
      pose(req),
      req,
    ),
  ).toThrow("metadata");
});
it("drops bounce-derived values when neighboring windows truncate the flight", () => {
  const req = request(),
    p = pose(req);
  p.status = "PARTIALLY_ANALYZED";
  p.deliveries = [
    {
      id: "poseA",
      index: 1,
      timing: { start: 0, end: 0.1 },
      overallConfidence: 0.6,
      reviewState: "UNREVIEWED",
    },
    {
      id: "poseB",
      index: 2,
      timing: { start: 0.1, release: 0.2, end: 1 },
      overallConfidence: 0.6,
      reviewState: "UNREVIEWED",
    },
  ];
  const result = finishBallAnalysis(output(), prepared(), p, req);
  expect(result.deliveries[0].timing.bounce).toBeUndefined();
  expect(result.deliveries[0].ball?.speedKph).toBeUndefined();
  expect(result.engine.capabilities).not.toContain("BALL_SPEED");
});

it("never applies one calibration to a segmented recording after the camera moved", () => {
  const req = {
      ...request(),
      calibrationSegments: [{ start: 0, calibration: null }],
    },
    p = prepareBallAnalysis(req, {
      width: 1080,
      height: 1920,
      fps: 240,
      durationSeconds: 20,
    });
  expect(p).toMatchObject({ skipped: "cameraMoved" });
  expect(finishBallAnalysis(null, p, pose(req), req).warnings).toContainEqual(
    expect.objectContaining({ code: "CAMERA_MOVING" }),
  );
});

function fixtureCalibration(): import("../src/analysis/contract.generated").Calibration {
  const point = (i: number): [number, number] => [
    fixture.taps[i].image[0] / 1080,
    fixture.taps[i].image[1] / 1920,
  ];
  return {
    method: "TAP_STUMPS_BOTH_ENDS",
    imagePoints: [point(3), point(0), point(4), point(5)],
    extraImagePoints: [point(1), point(2), point(7), point(6)],
    homography: fixture.homography as [
      number,
      number,
      number,
      number,
      number,
      number,
      number,
      number,
      number,
    ],
  };
}
import {
  prepareBallPlans,
  finishSegmentedBallAnalysis,
} from "../src/analysis/ballAnalysis";
it("reconciles a stationary live recording using its sole saved calibration without mutating the request", () => {
  const req = {
      ...request(),
      calibrationSegments: [{ start: 0, calibration: fixtureCalibration() }],
    },
    before = JSON.stringify(req),
    plans = prepareBallPlans(req, {
      width: 1080,
      height: 1920,
      fps: 240,
      durationSeconds: 20,
    });
  expect(plans).toHaveLength(1);
  expect(plans[0].prepared).not.toHaveProperty("skipped");
  expect(
    prepareBallAnalysis(req, {
      width: 1080,
      height: 1920,
      fps: 240,
      durationSeconds: 20,
    }),
  ).not.toHaveProperty("skipped");
  const result = decodeAnalysis(
    finishSegmentedBallAnalysis(
      [{ plan: plans[0], output: output() }],
      pose(req),
      req,
    ),
  );
  expect(result.deliveries[0].ball?.speedKph?.value).toBe(fixture.speed.kph);
  expect(JSON.stringify(req)).toBe(before);
});
it(
  "measures each recalibrated interval while preserving movement gaps and slow-motion file timing",
  { timeout: 20000 },
  () => {
    const req = {
        ...request(8),
        calibrationSegments: [
          { start: 0, calibration: fixtureCalibration() },
          { start: 16, calibration: null },
          { start: 40, calibration: fixtureCalibration() },
        ],
      },
      plans = prepareBallPlans(req, {
        width: 1080,
        height: 1920,
        fps: 30,
        durationSeconds: 160,
      });
    expect(plans.map((p) => [p.start, p.end])).toEqual([
      [0, 2],
      [2, 5],
      [5, 20],
    ]);
    const shift = (n: number) => {
        const points = fixture.points.map((p) => ({ ...p, time: p.time + n }));
        return {
          points,
          extendedCount: 0,
          bounce: points.at(-1)!,
          noBounce: null,
        };
      },
      raw = { ...output(8), tracks: [shift(0), shift(3), shift(6)] };
    const result = decodeAnalysis(
      finishSegmentedBallAnalysis(
        plans.map((plan) => ({
          plan,
          output: "skipped" in plan.prepared ? null : raw,
        })),
        pose(req),
        req,
      ),
    );
    expect(result.deliveries.map((d) => d.timing.release)).toEqual([0, 48]);
    expect(
      result.deliveries.every(
        (d) => d.ball?.speedKph?.value === fixture.speed.kph,
      ),
    ).toBe(true);
    expect(result.warnings).toContainEqual(
      expect.objectContaining({
        code: "CAMERA_MOVING",
        message: expect.stringContaining("16"),
      }),
    );
  },
);
it("drops measurements when a tracked flight crosses a camera-movement boundary", () => {
  const req = {
      ...request(),
      calibrationSegments: [
        { start: 0, calibration: fixtureCalibration() },
        { start: 0.2, calibration: null },
      ],
    },
    plans = prepareBallPlans(req, {
      width: 1080,
      height: 1920,
      fps: 240,
      durationSeconds: 20,
    }),
    result = decodeAnalysis(
      finishSegmentedBallAnalysis(
        plans.map((plan) => ({
          plan,
          output: "skipped" in plan.prepared ? null : output(),
        })),
        pose(req),
        req,
      ),
    );
  expect(result.deliveries).toHaveLength(1);
  expect(result.deliveries[0].ball?.speedKph).toBeUndefined();
  expect(result.engine.capabilities).not.toContain("BALL_SPEED");
  expect(result.warnings).toContainEqual(
    expect.objectContaining({
      code: "SPEED_NOT_MEASURABLE",
      message: expect.stringContaining("moved"),
    }),
  );
});
it("rejects unordered/nonfinite segment histories and never backfills calibration before the first taps", () => {
  const metadata = { width: 1080, height: 1920, fps: 240, durationSeconds: 20 };
  expect(() =>
    prepareBallPlans(
      {
        ...request(),
        calibrationSegments: [
          { start: 5, calibration: null },
          { start: 2, calibration: fixtureCalibration() },
        ],
      },
      metadata,
    ),
  ).toThrow("segment");
  const plans = prepareBallPlans(
    {
      ...request(),
      calibration: fixtureCalibration(),
      calibrationSegments: [{ start: 5, calibration: fixtureCalibration() }],
    },
    metadata,
  );
  expect(plans[0]).toMatchObject({
    start: 0,
    end: 5,
    prepared: { skipped: "cameraMoved" },
  });
});
it(
  "uses each interval camera, rather than refitting every track with the first calibration",
  { timeout: 20000 },
  () => {
    const camera2 = new PitchCamera(
        [1300, -0.08, -0.02, 0.01, 0.1, -5, 3],
        1080,
        1920,
      ),
      cal2 = fixtureCalibration(),
      p = (i: number): [number, number] => {
        const image = camera2.project(
          fixture.taps[i].world as [number, number, number],
        ).point;
        return [image.u / 1080, image.v / 1920];
      };
    cal2.imagePoints = [p(3), p(0), p(4), p(5)];
    cal2.extraImagePoints = [p(1), p(2), p(7), p(6)];
    const req = {
        ...request(),
        calibrationSegments: [
          { start: 0, calibration: fixtureCalibration() },
          { start: 5, calibration: cal2 },
        ],
      },
      plans = prepareBallPlans(req, {
        width: 1080,
        height: 1920,
        fps: 240,
        durationSeconds: 20,
      });
    const path = fly(
        [0.1, 1, 2, 0, 30, -1, -8],
        fixture.points.map((p) => p.time),
        (1.2 * 0.45 * 0.004015) / (2 * 0.156),
      ).pos,
      points = fixture.points.map((p, i) => ({
        ...p,
        ...camera2.project(path[i]).point,
        time: p.time + 6,
      })),
      second = {
        ...output(),
        tracks: [
          { points, bounce: points.at(-1)!, extendedCount: 0, noBounce: null },
        ],
      };
    const result = finishSegmentedBallAnalysis(
      [
        { plan: plans[0], output: output() },
        { plan: plans[1], output: second },
      ],
      pose(req),
      req,
    );
    expect(result.deliveries.map((d) => d.ball?.speedKph?.value)).toEqual([
      fixture.speed.kph,
      fixture.speed.kph,
    ]);
  },
);
it("treats equal-time segment updates as zero-duration prior states", () => {
  const plans = prepareBallPlans(
    {
      ...request(),
      calibrationSegments: [
        { start: 0, calibration: null },
        { start: 0, calibration: fixtureCalibration() },
      ],
    },
    { width: 1080, height: 1920, fps: 240, durationSeconds: 20 },
  );
  expect(plans).toHaveLength(1);
  expect(plans[0].prepared).not.toHaveProperty("skipped");
});
