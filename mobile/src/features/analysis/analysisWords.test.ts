import { describe, it, expect } from "vitest";
import { decodeAnalysis } from "@crick-routes/core/src/analysis";
import sample from "../../../../contract/fixtures/session-nets-pace-rhb.json";
import { deliverySummary, pitchMapSummary, pitchPosition, words } from "./analysisWords";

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
