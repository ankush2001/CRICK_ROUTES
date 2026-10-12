import { it, expect } from "vitest";
import fixture from "../../../../packages/core/tests/fixtures/swift-ball-conformance.json";
import { fitCalibration } from "@crick-routes/core/src/analysis/ballCalibration";
import type {
  BallPrepared,
  BallRequest,
} from "@crick-routes/core/src/analysis/ballAnalysis";
import { measuredLiveBall, type LiveTrackEvent } from "./liveBall";
const calibration = fitCalibration(
  fixture.taps.map((t) => ({
    image: { u: t.image[0], v: t.image[1] },
    world: t.world as [number, number, number],
  })),
  1080,
  1920,
)!;
const prepared: BallPrepared = {
  calibration,
  region: calibration.flightRegion(),
  target: { u: 540, v: 960 },
  fps: 240,
};
const request: BallRequest = {
  sessionId: "live",
  mode: "NETS",
  battingHand: "RIGHT",
  captureProfile: "HIGH_FPS",
  cameraPosition: "BEHIND_BOWLER",
  bowlers: [],
  slowMotionFactor: 1,
  ballType: "LEATHER",
};
const event: LiveTrackEvent = {
  track: {
    points: fixture.points,
    extendedCount: 0,
    bounce: fixture.points.at(-1)!,
    noBounce: null,
  },
  number: 1,
  segment: 0,
  publishedAt: 1,
};
it("measures real live track with the same bounded speed fit as offline analysis", () => {
  const ball = measuredLiveBall(event, prepared, request);
  expect(ball.speedKph).toBeGreaterThan(0);
  expect(ball.speedLowKph).toBeLessThan(ball.speedKph!);
  expect(ball.speedHighKph).toBeGreaterThan(ball.speedKph!);
  expect(ball.speedConfidence).toBeLessThanOrEqual(0.75);
});
it("rejects frames ahead of the live clock and absent calibration", () => {
  expect(() =>
    measuredLiveBall({ ...event, publishedAt: 0 }, prepared, request),
  ).toThrow(/timing/);
  expect(() =>
    measuredLiveBall(event, { skipped: "noCalibration", fps: 240 }, request),
  ).toThrow(/calibration/);
});
