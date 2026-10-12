import { it, expect } from "vitest";
import { readFileSync } from "node:fs";
import { gunzipSync } from "node:zlib";
import {
  poseAnalysis,
  type PoseSequence,
  type PoseRequest,
} from "../src/analysis/pose";
import { validateContract } from "../src/contracts";
const fixture = JSON.parse(
  gunzipSync(
    readFileSync(
      new URL("./fixtures/swift-pose-conformance.json.gz", import.meta.url),
    ),
  ).toString(),
);
const request = (e: any): PoseRequest => ({
  sessionId: e.sessionId,
  mode: e.context.mode,
  bowlers: e.context.bowlers,
  battingHand: e.input.battingHand,
  captureProfile: e.input.captureProfile,
  cameraPosition: e.input.cameraPosition,
  slowMotionFactor: 1,
});
for (const scenario of fixture.scenarios) {
  it(`matches Swift pose segmentation and all measured metrics: ${scenario.name}`, () => {
    const got = poseAnalysis(
      fixture.sequence,
      request(scenario.expected),
      scenario.expected.createdAt,
    );
    expect(got.deliveries).toEqual(scenario.expected.deliveries);
    expect(got.metrics).toEqual(scenario.expected.metrics);
    expect(got.status).toBe(scenario.expected.status);
    expect(got.overallConfidence).toBe(scenario.expected.overallConfidence);
    expect(got.engine.isSimulated).toBe(false);
    expect(got.engine.capabilities).toEqual(["DELIVERY_SEGMENTATION", "POSE"]);
    if (scenario.name !== "unknown")
      expect(validateContract("analysis", got)).toEqual({ valid: true });
  });
}
it("fails honestly for missing or low-confidence body joints and never invents ball metrics", () => {
  const seq: PoseSequence = {
    ...fixture.sequence,
    frames: fixture.sequence.frames.map((f: any) => ({
      time: f.time,
      people: [],
    })),
  };
  const result = poseAnalysis(
    seq,
    request(fixture.scenarios[0].expected),
    "2026-10-12T00:00:00Z",
  );
  expect(result.status).toBe("FAILED");
  expect(result.failure?.code).toBe("NO_BATTER_DETECTED");
  expect(result.deliveries).toEqual([]);
  const lowConfidence: PoseSequence = {
    ...fixture.sequence,
    frames: fixture.sequence.frames.map((f: any) => ({
      ...f,
      people: f.people.map((p: any) => ({
        joints: Object.fromEntries(
          Object.entries(p.joints).map(([k, v]: [string, any]) => [
            k,
            { ...v, confidence: 0.1 },
          ]),
        ),
      })),
    })),
  };
  expect(
    poseAnalysis(
      lowConfidence,
      request(fixture.scenarios[0].expected),
      "2026-10-12T00:00:00Z",
    ).failure?.code,
  ).toBe("NO_BATTER_DETECTED");
  const measured = poseAnalysis(
    fixture.sequence,
    request(fixture.scenarios[0].expected),
    "2026-10-12T00:00:00Z",
  );
  expect(
    measured.deliveries.every(
      (d) =>
        d.ball === undefined && d.contact === undefined && d.shot === undefined,
    ),
  ).toBe(true);
});
it("uses real seconds for slow motion math and returns file seconds for playback", () => {
  const req = request(fixture.scenarios[0].expected),
    sequence = fixture.sequence;
  const baseline = poseAnalysis(sequence, req, "2026-10-12T00:00:00Z");
  const slow: PoseSequence = {
    ...sequence,
    frames: sequence.frames.map((f: any) => ({ ...f, time: f.time * 8 })),
    durationSeconds: sequence.durationSeconds * 8,
    sampleRate: sequence.sampleRate / 8,
    videoFPS: sequence.videoFPS / 8,
  };
  const result = poseAnalysis(
    slow,
    { ...req, slowMotionFactor: 8 },
    "2026-10-12T00:00:00Z",
  );
  expect(result.metrics).toEqual(baseline.metrics);
  expect(result.deliveries[0].timing.start).toBeCloseTo(
    baseline.deliveries[0].timing.start * 8,
    2,
  );
  expect(result.input.durationSeconds).toBe(slow.durationSeconds);
});
it("rejects malformed native sequences and unsafe frame counts before processing", () => {
  const req = request(fixture.scenarios[0].expected);
  expect(() =>
    poseAnalysis(
      { ...fixture.sequence, width: 0 },
      req,
      "2026-10-12T00:00:00Z",
    ),
  ).toThrow();
  expect(() =>
    poseAnalysis(
      {
        ...fixture.sequence,
        frames: [
          { time: 2, people: [] },
          { time: 1, people: [] },
        ],
      },
      req,
      "2026-10-12T00:00:00Z",
    ),
  ).toThrow();
  expect(() =>
    poseAnalysis(
      fixture.sequence,
      { ...req, slowMotionFactor: 0 },
      "2026-10-12T00:00:00Z",
    ),
  ).toThrow();
});
