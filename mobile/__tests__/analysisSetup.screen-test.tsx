import React from "react";
import { describe, it, expect, jest, beforeEach } from "@jest/globals";
import { render, screen, fireEvent, waitFor } from "@testing-library/react-native";
import { AccessibilityInfo, StyleSheet } from "react-native";
import { PitchCamera } from "@crick-routes/core/src/analysis/ballCalibration";
import { AnalysisSetup } from "../src/features/capture/AnalysisSetup";

/**
 * Analysis rescue B: three questions with pictures, More details, optional pitch marking and one
 * Analyse button. Everything native is mocked; the card and its rules are real.
 */
let mockFontScale = 1;
jest.mock("react-native/Libraries/Utilities/useWindowDimensions", () => ({
  __esModule: true,
  default: () => ({ width: 390, height: 844, scale: 3, fontScale: mockFontScale }),
}));
jest.mock("expo-router", () => ({
  useFocusEffect: (callback: () => void) => require("react").useEffect(callback, [callback]),
}));
jest.mock("expo-video", () => ({
  useVideoPlayer: () => ({ pause: () => {}, seekBy: () => {}, play: () => {} }),
  VideoView: () => null,
}));
const mockAnalyze = jest.fn(async (..._args: unknown[]) => ({ id: "result" }));
jest.mock("../src/data/nativeAnalysisEngine", () => ({
  analysisEngine: {
    metadata: async () => ({
      durationSeconds: 240,
      width: 1080,
      height: 1920,
      fps: 60,
      fileSizeBytes: 50_000_000,
      hasVideoTrack: true,
      hasAudio: true,
      fileName: "IMG_0001.MOV",
      make: "Apple",
      model: "iPhone 16",
    }),
    capabilities: async () => ({ available: true, platform: "ios", measurements: [], unavailable: [], live: false, reason: "Runs on this phone." }),
    analyze: (...args: unknown[]) => mockAnalyze(...args),
  },
}));
jest.mock("../src/data/videoRepository", () => ({
  readVideoSourceInfo: async () => null,
  readLiveVideoInfo: async () => null,
}));
jest.mock("../src/data/database", () => ({
  database: async () => ({
    cameraLink: {
      settings: async () => ({ lookForClips: false, lastCheck: null, answers: {} }),
      clip: async () => null,
      saveClip: async () => {},
      remember: async () => {},
    },
  }),
}));
let mockMemory: unknown = null;
const mockWrite = jest.fn();
jest.mock("../src/features/capture/setupMemory", () => ({
  readSetupMemory: () => mockMemory,
  writeSetupMemory: (a: unknown) => mockWrite(a),
}));

const onResult = jest.fn(async (..._args: unknown[]) => {});
const players = [
  { id: "p1", name: "Asha Rao", battingHand: "LEFT" },
  { id: "p2", name: "Ben Ali" },
];
let presses = 0;
async function tap(name: string | RegExp) {
  presses++;
  await fireEvent.press(screen.getByRole("button", { name }));
}
async function renderCard() {
  await render(
    <AnalysisSetup sessionId="s1" videoUri="file:///video.mov" onResult={onResult} defaultHand="RIGHT" players={players} />,
  );
  // The camera check resolves by itself for an iPhone video.
  await screen.findByText(/fps$/, { includeHiddenElements: true });
}
const analyse = () => screen.getByRole("button", { name: "Analyse" });
const request = () => mockAnalyze.mock.calls[0]![0] as Record<string, unknown>;

beforeEach(() => {
  mockFontScale = 1;
  mockMemory = null;
  presses = 0;
  mockAnalyze.mockClear();
  mockWrite.mockClear();
  onResult.mockClear();
  jest.spyOn(AccessibilityInfo, "isScreenReaderEnabled").mockResolvedValue(false);
});

