import { it, expect } from "vitest";
import nets from "../../../contract/fixtures/session-nets-pace-rhb.json";
import broadcast from "../../../contract/fixtures/session-broadcast-partial.json";
import low from "../../../contract/fixtures/session-handheld-low-confidence.json";
import insufficient from "../../../contract/fixtures/session-insufficient-data.json";
import {
  decodeAnalysis,
  evaluateAnalysis,
  reviewDelivery,
  progressTrends,
} from "../src/analysis";
it("preserves the original nets golden metrics and evidence IDs", () => {
  const result = evaluateAnalysis(decodeAnalysis(nets));
  const f = result.metrics.find((m) => m.id === "footwork")!;
  expect(f).toMatchObject({
    status: "measured",
    sampleSize: 84,
    score: 73,
    confidence: "MEDIUM",
  });
  expect(f.evidenceIds).toHaveLength(23);
  for (const m of result.metrics) {
    expect(m.status).toBe("measured");
    expect(m.evidenceIds?.every((id) => m.sampleIds?.includes(id))).toBe(true);
    expect(m.howCalculated).not.toContain("{");
    expect(m.observation).not.toContain("{");
  }
  expect(
    result.metrics
      .find((m) => m.id === "scoring_zones")!
      .distribution!.reduce((n, b) => n + b.percent, 0),
  ).toBe(100);
  expect(
    result.metrics.find((m) => m.id === "shot_selection")!.howCalculated,
  ).toContain("you left 7 of 23 outside off");
});
it("reports missing pitch and low confidence without invented scores", () => {
  for (const input of [broadcast, low]) {
    const metrics = evaluateAnalysis(decodeAnalysis(input)).metrics;
    for (const id of ["footwork", "shot_selection"]) {
      expect(metrics.find((m) => m.id === id)).toMatchObject({
        status: "notMeasurable",
        score: null,
      });
    }
  }
  expect(
    evaluateAnalysis(decodeAnalysis(insufficient)).metrics.every(
      (m) => m.status === "insufficientSession",
    ),
  ).toBe(true);
});
it("excludes rejected deliveries from every measurement", () => {
  let r = decodeAnalysis(nets);
  for (const d of r.deliveries) r = reviewDelivery(r, d.id, { type: "reject" });
  expect(evaluateAnalysis(r).usableDeliveries).toBe(0);
  expect(evaluateAnalysis(r).metrics.every((m) => m.score === null)).toBe(true);
});
it("reviewing a leave clears contact timing and direction while preserving engine confidence", () => {
  const r = decodeAnalysis(nets),
    id = r.deliveries[0].id;
  const next = reviewDelivery(r, id, {
    type: "correct",
    shotType: "LEAVE",
    runs: 0,
  });
  expect(next.deliveries[0].shot!.type).toMatchObject({
    value: "LEAVE",
    confidence: 1,
    source: "USER_LABELED",
  });
  expect(next.deliveries[0].shot!.directionDeg).toBeUndefined();
  expect(next.deliveries[0].contact!.quality!.value).toBe("NO_CONTACT");
  expect(next.deliveries[0].contact!.timing).toBeUndefined();
  expect(next.deliveries[0].overallConfidence).toBe(
    r.deliveries[0].overallConfidence,
  );
  expect(r.deliveries[0].reviewState).not.toBe("CORRECTED");
  expect(() => reviewDelivery(r, id, { type: "correct", runs: -1 })).toThrow();
});
it("progress uses calendar dates and excludes simulated sessions by default", () => {
  const a = decodeAnalysis(nets);
  const b = { ...a, sessionId: "second", createdAt: "2026-03-01T00:00:00Z" };
  expect(progressTrends([a, b]).every((t) => t.points.length === 0)).toBe(true);
  const trends = progressTrends([a, b], true);
  expect(trends.find((t) => t.id === "footwork")!.points).toHaveLength(2);
  expect(
    trends
      .find((t) => t.id === "footwork")!
      .points.every((p) => Number.isFinite(p.timestamp)),
  ).toBe(true);
});
it("detects source fixture patterns with matching evidence and a known drill", () => {
  const result = evaluateAnalysis(decodeAnalysis(nets));
  const detected = result.patterns.filter((p) => p.status === "detected");
  expect(detected.length).toBeGreaterThan(0);
  expect(
    detected.some((p) => p.id === "back_of_length_forward_commitment"),
  ).toBe(true);
  for (const p of detected) {
    expect(p.evidenceIds.every((id) => p.sampleIds.includes(id))).toBe(true);
    expect(p.observation).not.toContain("{");
    expect(p.drill).toBeDefined();
  }
});
