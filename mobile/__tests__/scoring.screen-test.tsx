import React from "react";
import { describe, it, expect, jest, beforeEach } from "@jest/globals";
import { render, screen, fireEvent, waitFor, act } from "@testing-library/react-native";
import { AccessibilityInfo, Alert, StyleSheet } from "react-native";
import { day, sunlight } from "../src/design/palette";
import * as Haptics from "expo-haptics";
import { createMatch } from "../src/features/matches/matchSetup";
import { record, type Match } from "@crick-routes/core/src/scoring/match";
import MatchScreen from "../src/features/matches/MatchScreen";

let mockAccount: { id: string } | null = null;
jest.mock("../src/data/auth", () => ({
  auth: {
    get: async () => ({
      currentId: mockAccount?.id ?? null,
      accounts: mockAccount ? [mockAccount] : [],
    }),
  },
}));
jest.mock("../src/data/cloudSync", () => ({ queueMatchForSync: async () => {} }));
jest.mock("expo-haptics", () => ({
  notificationAsync: jest.fn(async () => {}),
  impactAsync: jest.fn(async () => {}),
  NotificationFeedbackType: { Success: "success", Warning: "warning", Error: "error" },
  ImpactFeedbackStyle: { Heavy: "heavy", Medium: "medium", Light: "light" },
}));
const mockSave = jest.fn<(match: Match, revision: number) => Promise<number>>();
let mockMatch: Match;
let mockParams: { matchId?: string } = {};
let mockPrefs: { haptics: boolean; sunlight?: boolean } | null = null;
const mockPrefSave = jest.fn(async (p: unknown) => p);
jest.mock("expo-router", () => ({
  router: { navigate: jest.fn(), push: jest.fn() },
  useLocalSearchParams: () => mockParams,
  useFocusEffect: (callback: () => void) => require("react").useEffect(callback, [callback]),
}));
jest.mock("../src/data/database", () => ({
  database: async () => ({
    matches: {
      get: async () => ({ match: mockMatch, revision: 1 }),
      list: async () => [{ match: mockMatch, revision: 1 }],
      save: (m: Match, r: number) => mockSave(m, r),
    },
    roster: {
      get: async () => ({ teams: mockMatch.teams, players: mockMatch.players, revision: 1 }),
    },
    ...(mockPrefs
      ? {
          preferences: {
            get: async () => ({ defaultHand: "RIGHT", autoSavePhotos: false, sunlight: false, ...mockPrefs }),
            save: (p: unknown) => mockPrefSave(p),
          },
        }
      : {}),
  }),
}));

const notify = Haptics.notificationAsync as unknown as jest.Mock;

beforeEach(() => {
  mockAccount = null;
  mockParams = {};
  mockPrefs = null;
  notify.mockClear();
  mockPrefSave.mockClear();
  mockSave.mockReset();
  mockSave.mockResolvedValue(2);
  mockMatch = createMatch({
    id: "m1",
    date: "2026-10-12T00:00:00Z",
    teams: [
      { id: "a", name: "Aces", shortName: "AC" },
      { id: "b", name: "Bees", shortName: "BE" },
    ],
    overs: 2,
    playersPerSide: 2,
    format: "standard",
  });
  mockMatch = record(mockMatch, { type: "toss", winner: "a", decision: "bat" });
  mockMatch = record(mockMatch, {
    type: "startInnings",
    batting: "a",
    striker: mockMatch.teams[0].playerIDs[0],
    nonStriker: mockMatch.teams[0].playerIDs[1],
    bowler: mockMatch.teams[1].playerIDs[0],
  });
});

async function open() {
  await render(<MatchScreen />);
  await fireEvent.press(await screen.findByRole("button", { name: /Aces v Bees/ }));
}

describe("scoring persistence UI", () => {
  it("rejects a scoring write if the account changed after opening", async () => {
    mockAccount = { id: "owner" };
    mockMatch.config.ownerAccountID = "owner";
    await open();
    mockAccount = { id: "other" };
    await fireEvent.press(screen.getByRole("button", { name: "Four" }));
    await waitFor(() =>
      expect(
        screen.getByText("Only the match owner or an assigned scorer can change this match."),
      ).toBeTruthy(),
    );
    expect(mockSave).not.toHaveBeenCalled();
  });
  it("shows owned matches as read only for other accounts", async () => {
    mockMatch.config.ownerAccountID = "owner";
    await open();
    expect(screen.getByText(/Read only/)).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: "Four" }));
    expect(mockSave).not.toHaveBeenCalled();
  });
  it("records retirement from the match actions without adding a delivery", async () => {
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "More actions" }));
    await fireEvent.press(screen.getByRole("button", { name: "Retire striker hurt" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(1));
    expect(mockSave.mock.calls[0][0].events.at(-1)).toEqual({
      type: "retiredHurt",
      player: mockMatch.teams[0].playerIDs[0],
    });
  });
  it("accepts a delivery only once while the durable save is pending", async () => {
    let resolve!: (n: number) => void;
    mockSave.mockImplementation(() => new Promise<number>((r) => { resolve = r; }));
    await open();
    const button = screen.getByRole("button", { name: "Four" });
    await fireEvent.press(button);
    await fireEvent.press(button);
    expect(mockSave).toHaveBeenCalledTimes(1);
    expect(screen.getByText("0/0")).toBeTruthy();
    await act(async () => resolve(2));
    expect(screen.getByText("4/0")).toBeTruthy();
  });
  it("shows a failed save and retains the last accepted score", async () => {
    mockSave.mockRejectedValue(new Error("Disk full"));
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Four" }));
    await waitFor(() => expect(screen.getByText("Disk full")).toBeTruthy());
    expect(screen.getByText("0/0")).toBeTruthy();
  });
  it("resumes the match selected from the Home card", async () => {
    mockParams = { matchId: "m1" };
    await render(<MatchScreen />);
    expect(await screen.findByRole("button", { name: "Dot ball" })).toBeTruthy();
  });
});