describe("Analyse this video", () => {
  it("first time: three taps to Analyse (where, nets or match, Analyse)", async () => {
    await renderCard();
    expect(analyse().props.accessibilityState.disabled).toBe(true);
    expect(screen.getByText("Answer where the phone was and nets or match to analyse.")).toBeTruthy();
    await tap("Side-on, best for batting");
    await tap("Nets");
    await waitFor(() => expect(analyse().props.accessibilityState.disabled).toBe(false));
    await tap("Analyse");
    await waitFor(() => expect(mockAnalyze).toHaveBeenCalled());
    expect(presses).toBe(3);
    expect(request()).toMatchObject({ cameraPosition: "SIDE_ON_OFF", mode: "NETS", battingHand: "RIGHT" });
    expect(request().calibration).toBeUndefined();
    expect(mockWrite).toHaveBeenCalledWith(expect.objectContaining({ spot: "SIDE_ON", kind: "NETS" }));
  });
  it("with remembered answers: one tap", async () => {
    mockMemory = { spot: "BEHIND_BATTER", kind: "MATCH", batterId: "p1" };
    await renderCard();
    await waitFor(() => expect(analyse().props.accessibilityState.disabled).toBe(false));
    await tap("Analyse");
    await waitFor(() => expect(onResult).toHaveBeenCalled());
    expect(presses).toBe(1);
    expect(request()).toMatchObject({ cameraPosition: "BEHIND_BATTER", mode: "MATCH", battingHand: "LEFT" });
    expect(onResult.mock.calls[0]![1]).toEqual({ batterId: "p1" });
  });
  it("asks the hand only when the batter's hand isn't saved", async () => {
    await renderCard();
    expect(screen.getByLabelText("Which hand do they bat with?")).toBeTruthy();
    await tap("Asha Rao");
    expect(screen.queryByLabelText("Which hand do they bat with?")).toBeNull();
    await tap("Ben Ali");
    expect(screen.getByLabelText("Which hand do they bat with?")).toBeTruthy();
  });
  it("keeps bowler, ball and recording under More details, summed up while closed", async () => {
    await renderCard();
    expect(screen.queryByLabelText("Bowler name")).toBeNull();
    expect(screen.getByText("Phone on a stand · Bowler 1, pace · ball not set")).toBeTruthy();
    await tap("More details");
    expect(screen.getByLabelText("Bowler name")).toBeTruthy();
    expect(screen.getByLabelText("Ball")).toBeTruthy();
    expect(screen.getByLabelText("How was it filmed?")).toBeTruthy();
    // Nothing to fix in the camera check, so it stays folded away.
    expect(screen.getByRole("button", { name: "Change camera details" })).toBeTruthy();
  });
  it("behind the bowler: says what this spot can measure, and the skip path analyses movement", async () => {
    await renderCard();
    await tap("Behind the bowler");
    expect(screen.getByLabelText(/From here we can measure length and speed. For footwork and head position, film side-on/)).toBeTruthy();
    expect(screen.getByText("Skip: we’ll still analyse batting movement.")).toBeTruthy();
    await tap("Match");
    await tap("Analyse");
    await waitFor(() => expect(mockAnalyze).toHaveBeenCalled());
    expect(request()).toMatchObject({ cameraPosition: "BEHIND_BOWLER", mode: "MATCH" });
    expect(request().calibration).toBeUndefined();
  });
  it("marks the pitch in six taps, shows the fitted pitch and sends it after Yes", async () => {
    await renderCard();
    await tap("Behind the bowler");
    await tap("Nets");
    await tap("Mark the pitch");
    // A tripod behind the bowler; the frame fills a 1080 × 1920 box so 1 pt = 1 px.
    await fireEvent(screen.getByTestId("pitch-frame"), "layout", { nativeEvent: { layout: { width: 1080, height: 1920 } } });
    const cam = new PitchCamera([1300, -0.05, 0.02, 0.01, 0.1, -5, 2.4], 1080, 1920);
    const worlds: [number, number, number][] = [[0, 20.12, 0], [0, 0, 0], [-1.32, 18.9, 0], [1.32, 18.9, 0], [-1.32, 1.22, 0], [1.32, 1.22, 0]];
    expect(screen.getByText(/^1 of 6 · Tap the bottom of the far stumps/)).toBeTruthy();
    for (const w of worlds) {
      const p = cam.project(w).point;
      await fireEvent.press(screen.getAllByRole("button").find((b) => /^Tap /.test(b.props.accessibilityLabel))!, {
        nativeEvent: { locationX: p.u, locationY: p.v },
      });
    }
    expect(screen.getByText("Does this pitch line up?")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: "Yes, it lines up" }));
    expect(screen.getByText(/Pitch marked/)).toBeTruthy();
    await tap("Analyse");
    await waitFor(() => expect(mockAnalyze).toHaveBeenCalled());
    const cal = request().calibration as { method: string; extraImagePoints: unknown[] };
    expect(cal.method).toBe("TAP_STUMPS_BOTH_ENDS");
    expect(cal.extraImagePoints).toHaveLength(2);
  });
  it("never asks a VoiceOver user to tap points", async () => {
    (AccessibilityInfo.isScreenReaderEnabled as jest.Mock).mockReset();
    jest.spyOn(AccessibilityInfo, "isScreenReaderEnabled").mockResolvedValue(true);
    await renderCard();
    await tap("Behind the bowler");
    await screen.findByText(/needs someone who can see the picture/);
    expect(screen.queryByRole("button", { name: "Mark the pitch" })).toBeNull();
    await tap("Nets");
    await tap("Analyse");
    await waitFor(() => expect(mockAnalyze).toHaveBeenCalled());
    expect(request().calibration).toBeUndefined();
  });
  it("stacks the camera-spot pictures at the largest text size", async () => {
    mockFontScale = 3;
    await renderCard();
    const group = screen.getByLabelText("Where was the phone?");
    const row = group.children.find((c) => typeof c !== "string" && StyleSheet.flatten((c as { props: { style?: import("react-native").StyleProp<import("react-native").ViewStyle> } }).props.style)?.flexDirection);
    expect(StyleSheet.flatten((row as { props: { style?: import("react-native").StyleProp<import("react-native").ViewStyle> } }).props.style)).toMatchObject({ flexDirection: "column" });
    for (const name of ["Side-on, best for batting", "Behind the bowler", "Behind the batter", "Analyse"])
      expect(screen.getByRole("button", { name })).toBeTruthy();
  });
});
