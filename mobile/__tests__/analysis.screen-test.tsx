import React from "react";
import { describe, it, expect, jest, beforeEach } from "@jest/globals";
import { render, screen, fireEvent, waitFor } from "@testing-library/react-native";
import { Alert } from "react-native";
import { decodeAnalysis, evaluateAnalysis } from "@crick-routes/core/src/analysis";
import sample from "../../contract/fixtures/session-nets-pace-rhb.json";
import AnalysisScreen from "../src/features/analysis/AnalysisScreen";

const result = decodeAnalysis(sample);
const mockSession: { id: string; revision: number; title: string; result: typeof result; batterId?: string } = {
  id: "s1",
  revision: 1,
  title: "Nets · 12 Oct",
  result,
};
const mockJuniors = new Set<string>();
const mockRequestPhotos = jest.fn(async () => ({ granted: false, canAskAgain: true }));
const mockSave = jest.fn(async (s: typeof mockSession) => ({ ...s, revision: s.revision + 1 }));
let mockParams: Record<string, string> = {};
let mockList: (typeof mockSession)[] = [];

jest.mock("expo-router", () => ({
  router: { navigate: jest.fn(), push: jest.fn() },
  useLocalSearchParams: () => mockParams,
  useFocusEffect: (callback: () => void) => require("react").useEffect(callback, [callback]),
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
  requestPermissionsAsync: () => mockRequestPhotos(),
}));
jest.mock("../src/data/auth", () => ({ auth: { get: async () => ({ currentId: null, accounts: [] }) } }));
jest.mock("../src/data/database", () => ({
  database: async () => ({
    sessions: {
      list: async () => mockList,
      save: (s: typeof mockSession) => mockSave(s),
      importResult: async (r: typeof result) => {
        const imported = { id: r.sessionId, revision: 1, title: "NETS · 10/12/2026", result: r };
        mockList = [imported];
        return imported;
      },
    },
    preferences: { get: async () => ({ defaultHand: "RIGHT", autoSavePhotos: false, haptics: true, sunlight: false }) },
    videoDrafts: { list: async () => [] },
    roster: { get: async () => ({ teams: [], players: [{ id: "kid", name: "Aarav Sharma" }], revision: 0 }) },
    privacy: { juniors: async () => new Set(mockJuniors) },
    cameraLink: { settings: async () => ({ lookForClips: false, lastCheck: null, answers: {} }) },
  }),
}));

beforeEach(() => {
  mockJuniors.clear();
  mockParams = {};
  mockList = [mockSession];
  mockSave.mockClear();
});

async function openSession() {
  mockParams = { sessionId: "s1" };
  await render(<AnalysisScreen />);
  await screen.findByRole("tab", { name: "Pitch map" });
}

