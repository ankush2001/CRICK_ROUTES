import React from "react";
import { describe, it, expect, jest, beforeEach } from "@jest/globals";
import { render, screen, fireEvent } from "@testing-library/react-native";
import { decodeAnalysis, type AnalysisResult } from "@crick-routes/core/src/analysis";
import sample from "../../contract/fixtures/session-nets-pace-rhb.json";
import { SessionView } from "../src/features/analysis/SessionView";
import { ReviewSheet } from "../src/features/analysis/ReviewSheet";

/**
 * Follow-up E: a ball with no body measurements says why (contract 1.4 movementGap), the session
 * counts them, and an older result without the field looks as it did. Also at the largest text.
 */
let mockFontScale = 1;
jest.mock("react-native/Libraries/Utilities/useWindowDimensions", () => ({
  __esModule: true,
  default: () => ({ width: 390, height: 844, scale: 3, fontScale: mockFontScale }),
}));
jest.mock("expo-video", () => ({
  useVideoPlayer: () => ({ status: "idle", currentTime: 0, play: () => {}, seekBy: () => {}, pause: () => {} }),
  VideoView: () => null,
}));

jest.mock("expo-media-library", () => ({
  Asset: class {},
  Query: class {},
  AssetField: {},
  MediaType: { VIDEO: "video" },
  getPermissionsAsync: async () => ({ granted: false, canAskAgain: true }),
  requestPermissionsAsync: async () => ({ granted: false, canAskAgain: true }),
}));

const old = decodeAnalysis(sample);
function withGaps(): AnalysisResult {
  const r: AnalysisResult = JSON.parse(JSON.stringify(old));
  const gap = (i: number, code: "BATTER_HIDDEN" | "BATTER_TOO_FAR") => {
    delete r.deliveries[i]!.movement;
    r.deliveries[i]!.movementGap = code;
  };
  gap(1, "BATTER_HIDDEN");
  gap(2, "BATTER_HIDDEN");
  gap(3, "BATTER_TOO_FAR");
  r.warnings.push({
    code: "BATTER_NOT_VISIBLE",
    message: "Balls 2, 3: batter hidden at release (usually by the bowler); Ball 4: batter too far from the camera.",
    affects: ["POSE"],
  });
  return r;
}
const total = old.deliveries.length;

function session(result: AnalysisResult) {
  return render(
    <SessionView
      session={{ id: "s1", revision: 1, title: "Match", result } as never}
      players={[]}
      busy={false}
      run={async (w) => w()}
      save={async () => {}}
      onBack={() => {}}
      onDeleted={async () => {}}
    />,
  );
}

beforeEach(() => {
  mockFontScale = 1;
});

describe("why body movement is missing", () => {
  it("counts the session and replaces the long warning with the count", async () => {
    await session(withGaps());
    expect(
      screen.getByText(`Body movement measured on ${total - 3} of ${total} balls · 2 hidden by the bowler · 1 too far from the camera`),
    ).toBeTruthy();
    expect(screen.queryByText(/batter hidden at release/)).toBeNull();
    await fireEvent.press(screen.getByRole("button", { name: "Watch the 3 balls without body movement" }));
    expect(await screen.findByText(/No body movement · ball 1 of 3/)).toBeTruthy();
  });
  it("says each ball's reason in the Deliveries list and its VoiceOver label", async () => {
    const r = withGaps();
    await session(r);
    await fireEvent.press(screen.getByRole("tab", { name: "Deliveries" }));
    const row = screen.getAllByRole("button", { name: new RegExp(`^Ball ${r.deliveries[1]!.index} · .* · Batter hidden by the bowler( · |$)`) });
    expect(row.length).toBeGreaterThan(0);
    expect(screen.getAllByRole("button", { name: new RegExp(`^Ball ${r.deliveries[3]!.index} · .* · Batter too far from the camera( · |$)`) }).length).toBeGreaterThan(0);
  });
  it("shows the reason and a tip in the review sheet, as one spoken element", async () => {
    const d = withGaps().deliveries[3]!;
    await render(<ReviewSheet delivery={d} position="4 of 84" busy={false} simulated={false} review={() => {}} onClose={() => {}} />);
    expect(screen.getByText("Batter too far from the camera")).toBeTruthy();
    expect(screen.getByText("Film side-on from about 10–15 m.")).toBeTruthy();
    expect(
      screen.getByLabelText("Body movement not measured. Batter too far from the camera. Film side-on from about 10–15 m."),
    ).toBeTruthy();
  });
  it("leaves an older result without the field as it was", async () => {
    await session(old);
    expect(screen.queryByText(/Body movement measured on/)).toBeNull();
    expect(screen.queryByRole("button", { name: /without body movement/ })).toBeNull();
    await fireEvent.press(screen.getByRole("tab", { name: "Deliveries" }));
    expect(screen.queryAllByRole("button", { name: /Batter (hidden|too far)|Couldn't find the batter/ })).toHaveLength(0);
    await render(<ReviewSheet delivery={old.deliveries[0]!} position="1 of 84" busy={false} simulated review={() => {}} onClose={() => {}} />);
    expect(screen.queryByText(/Body movement not measured/)).toBeNull();
  });
  it("keeps the words whole and the buttons full width at the largest text", async () => {
    mockFontScale = 3;
    await session(withGaps());
    expect(screen.getByText(/^Body movement measured on/)).toBeTruthy();
    expect(screen.getByRole("button", { name: "Watch the 3 balls without body movement" })).toBeTruthy();
    const d = withGaps().deliveries[1]!;
    await render(<ReviewSheet delivery={d} position="2 of 84" busy={false} simulated={false} review={() => {}} onClose={() => {}} />);
    const reason = screen.getByText("Batter hidden by the bowler");
    // No fixed height or line limit that would cut the reason off at large text.
    expect(reason.props.numberOfLines).toBeUndefined();
    expect(reason.props.textBreakStrategy).toBe("simple");
  });
});
