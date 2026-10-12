import { it, expect } from "vitest";
import real from "../../../contract/fixtures/session-ondevice-pose-ball.json";
import simulated from "../../../contract/fixtures/session-nets-pace-rhb.json";
import { decodeAnalysis } from "../src/analysis";
import {
  speedEstimate,
  compareSpeeds,
  speedHUD,
  liveSpell,
  reconcileSpell,
  spellStats,
  speedCallout,
  type LiveSpeedBall,
} from "../src/speedGun";
const ball = (
  number: number,
  kph: number | null,
  low = 0,
  high = 0,
  release = number * 30,
): LiveSpeedBall => ({
  number,
  release,
  speedKph: kph,
  speedLowKph: kph === null ? null : low,
  speedHighKph: kph === null ? null : high,
  speedConfidence: 0.9,
  speedGap: kph === null ? "bounceNotFound" : null,
});
const live = [
  ball(1, 104.3, 96.2, 112.5),
  ball(2, null),
  ball(3, 112.4, 104.2, 120.1),
];
it("rejects missing inverted nonfinite and unbounded speed estimates", () => {
  for (const tuple of [
    [100, null, 110],
    [100, 110, 90],
    [Infinity, 90, 110],
    [100, -1, 110],
    [0, 0, 1],
  ])
    expect(speedEstimate(...(tuple as [number, number, number]))).toBeNull();
});
it("always pairs HUD estimate with range and treats gaps equally", () => {
  const h = speedHUD(live, 4);
  expect(h.headline).toBe("≈ 112 km/h · 104–120 · Beta");
  expect(h.overText).toBe("Over 2 · ball 1");
  expect(h.stats.median?.speed.kph).toBe(108.4);
  expect(h.stats.median?.sampleSize).toBe(2);
  expect(speedHUD(live.slice(0, 2)).headline).toBe("Not measured");
});
it("claims clearly faster only for nonoverlapping ranges", () => {
  const base = { kph: 100, lowKph: 95, highKph: 104 };
  expect(compareSpeeds({ kph: 110, lowKph: 104, highKph: 116 }, base)).toBe(
    "noClearDifference",
  );
  expect(compareSpeeds({ kph: 110, lowKph: 105, highKph: 116 }, base)).toBe(
    "clearlyFaster",
  );
});
it("keeps only last six trend balls including unmeasured gaps", () => {
  const hud = speedHUD(
    Array.from({ length: 8 }, (_, i) =>
      ball(i + 1, i === 4 ? null : 100 + i, 92 + i, 108 + i),
    ),
  );
  expect(hud.trend.map((b) => b.number)).toEqual([3, 4, 5, 6, 7, 8]);
  expect(hud.trend[2].speed).toBeNull();
  expect(hud.trendText).toBe("No clear change over the last 6 balls");
});
it("voice uses approximate ranged values or explains a gap", () => {
  expect(speedCallout(ball(4, 112.4, 104.2, 120.1))).toBe(
    "Ball 4: about 112, between 104 and 120.",
  );
  expect(speedCallout(ball(5, null))).toBe(
    "Ball 5: not measured: bounce not seen.",
  );
});
it("caps confidence and labels live spells unchecked", () => {
  const spell = liveSpell(live, {
    recordedAt: "2026-10-12T00:00:00Z",
    skippedLive: 1,
  });
  expect(spell.isReconciled).toBe(false);
  expect(spellStats(spell).ballCount).toBe(4);
  expect(spell.balls[0].confidence).toBe(0.75);
});
it("reconciles authoritative postrecord speeds and excludes not confirmed live balls from stats", () => {
  const rows = [
    ball(1, 110, 102, 118, 3.4),
    ball(2, 120, 114, 126, 7.7),
    ball(3, 99, 90, 108, 12.1),
    ball(4, null, 0, 0, 16.6),
    ball(5, 101, 93, 109, 40),
    ball(6, null, 0, 0, 63.95),
  ];
  const spell = reconcileSpell(rows, decodeAnalysis(real), {
    recordedAt: real.createdAt,
  })!;
  expect(spell.balls.find((b) => b.id === "d001")?.check).toBe("confirmed");
  expect(spell.balls.find((b) => b.id === "d002")?.check).toBe("updated");
  expect(spell.balls.find((b) => b.id === "d003")?.speed).toBeNull();
  expect(spell.balls.find((b) => b.id === "live-5")?.check).toBe(
    "notConfirmed",
  );
  expect(spellStats(spell).measuredCount).toBe(3);
  expect(spellStats(spell).fastest?.speed.kph).toBe(112.4);
});
it("does not reconcile demo data, failed analysis, or rejected/manual speeds", () => {
  expect(
    reconcileSpell(live, decodeAnalysis(simulated), {
      recordedAt: real.createdAt,
    }),
  ).toBeNull();
  const r = decodeAnalysis(real);
  r.status = "FAILED";
  expect(reconcileSpell([], r, { recordedAt: r.createdAt })).toBeNull();
  r.status = "COMPLETED";
  r.deliveries[0].reviewState = "REJECTED";
  r.deliveries[1].ball!.speedKph!.source = "USER_LABELED";
  const spell = reconcileSpell([], r, { recordedAt: r.createdAt })!;
  expect(spellStats(spell).measuredCount).toBe(1);
});
it("matches a live release to at most one postrecord delivery within quarter-second", () => {
  const r = decodeAnalysis(real);
  const spell = reconcileSpell(
    [ball(1, 110, 102, 118, 3.4), ball(2, 110, 102, 118, 3.4)],
    r,
    { recordedAt: r.createdAt },
  )!;
  expect(spell.balls.filter((b) => b.check === "confirmed")).toHaveLength(1);
  expect(spell.balls.filter((b) => b.check === "notConfirmed")).toHaveLength(1);
});
it("does not mix multiple bowlers into one fastest-spell statistic", () => {
  const r = decodeAnalysis(real);
  r.context.bowlers.push({ id: "other", name: "Other", type: "PACE" });
  expect(() => reconcileSpell([], r, { recordedAt: r.createdAt })).toThrow(
    "bowler",
  );
});
it("keeps measured short practice spells even below the pattern sample threshold", () => {
  const r = decodeAnalysis(real);
  r.status = "INSUFFICIENT_DATA";
  expect(
    spellStats(reconcileSpell([], r, { recordedAt: r.createdAt })!)
      .measuredCount,
  ).toBe(3);
});