describe("scoring keypad, announcements and haptics", () => {
  it("has the 4-column pad with spoken labels", async () => {
    await open();
    for (const name of [
      "Dot ball", "1 run", "2 runs", "3 runs", "Four", "Six",
      "Wide", "No-ball", "Byes", "Leg byes", "Wicket", "Undo last event",
    ])
      expect(screen.getByRole("button", { name })).toBeTruthy();
  });
  it("announces the ball and the new score", async () => {
    const spy = jest.spyOn(AccessibilityInfo, "announceForAccessibility");
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Four" }));
    await waitFor(() =>
      expect(spy).toHaveBeenCalledWith("Four. Aces 4 for 0, 0.1 overs."),
    );
    spy.mockRestore();
  });
  it("plays a success haptic for a four and a six", async () => {
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Four" }));
    await waitFor(() => expect(notify).toHaveBeenCalledWith("success"));
    notify.mockClear();
    await fireEvent.press(screen.getByRole("button", { name: "Six" }));
    await waitFor(() => expect(notify).toHaveBeenCalledWith("success"));
  });
  it("plays no haptic for other runs or extras", async () => {
    await open();
    for (const name of ["Dot ball", "1 run", "3 runs", "Wide"]) {
      await fireEvent.press(screen.getByRole("button", { name }));
      await waitFor(() => expect(mockSave).toHaveBeenCalled());
    }
    expect(notify).not.toHaveBeenCalled();
  });
  it("plays a warning haptic for a wicket recorded from the OUT key", async () => {
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Wicket" }));
    await fireEvent.press(await screen.findByRole("button", { name: "Bowled" }));
    await fireEvent.press(screen.getByRole("button", { name: "Record wicket: Bowled" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(1));
    expect(mockSave.mock.calls[0][0].events.at(-1)).toMatchObject({
      type: "ball",
      wicket: { kind: "bowled" },
    });
    expect(notify).toHaveBeenCalledWith("warning");
  });
  it("plays no haptic when a boundary is undone", async () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 4, isBoundary: true });
    const alert = jest
      .spyOn(Alert, "alert")
      .mockImplementation((_t, _m, buttons) => buttons?.find((b) => b.text === "Undo")?.onPress?.());
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Undo last event" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(1));
    expect(mockSave.mock.calls[0][0].events.at(-1)?.type).toBe("startInnings");
    expect(notify).not.toHaveBeenCalled();
    alert.mockRestore();
  });
  it("never announces a failed undo as done (Maya B1)", async () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 4, isBoundary: true });
    mockSave.mockRejectedValue(new Error("Save conflict: reload this match before scoring again."));
    const spy = jest.spyOn(AccessibilityInfo, "announceForAccessibility");
    const alert = jest
      .spyOn(Alert, "alert")
      .mockImplementation((_t, _m, buttons) => buttons?.find((b) => b.text === "Undo")?.onPress?.());
    await open();
    spy.mockClear(); // ignore anything still settling from earlier tests
    await fireEvent.press(screen.getByRole("button", { name: "Undo last event" }));
    await waitFor(() =>
      expect(screen.getByText("Save conflict: reload this match before scoring again.")).toBeTruthy(),
    );
    expect(spy).not.toHaveBeenCalledWith("Last event undone.");
    expect(screen.getByText("4/0")).toBeTruthy();
    alert.mockRestore();
    spy.mockRestore();
  });
  it("announces a successful undo", async () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 4, isBoundary: true });
    const spy = jest.spyOn(AccessibilityInfo, "announceForAccessibility");
    const alert = jest
      .spyOn(Alert, "alert")
      .mockImplementation((_t, _m, buttons) => buttons?.find((b) => b.text === "Undo")?.onPress?.());
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Undo last event" }));
    await waitFor(() => expect(spy).toHaveBeenCalledWith("Last event undone."));
    alert.mockRestore();
    spy.mockRestore();
  });
  it("respects the haptics setting", async () => {
    mockPrefs = { haptics: false };
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Four" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalled());
    expect(notify).not.toHaveBeenCalled();
  });
});

describe("Sunlight mode is remembered on this phone", () => {
  const scoreColour = () => StyleSheet.flatten(screen.getByText("0/0").props.style).color;
  it("opens scoring in Sunlight when it was on last time", async () => {
    mockPrefs = { haptics: true, sunlight: true };
    await open();
    expect(scoreColour()).toBe(sunlight.textPrimary);
  });
  it("opens in the normal palette when it was off", async () => {
    mockPrefs = { haptics: true, sunlight: false };
    await open();
    expect(scoreColour()).toBe(day.textPrimary); // the test renderer reports light mode
  });
  it("saves the Match actions toggle", async () => {
    mockPrefs = { haptics: true, sunlight: false };
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "More actions" }));
    await fireEvent(screen.getByLabelText("Sunlight mode"), "valueChange", true);
    await waitFor(() =>
      expect(mockPrefSave).toHaveBeenCalledWith(expect.objectContaining({ sunlight: true, haptics: true })),
    );
    expect(scoreColour()).toBe(sunlight.textPrimary);
  });
});