describe("Analysis", () => {
  it("starts with a short 3-step guide and How to record", async () => {
    await render(<AnalysisScreen />);
    expect(await screen.findByLabelText(/Step 1 of 3: Set up the phone/)).toBeTruthy();
    expect(screen.getByRole("button", { name: "How to record" })).toBeTruthy();
    expect(screen.getByRole("button", { name: /Nets · 12 Oct/ })).toBeTruthy();
  });
  it("shows a session with the ball strip, segments and an honest simulated tag", async () => {
    await openSession();
    expect(screen.getByLabelText("Simulated analysis. Not based on your real batting.")).toBeTruthy();
    for (const name of ["Pitch map", "Deliveries", "Skills"])
      expect(screen.getByRole("tab", { name })).toBeTruthy();
    // One ball-strip tick per delivery.
    expect(screen.getAllByRole("button", { name: /^Ball \d+ · / }).length).toBeGreaterThanOrEqual(result.deliveries.length);
  });
  it("makes the pitch map one adjustable element for VoiceOver", async () => {
    await openSession();
    const map = screen.getByRole("adjustable", { name: "Pitch map" });
    await fireEvent(map, "accessibilityAction", { nativeEvent: { actionName: "increment" } });
    await waitFor(() =>
      expect(screen.getByRole("adjustable", { name: "Pitch map" }).props.accessibilityValue.text).toMatch(/^Ball \d+ · /),
    );
  });
  it("reviews a ball from Deliveries and saves Looks right", async () => {
    await openSession();
    await fireEvent.press(screen.getByRole("tab", { name: "Deliveries" }));
    const first = result.deliveries[0]!;
    await fireEvent.press(screen.getAllByRole("button", { name: new RegExp(`^Ball ${first.index} · `) }).at(-1)!);
    // The review sheet for this ball is open before we confirm it.
    expect(await screen.findByRole("header", { name: `Ball ${first.index}` })).toBeTruthy();
    await fireEvent.press(await screen.findByRole("button", { name: "Looks right" }));
    // The save goes through the database mock asynchronously; allow for a loaded machine.
    await waitFor(() => expect(mockSave).toHaveBeenCalled(), { timeout: 5000 });
    const saved = mockSave.mock.calls[0]![0];
    expect(saved.result.deliveries.find((d) => d.id === first.id)?.reviewState).toBe("CONFIRMED");
  });
  it("watches the evidence for an insight when one is detected", async () => {
    await openSession();
    const detected = evaluateAnalysis(result).patterns.some(
      (p) => p.status === "detected" && p.evidenceIds.length,
    );
    const watch = screen.queryAllByRole("button", { name: /^Watch the \d+ balls?$/ });
    if (!detected) {
      expect(screen.getByText(/Nothing stood out in this session/)).toBeTruthy();
      return;
    }
    await fireEvent.press(watch[0]!);
    expect(await screen.findByRole("button", { name: "Next ball" })).toBeTruthy();
  });
  it("opens the example session with visible feedback (panel #8)", async () => {
    mockList = [];
    await render(<AnalysisScreen />);
    await fireEvent.press(await screen.findByRole("button", { name: "Try the example session" }));
    // The example opens: the session view with its segments and the simulated tag.
    expect(await screen.findByRole("tab", { name: "Pitch map" })).toBeTruthy();
    expect(screen.getByLabelText("Simulated analysis. Not based on your real batting.")).toBeTruthy();
    // Its old automatic title reads as words.
    expect(screen.getByText(/^Nets · /)).toBeTruthy();
  });
});

describe("a junior's practice clip on a shared phone (panel #10)", () => {
  type Buttons = { text?: string; onPress?: () => void }[];
  it("asks before opening from the list, and stays on the list on Cancel", async () => {
    mockJuniors.add("kid");
    mockList = [{ ...mockSession, batterId: "kid" }];
    const alert = jest.spyOn(Alert, "alert").mockImplementation((_t, _m, buttons) => {
      (buttons as Buttons).find((b) => b.text === "Cancel")!.onPress!();
    });
    await render(<AnalysisScreen />);
    await fireEvent.press(await screen.findByRole("button", { name: /Nets · 12 Oct/ }));
    await waitFor(() => expect(alert).toHaveBeenCalled());
    expect(alert.mock.calls[0]![0]).toBe("Open a junior's practice clip?");
    expect(alert.mock.calls[0]![1]).toMatch(/Aarav Sharma is marked as a junior/);
    expect(screen.queryByRole("tab", { name: "Pitch map" })).toBeNull();
    alert.mockRestore();
  });
  it("opens a linked clip after Open clip, and asks once per visit", async () => {
    mockJuniors.add("kid");
    mockList = [{ ...mockSession, batterId: "kid" }];
    mockParams = { sessionId: "s1" };
    const alert = jest.spyOn(Alert, "alert").mockImplementation((_t, _m, buttons) => {
      (buttons as Buttons).find((b) => b.text === "Open clip")!.onPress!();
    });
    await render(<AnalysisScreen />);
    expect(await screen.findByRole("tab", { name: "Pitch map" })).toBeTruthy();
    expect(alert).toHaveBeenCalledTimes(1);
    alert.mockRestore();
  });
  it("doesn't ask for an adult's clip", async () => {
    mockList = [{ ...mockSession, batterId: "kid" }];
    const alert = jest.spyOn(Alert, "alert");
    mockParams = { sessionId: "s1" };
    await render(<AnalysisScreen />);
    expect(await screen.findByRole("tab", { name: "Pitch map" })).toBeTruthy();
    expect(alert).not.toHaveBeenCalled();
    alert.mockRestore();
  });
});

describe("the camera clip scan (panel #10)", () => {
  it("says what it reads from Photos before it asks", async () => {
    mockRequestPhotos.mockClear();
    await render(<AnalysisScreen />);
    expect(await screen.findByText(/reads only the name, date and length of videos/)).toBeTruthy();
    expect(mockRequestPhotos).not.toHaveBeenCalled();
    await fireEvent(screen.getByLabelText("Look for new camera clips"), "valueChange", true);
    await waitFor(() => expect(mockRequestPhotos).toHaveBeenCalledTimes(1));
  });
});
