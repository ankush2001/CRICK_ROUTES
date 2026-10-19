import { describe, it, expect } from "vitest";
import { decodeAnalysis, type Delivery } from "@crick-routes/core/src/analysis";
import sample from "../../../../contract/fixtures/session-nets-pace-rhb.json";
import { deliverySummary, movementGapFor, movementSummary, pitchMapSummary, pitchPosition, words } from "./analysisWords";

describe("analysis words", () => {
  it("turns codes into words", () => {
    expect(words("COVER_DRIVE")).toBe("Cover drive");
    expect(words(undefined)).toBe("");
  });
  it("summarises a ball in words for rows and VoiceOver", () => {
    const d = decodeAnalysis(sample).deliveries[0]!;
    const text = deliverySummary(d);
    expect(text.startsWith(`Ball ${d.index} · `)).toBe(true);
    expect(text).not.toMatch(/[A-Z]{2,}_/); // no raw enum ids
  });
  it("keeps pitch points inside the drawing", () => {
    expect(pitchPosition({ x: 0, y: 10.06 })).toEqual({ left: 0.5, top: 0.5 });
    expect(pitchPosition({ x: 9, y: -5 })).toEqual({ left: 1, top: 1 });
  });
  it("speaks the pitch map summary", () => {
    expect(
      pitchMapSummary([
        { index: 1, confidence: 0.9 },
        { index: 2, confidence: 0.4 },
      ]),
    ).toBe("2 deliveries with a pitch point, 1 low confidence");
    expect(pitchMapSummary([{ index: 1, confidence: 0.9 }], 1)).toBe(
      "1 delivery with a pitch point. Ball 1 selected",
    );
  });
});

describe("why body movement is missing (contract 1.4)", () => {
  const base = decodeAnalysis(sample).deliveries;
  const ball = (i: number, extra: Partial<Delivery>): Delivery => {
    const { movement: _m, movementGap: _g, ...rest } = base[i % base.length]!;
    return { ...rest, id: `d${i}`, index: i, reviewState: "UNREVIEWED", ...extra } as Delivery;
  };
  const measured = (i: number) => ball(i, { movement: base.find((d) => d.movement)?.movement ?? { headStability: { value: 0.8, confidence: 0.9, source: "MODEL" } as never } });

  it("words each reason with a tip", () => {
    expect(movementGapFor(ball(1, { movementGap: "BATTER_HIDDEN" }))).toEqual({
      reason: "Batter hidden by the bowler",
      short: "hidden by the bowler",
      tip: "Film side-on so no one stands between the phone and the batter.",
    });
    expect(movementGapFor(ball(1, { movementGap: "BATTER_TOO_FAR" }))?.reason).toBe("Batter too far from the camera");
    expect(movementGapFor(ball(1, { movementGap: "BATTER_TOO_FAR" }))?.tip).toBe("Film side-on from about 10–15 m.");
    expect(movementGapFor(ball(1, { movementGap: "BATTER_NOT_FOUND" }))?.reason).toBe("Couldn't find the batter");
  });
  it("puts the reason in the ball's spoken summary", () => {
    expect(deliverySummary(ball(4, { movementGap: "BATTER_HIDDEN" }))).toMatch(/ · Batter hidden by the bowler$/);
  });
  it("counts the session: measured of total, then each reason", () => {
    const balls = [
      ...Array.from({ length: 10 }, (_, i) => measured(i + 1)),
      ball(11, { movementGap: "BATTER_HIDDEN" }),
      ball(12, { movementGap: "BATTER_HIDDEN" }),
    ];
    expect(movementSummary(balls)).toEqual({
      text: "Body movement measured on 10 of 12 balls · 2 hidden by the bowler",
      gapIds: ["d11", "d12"],
    });
  });
  it("lists every reason, leaves out rejected balls and never gives a reason to an unexplained ball", () => {
    const balls = [
      measured(1),
      ball(2, { movementGap: "BATTER_TOO_FAR" }),
      ball(3, { movementGap: "BATTER_NOT_FOUND" }),
      ball(4, {}),
      ball(5, { movementGap: "BATTER_HIDDEN", reviewState: "REJECTED" }),
    ];
    expect(movementSummary(balls)?.text).toBe(
      "Body movement measured on 1 of 4 balls · 1 too far from the camera · 1 batter not found · 1 not measured",
    );
  });
  it("shows nothing new for an older result without the field", () => {
    const old = [measured(1), ball(2, {}), ball(3, {})];
    expect(movementSummary(old)).toBeNull();
    expect(movementGapFor(old[1]!)).toBeNull();
    expect(deliverySummary(old[1]!)).not.toMatch(/Batter|batter/);
    for (const d of decodeAnalysis(sample).deliveries) expect(movementGapFor(d)).toBeNull();
  });
});
