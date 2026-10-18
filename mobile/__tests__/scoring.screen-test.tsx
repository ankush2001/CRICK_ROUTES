import React from "react";
import { describe, it, expect, jest, beforeEach } from "@jest/globals";
import { render, screen, fireEvent, waitFor, act, within } from "@testing-library/react-native";
import { AccessibilityInfo, Alert, StyleSheet } from "react-native";
import { day, sunlight } from "../src/design/palette";
import * as Haptics from "expo-haptics";
import { createMatch } from "../src/features/matches/matchSetup";
import { record, type Match } from "@crick-routes/core/src/scoring/match";
import MatchScreen, { bannerMs } from "../src/features/matches/MatchScreen";
import { direction, fieldGeometry } from "../src/components/fieldGeometry";

/** The phone's window and text size (jest-expo's default reports a 2× font scale). */
let mockWindow = { width: 390, height: 844, scale: 3, fontScale: 1 };
jest.mock("react-native/Libraries/Utilities/useWindowDimensions", () => ({
  __esModule: true,
  default: () => mockWindow,
}));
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
const mockShareScorecard = jest.fn<(match: unknown, fileName?: string) => Promise<void>>();
jest.mock("../src/features/sharing/shareScorecard", () => ({
  shareScorecard: (m: unknown, f?: string) => mockShareScorecard(m, f),
  shareCSV: async () => {},
}));
jest.mock("expo-haptics", () => ({
  notificationAsync: jest.fn(async () => {}),
  impactAsync: jest.fn(async () => {}),
  NotificationFeedbackType: { Success: "success", Warning: "warning", Error: "error" },
  ImpactFeedbackStyle: { Heavy: "heavy", Medium: "medium", Light: "light" },
}));
const mockSave = jest.fn<(match: Match, revision: number) => Promise<number>>();
let mockMatch: Match;
let mockRoster: Match["players"] | null = null;
const mockRosterSave = jest.fn<(r: unknown) => void>();
let mockParams: { matchId?: string } = {};
let mockPrefs: { haptics: boolean; sunlight?: boolean; shotPlacement?: "off" | "boundaries" | "every" } | null = null;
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
      get: async () => ({ teams: mockMatch.teams, players: mockRoster ?? mockMatch.players, revision: 1 }),
      save: async (r: { players: Match["players"] }) => {
        mockRosterSave(r);
        mockRoster = r.players;
        return { ...r, revision: 2 };
      },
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
  mockWindow = { width: 390, height: 844, scale: 3, fontScale: 1 };
  mockAccount = null;
  mockParams = {};
  mockPrefs = null;
  mockRoster = null;
  mockRosterSave.mockClear();
  notify.mockClear();
  mockPrefSave.mockClear();
  mockSave.mockReset();
  mockSave.mockResolvedValue(2);
  mockMatch = started(2);
});

/** Aces batting against Bees, toss and openers done. */
function started(playersPerSide: number): Match {
  let m = createMatch({
    id: "m1",
    date: "2026-10-12T00:00:00Z",
    teams: [
      { id: "a", name: "Aces", shortName: "AC" },
      { id: "b", name: "Bees", shortName: "BE" },
    ],
    overs: 2,
    playersPerSide,
    format: "standard",
  });
  m = record(m, { type: "toss", winner: "a", decision: "bat" });
  return record(m, {
    type: "startInnings",
    batting: "a",
    striker: m.teams[0].playerIDs[0],
    nonStriker: m.teams[0].playerIDs[1],
    bowler: m.teams[1].playerIDs[0],
  });
}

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
      // A four opens "Where did it go?" (boundaries only by default), said in the same breath.
      expect(spy).toHaveBeenCalledWith(
        "Four. Aces 4 for 0, 0.1 overs. Where did it go? Pick a region, or Skip.",
      ),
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
  it("plays no haptic when a boundary is undone, and undoes in one tap", async () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 4, isBoundary: true });
    const alert = jest.spyOn(Alert, "alert");
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Undo last event" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(1));
    expect(mockSave.mock.calls[0][0].events.at(-1)?.type).toBe("startInnings");
    expect(alert).not.toHaveBeenCalled(); // founder decision: no confirmation, Redo instead
    expect(notify).not.toHaveBeenCalled();
    alert.mockRestore();
  });
  it("never announces a failed undo as done, and offers no Redo (Maya B1)", async () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 4, isBoundary: true });
    mockSave.mockRejectedValue(new Error("Save conflict: reload this match before scoring again."));
    const spy = jest.spyOn(AccessibilityInfo, "announceForAccessibility");
    await open();
    spy.mockClear();
    await fireEvent.press(screen.getByRole("button", { name: "Undo last event" }));
    await waitFor(() =>
      expect(screen.getByText("Save conflict: reload this match before scoring again.")).toBeTruthy(),
    );
    expect(spy.mock.calls.flat().some((m) => /Undone/.test(String(m)))).toBe(false);
    expect(screen.getByText("4/0")).toBeTruthy();
    expect(screen.queryByTestId("redoBar")).toBeNull();
    spy.mockRestore();
  });
  it("offers Reload right where a save conflict is shown (Maya should-fix 3)", async () => {
    mockSave.mockRejectedValue(new Error("Save conflict: reload this match before scoring again."));
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "1 run" }));
    await fireEvent.press(await screen.findByRole("button", { name: "Reload match" }));
    await waitFor(() => expect(screen.queryByText(/Save conflict/)).toBeNull());
  });
});

describe("one-tap Undo with a Redo bar", () => {
  const striker = () => mockMatch.players.find((p) => p.id === mockMatch.teams[0].playerIDs[0])!.name;
  /** The match as the screen last saved it. */
  const lastSaved = () => mockSave.mock.calls.at(-1)![0];
  it("names what was undone, announces it, and Redo restores the identical match", async () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 4, isBoundary: true });
    const original = mockMatch.events;
    const spy = jest.spyOn(AccessibilityInfo, "announceForAccessibility");
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Undo last event" }));
    expect(await screen.findByText(`Undone: Four to ${striker()}`)).toBeTruthy();
    expect(spy).toHaveBeenCalledWith(`Undone: Four to ${striker()}. Redo available.`);
    expect(screen.getByText("0/0")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: `Redo Four to ${striker()}` }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(2));
    expect(lastSaved().events).toEqual(original);
    expect(screen.getByText("4/0")).toBeTruthy();
    expect(screen.queryByTestId("redoBar")).toBeNull();
    // Redo restores a boundary silently: no haptic, no celebration.
    expect(notify).not.toHaveBeenCalled();
    spy.mockRestore();
  });
  it("stacks several undos and redoes them in order", async () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 4, isBoundary: true });
    mockMatch = record(mockMatch, { type: "ball", extra: "wide" });
    const original = mockMatch.events;
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Undo last event" }));
    expect(await screen.findByText("Undone: Wide")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: "Undo last event" }));
    expect(await screen.findByText(`Undone: Four to ${striker()} (+1 more)`)).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: `Redo Four to ${striker()}` }));
    expect(await screen.findByText("Undone: Wide")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: "Redo Wide" }));
    await waitFor(() => expect(screen.queryByTestId("redoBar")).toBeNull());
    expect(lastSaved().events).toEqual(original);
  });
  it("clears Redo when a new ball is recorded", async () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 2 });
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Undo last event" }));
    expect(await screen.findByTestId("redoBar")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: "1 run" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(2));
    expect(screen.queryByTestId("redoBar")).toBeNull();
  });
  it("names non-ball events", async () => {
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Undo last event" }));
    expect(await screen.findByText("Undone: Start of innings")).toBeTruthy();
  });
});

describe("Maya's scoring should-fixes", () => {
  it("speaks exactly one announcement after a wicket (the prompt isn't repeated)", async () => {
    mockMatch = started(3);
    const spy = jest.spyOn(AccessibilityInfo, "announceForAccessibility");
    await open();
    spy.mockClear();
    await fireEvent.press(screen.getByRole("button", { name: "Wicket" }));
    await fireEvent.press(await screen.findByRole("button", { name: "Bowled" }));
    await fireEvent.press(screen.getByRole("button", { name: "Record wicket: Bowled" }));
    await waitFor(() => expect(screen.getAllByText("Next batter").length).toBeGreaterThan(0));
    expect(spy.mock.calls).toEqual([["Wicket, bowled. Aces 0 for 1, 0.1 overs. Choose the next batter."]]);
    spy.mockRestore();
  });
  it("keeps the delivery sheet open with its input when the save fails", async () => {
    mockSave.mockRejectedValueOnce(new Error("Disk full"));
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Wicket" }));
    await fireEvent.press(await screen.findByRole("button", { name: "Bowled" }));
    await fireEvent.press(screen.getByRole("button", { name: "Record wicket: Bowled" }));
    await waitFor(() => expect(screen.getAllByText("Disk full").length).toBeGreaterThan(0));
    // Still open, still on Bowled: one more tap retries.
    await fireEvent.press(screen.getByRole("button", { name: "Record wicket: Bowled" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(2));
    await waitFor(() => expect(screen.queryByRole("button", { name: "Record wicket: Bowled" })).toBeNull());
  });
  it("keeps the keys at full strength while a save is pending", async () => {
    let resolve!: (n: number) => void;
    mockSave.mockImplementation(() => new Promise<number>((r) => { resolve = r; }));
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "1 run" }));
    const key = screen.getByRole("button", { name: "2 runs" });
    expect(StyleSheet.flatten(key.props.style).opacity).toBe(1);
    await act(async () => resolve(2));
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

describe("Where did it go? (shot placement)", () => {
  /** A tap at `view` degrees on the field, `t` of the way to the rope, on a field `width` wide. */
  const tapAt = (width: number, view: number, t: number) => {
    const g = fieldGeometry(width),
      d = direction(view),
      r = g.reach(d, 1) * t;
    return { nativeEvent: { locationX: g.origin.x + d.x * r, locationY: g.origin.y + d.y * r } };
  };
  const lastSaved = () => mockSave.mock.calls.at(-1)![0];

  it("asks after a boundary by default, not after a single", async () => {
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "1 run" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(1));
    expect(screen.queryByTestId("shotSheet")).toBeNull();
    await fireEvent.press(screen.getByRole("button", { name: "Four" }));
    expect(await screen.findByTestId("shotSheet")).toBeTruthy();
  });
  it("asks after every scoring shot when set; a dot never asks and the next key skips", async () => {
    mockPrefs = { haptics: true, shotPlacement: "every" };
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "2 runs" }));
    expect(await screen.findByTestId("shotSheet")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: "Dot ball" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(2));
    expect(screen.queryByTestId("shotSheet")).toBeNull();
  });
  it("never asks when it's off", async () => {
    mockPrefs = { haptics: true, shotPlacement: "off" };
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Six" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(1));
    expect(screen.queryByTestId("shotSheet")).toBeNull();
  });
  it("saves one field tap on the ball just recorded, without changing the score", async () => {
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Four" }));
    const field = await screen.findByTestId("shotSheet.field");
    const four = lastSaved();
    await fireEvent.press(field, tapAt(220, 58, 0.9));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(2));
    const placed = lastSaved();
    expect(placed.events).toHaveLength(four.events.length);
    expect(placed.events.at(-1)).toMatchObject({
      type: "ball",
      batRuns: 4,
      isBoundary: true,
      // A boundary always reaches the rope; the stroke defaults from the region.
      shot: { angleDeg: 58, distance: "boundary", type: "drive" },
    });
    expect(screen.queryByTestId("shotSheet")).toBeNull();
    expect(screen.getByText("4/0")).toBeTruthy();
  });
  it("uses the stroke picked before the tap", async () => {
    mockPrefs = { haptics: true, shotPlacement: "every" };
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "2 runs" }));
    await fireEvent.press(await screen.findByRole("button", { name: "Stroke: Pull" }));
    await fireEvent.press(screen.getByTestId("shotSheet.field"), tapAt(220, -100, 0.7));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(2));
    expect(lastSaved().events.at(-1)).toMatchObject({ shot: { angleDeg: -100, distance: "outer", type: "pull" } });
  });
  it("Skip is one tap and saves nothing", async () => {
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Four" }));
    await fireEvent.press(await screen.findByRole("button", { name: "Skip" }));
    expect(screen.queryByTestId("shotSheet")).toBeNull();
    expect(mockSave).toHaveBeenCalledTimes(1);
  });
  it("pressing the next run key skips it, so no shot lands on the wrong ball", async () => {
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Four" }));
    await screen.findByTestId("shotSheet");
    await fireEvent.press(screen.getByRole("button", { name: "1 run" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(2));
    expect(screen.queryByTestId("shotSheet")).toBeNull();
    expect(lastSaved().events.some((e) => e.type === "ball" && e.shot)).toBe(false);
  });
  it("offers named regions instead of the drawing (the VoiceOver path)", async () => {
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Four" }));
    await fireEvent.press(await screen.findByRole("button", { name: "Pick a region from a list" }));
    await fireEvent.press(screen.getByRole("button", { name: "Cover, off side, boundary" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(2));
    expect(lastSaved().events.at(-1)).toMatchObject({ shot: { angleDeg: 58, distance: "boundary", type: "drive" } });
  });
  it("sets and clears a past ball's shot without a correction", async () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 2 });
    const before = mockMatch.events.length;
    await open();
    await fireEvent.press(screen.getByRole("button", { name: /^1 · 0\.1/ }));
    await fireEvent.press(await screen.findByRole("button", { name: /Where did it go\? \(optional\)/ }));
    await fireEvent.press(await screen.findByTestId("shotEditor.field"), tapAt(300, -58, 0.8));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(1));
    expect(lastSaved().events).toHaveLength(before);
    expect(lastSaved().events.at(-1)).toMatchObject({ shot: { angleDeg: -58, distance: "outer", type: "flick" } });
    await fireEvent.press(await screen.findByRole("button", { name: "Clear placement" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(2));
    expect(lastSaved().events.at(-1)).not.toHaveProperty("shot");
  });
});

describe("wagon wheels", () => {
  const placed = () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 4, isBoundary: true, shot: { angleDeg: 58, distance: "boundary", type: "drive" } });
    mockMatch = record(mockMatch, { type: "ball", batRuns: 2, shot: { angleDeg: -60, distance: "outer", type: "flick" } });
  };
  const striker = () => mockMatch.players.find((p) => p.id === mockMatch.teams[0].playerIDs[0])!.name;
  it("puts an innings wheel on the scorecard with a spoken summary and runs by region", async () => {
    placed();
    await open();
    const wheel = screen.getByLabelText("Wagon wheel, Innings 1");
    expect(wheel.props.accessibilityRole).toBe("adjustable");
    expect(wheel.props.accessibilityValue.text).toBe(
      "Innings 1, 6 runs from 2 placed shots: 4 through cover, 2 through mid-wicket. 67 percent of runs on the off side.",
    );
    expect(screen.getByLabelText("Cover: 4 runs from 1 shot, 67 percent, 1 four")).toBeTruthy();
  });
  it("steps through the balls with VoiceOver and opens the chosen one", async () => {
    placed();
    await open();
    const wheel = screen.getByLabelText("Wagon wheel, Innings 1");
    await fireEvent(wheel, "accessibilityAction", { nativeEvent: { actionName: "increment" } });
    expect(screen.getByLabelText("Wagon wheel, Innings 1").props.accessibilityValue.text).toMatch(
      /^0\.1: Four, cover, drive, boundary/,
    );
    await fireEvent.press(screen.getByRole("button", { name: "Open this ball" }));
    expect(await screen.findByText(/^Ball 0\.1/)).toBeTruthy();
  });
  it("opens this batter's wheel from the batter row", async () => {
    placed();
    await open();
    await fireEvent.press(screen.getAllByRole("button", { name: new RegExp(`^${striker()}`) })[0]);
    expect(await screen.findByLabelText(`Wagon wheel, ${striker()}`)).toBeTruthy();
  });
});

describe("renamed roster players show in past matches (non-destructive)", () => {
  it("uses the roster name on the scorecard and in the Undo announcement, and never rewrites events", async () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 4, isBoundary: true });
    const striker = mockMatch.teams[0].playerIDs[0],
      stored = mockMatch.players.find((p) => p.id === striker)!.name,
      before = JSON.stringify(mockMatch.events);
    const bowlerId = mockMatch.teams[1].playerIDs[0];
    mockRoster = mockMatch.players
      .filter((p) => p.id !== bowlerId)
      .map((p) => (p.id === striker ? { ...p, name: "Kohli" } : p));
    const spy = jest.spyOn(AccessibilityInfo, "announceForAccessibility");
    await open();
    expect(screen.getAllByLabelText(/^Kohli, (on strike, )?4/).length).toBeGreaterThan(0);
    expect(screen.queryByText(stored)).toBeNull();
    // A player not in the roster keeps the stored name.
    const bowler = mockMatch.players.find((p) => p.id === bowlerId)!.name;
    expect(screen.getAllByText(bowler).length).toBeGreaterThan(0);
    await fireEvent.press(screen.getByRole("button", { name: "Undo last event" }));
    await waitFor(() => expect(spy).toHaveBeenCalledWith("Undone: Four to Kohli. Redo available."));
    // What's saved is the stored match minus the ball: names in it are untouched.
    const saved = mockSave.mock.calls.at(-1)![0];
    expect(saved.players.find((p) => p.id === striker)!.name).toBe(stored);
    expect(JSON.stringify(mockMatch.events)).toBe(before);
    spy.mockRestore();
  });
});

describe("one-tap fixes from the score", () => {
  const lastSaved = () => mockSave.mock.calls.at(-1)![0];
  /** Aces all out for 0, Bees chase it down: a finished match. */
  const finished = () => {
    let m = record(mockMatch, { type: "ball", batRuns: 0, wicket: { kind: "bowled", batter: mockMatch.teams[0].playerIDs[0] } });
    m = record(m, {
      type: "startInnings",
      batting: "b",
      striker: m.teams[1].playerIDs[0],
      nonStriker: m.teams[1].playerIDs[1],
      bowler: m.teams[0].playerIDs[0],
    });
    return record(m, { type: "ball", batRuns: 1 });
  };
  it("opens the innings grouped by over, and a ball opens the shot and correction editor", async () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 4, isBoundary: true });
    mockMatch = record(mockMatch, { type: "ball", extra: "wide" });
    await open();
    await fireEvent.press(screen.getByTestId("scoring.score"));
    expect(await screen.findByTestId("balls.over.1")).toBeTruthy();
    expect(screen.getByText("Innings 1, ball by ball")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: /^Ball 0\.1: Four/ }));
    // The fix comes first; where it went is folded away below it.
    expect(await screen.findByRole("button", { name: "Save fix" })).toBeTruthy();
    expect(screen.queryByTestId("shotEditor.field")).toBeNull();
    await fireEvent.press(screen.getByRole("button", { name: /Where did it go\? \(optional\)/ }));
    expect(await screen.findByTestId("shotEditor.field")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: "All balls" }));
    expect(await screen.findByTestId("balls.over.1")).toBeTruthy();
  });
  it("saves a fix as a correction (marked Edited) with no haptic", async () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 1 });
    await open();
    await fireEvent.press(screen.getByTestId("scoring.score"));
    await fireEvent.press(await screen.findByRole("button", { name: /^Ball 0\.1/ }));
    await fireEvent.press(screen.getByRole("button", { name: "Runs off the bat: 4" }));
    await fireEvent.press(screen.getByRole("button", { name: "The 4: Four (boundary)" }));
    await fireEvent.press(screen.getByRole("button", { name: "Save fix" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(1));
    expect(lastSaved().events.at(-1)).toMatchObject({ type: "correction", edit: "ball", target: 2, ball: { batRuns: 4, isBoundary: true } });
    expect(await screen.findByText("Ball 0.1 fixed: 1 run → a four")).toBeTruthy();
    // An edit never replays the celebration.
    expect(notify).not.toHaveBeenCalled();
  });
  it("can give the whole over to another bowler", async () => {
    mockMatch = started(3);
    mockMatch = record(mockMatch, { type: "ball", batRuns: 1 });
    const other = mockMatch.teams[1].playerIDs[1];
    await open();
    await fireEvent.press(screen.getByTestId("scoring.score"));
    await fireEvent.press(await screen.findByRole("button", { name: /^Ball 0\.1/ }));
    const bowlerChoice = within(screen.getByLabelText("Bowler")).getByRole("button", {
      name: mockMatch.players.find((p) => p.id === other)!.name,
    });
    await fireEvent.press(bowlerChoice);
    await fireEvent.press(screen.getByRole("button", { name: "All of over 1" }));
    await fireEvent.press(screen.getByRole("button", { name: "Save fix" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(1));
    expect(lastSaved().events.at(-1)).toMatchObject({ type: "correction", edit: "overBowler", innings: 1, overs: [1], bowler: other });
  });
  it("opens a finished match read only, and Edit asks once", async () => {
    mockMatch = finished();
    const alert = jest
      .spyOn(Alert, "alert")
      .mockImplementation((_t, _m, buttons) => buttons?.find((b) => b.text === "Edit")?.onPress?.());
    await open();
    await fireEvent.press(screen.getByTestId("scoring.score"));
    await fireEvent.press(await screen.findByRole("button", { name: /^Ball 0\.1/ }));
    expect(screen.queryByRole("button", { name: "Save fix" })).toBeNull();
    await fireEvent.press(screen.getByRole("button", { name: "Edit" }));
    expect(alert).toHaveBeenCalledWith("Edit a finished match?", "Editing a finished match changes its stats.", expect.anything());
    expect(await screen.findByRole("button", { name: "Save fix" })).toBeTruthy();
    // Once unlocked, other balls open for editing without asking again.
    await fireEvent.press(screen.getByRole("button", { name: "All balls" }));
    await fireEvent.press(await screen.findByRole("button", { name: /^Ball 0\.1/ }));
    expect(await screen.findByRole("button", { name: "Save fix" })).toBeTruthy();
    expect(alert).toHaveBeenCalledTimes(1);
    alert.mockRestore();
  });
});

describe("end-of-over check card", () => {
  const lastSaved = () => mockSave.mock.calls.at(-1)![0];
  const nameOf = (id: string) => mockMatch.players.find((p) => p.id === id)!.name;
  const dots = (m: Match, n: number) =>
    Array.from({ length: n }).reduce<Match>((x) => record(x, { type: "ball", batRuns: 0 }), m);
  /** Three overs a side, three bowlers, five balls into the first over. */
  const nearOverEnd = (maxOversPerBowler?: number) => {
    let m = createMatch({
      id: "m1",
      date: "2026-10-16T00:00:00Z",
      teams: [
        { id: "a", name: "Aces", shortName: "AC" },
        { id: "b", name: "Bees", shortName: "BE" },
      ],
      overs: 3,
      playersPerSide: 3,
      format: "standard",
      maxOversPerBowler,
    });
    m = record(m, { type: "toss", winner: "a", decision: "bat" });
    m = record(m, {
      type: "startInnings",
      batting: "a",
      striker: m.teams[0].playerIDs[0],
      nonStriker: m.teams[0].playerIDs[1],
      bowler: m.teams[1].playerIDs[0],
    });
    return dots(m, 5);
  };
  it("appears when an over ends, with one announcement, and Looks right brings on the usual bowler", async () => {
    mockMatch = nearOverEnd();
    const [b1] = mockMatch.teams[1].playerIDs;
    const spy = jest.spyOn(AccessibilityInfo, "announceForAccessibility");
    await open();
    spy.mockClear();
    await fireEvent.press(screen.getByRole("button", { name: "1 run" }));
    expect(await screen.findByTestId("overCard")).toBeTruthy();
    const chips = screen.getAllByRole("button", { name: /^Next bowler: / });
    expect(chips.filter((b) => b.props.accessibilityState?.selected)).toHaveLength(1);
    expect(screen.queryByRole("button", { name: `Next bowler: ${nameOf(b1)}` })).toBeNull(); // no consecutive overs
    expect(spy.mock.calls).toHaveLength(1);
    expect(spy.mock.calls[0][0]).toMatch(/^1 run\. Aces 1 for 0, 1\.0 over\. Over 1: 1 run\. .+ to bowl next, or pick another\.$/);
    expect(screen.getByLabelText(/^Over 1 complete: 1 run\. .*Next bowler: /)).toBeTruthy();
    // The pad stays live during the card.
    expect(screen.getByRole("button", { name: "Four" })).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: "Looks right" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(2));
    expect(lastSaved().events.at(-1)).toMatchObject({ type: "newBowler" });
    expect((lastSaved().events.at(-1) as { player: string }).player).not.toBe(b1);
    expect(screen.queryByTestId("overCard")).toBeNull();
    spy.mockRestore();
  });
  it("is accepted by the next run key, with the bowler picked on the card, in one save", async () => {
    mockMatch = nearOverEnd();
    const b3 = mockMatch.teams[1].playerIDs[2];
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "1 run" }));
    await screen.findByTestId("overCard");
    await fireEvent.press(screen.getByRole("button", { name: `Next bowler: ${nameOf(b3)}` }));
    await fireEvent.press(screen.getByRole("button", { name: "2 runs" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(2));
    expect(lastSaved().events.slice(-2)).toMatchObject([
      { type: "newBowler", player: b3 },
      { type: "ball", batRuns: 2 },
    ]);
    expect(screen.queryByTestId("overCard")).toBeNull();
  });
  it("preselects the bowler from two overs ago", async () => {
    let m = nearOverEnd();
    const [b1, b2] = m.teams[1].playerIDs;
    m = dots(m, 1);
    m = record(m, { type: "newBowler", player: b2 });
    mockMatch = dots(m, 5);
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Dot ball" }));
    await screen.findByTestId("overCard");
    expect(screen.getByRole("button", { name: `Next bowler: ${nameOf(b1)}` }).props.accessibilityState.selected).toBe(true);
  });
  it("leaves out bowlers who have used up their overs", async () => {
    let m = nearOverEnd(1);
    const [b1, b2, b3] = m.teams[1].playerIDs;
    m = dots(m, 1);
    m = record(m, { type: "newBowler", player: b2 });
    mockMatch = dots(m, 5);
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Dot ball" }));
    await screen.findByTestId("overCard");
    expect(screen.queryByRole("button", { name: `Next bowler: ${nameOf(b1)}` })).toBeNull();
    expect(screen.queryByRole("button", { name: `Next bowler: ${nameOf(b2)}` })).toBeNull();
    expect(screen.getByRole("button", { name: `Next bowler: ${nameOf(b3)}` }).props.accessibilityState.selected).toBe(true);
  });
  it("Fix a ball opens that over in the ball list", async () => {
    mockMatch = nearOverEnd();
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "1 run" }));
    await screen.findByTestId("overCard");
    await fireEvent.press(screen.getByRole("button", { name: "Fix a ball" }));
    expect(await screen.findByTestId("balls.over.1")).toBeTruthy();
    expect(screen.getAllByRole("button", { name: /^Ball 0\.\d/ })).toHaveLength(6);
  });
});

describe("quick match and naming players later", () => {
  type SavedRoster = { teams: { id: string; name: string }[]; players: { id: string; name: string }[] };
  const listScreen = async () => {
    await render(<MatchScreen />);
    return screen.findByRole("button", { name: "Start scoring" });
  };
  it("starts scoring straight away with placeholder players saved to the roster", async () => {
    await listScreen();
    await fireEvent.changeText(screen.getByLabelText("Team 1 name"), "Lions");
    await fireEvent.changeText(screen.getByLabelText("Team 2 name"), "Tigers");
    await fireEvent.changeText(screen.getByLabelText("Players a side"), "3");
    await fireEvent.press(screen.getByRole("button", { name: "Start scoring" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(1));
    const roster = mockRosterSave.mock.calls[0][0] as SavedRoster;
    expect(roster.teams.map((t) => t.name).slice(-2)).toEqual(["Lions", "Tigers"]);
    expect(roster.players.slice(-6).map((p) => p.name)).toEqual([
      "LIO Player 1", "LIO Player 2", "LIO Player 3", "TIG Player 1", "TIG Player 2", "TIG Player 3",
    ]);
    const [match, revision] = mockSave.mock.calls[0];
    expect(revision).toBe(0);
    expect(match.players.map((p) => p.id)).toEqual(roster.players.slice(-6).map((p) => p.id));
    expect(await screen.findByText("Ready to play")).toBeTruthy();
  });
  it("uses saved teams picked from the chips, without adding to the roster", async () => {
    await listScreen();
    await fireEvent.press(screen.getByRole("button", { name: "Use Aces" }));
    await fireEvent.press(screen.getByRole("button", { name: "Use Bees" }));
    await fireEvent.changeText(screen.getByLabelText("Players a side"), "2");
    await fireEvent.press(screen.getByRole("button", { name: "Start scoring" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(1));
    expect(mockRosterSave).not.toHaveBeenCalled();
    expect(mockSave.mock.calls[0][0].teams.map((t) => t.id)).toEqual(["a", "b"]);
  });
  it("offers to name placeholder players after the match, in one sheet", async () => {
    let m = record(mockMatch, { type: "ball", batRuns: 0, wicket: { kind: "bowled", batter: mockMatch.teams[0].playerIDs[0] } });
    m = record(m, { type: "startInnings", batting: "b", striker: m.teams[1].playerIDs[0], nonStriker: m.teams[1].playerIDs[1], bowler: m.teams[0].playerIDs[0] });
    mockMatch = record(m, { type: "ball", batRuns: 1 });
    const first = mockMatch.players.find((p) => p.id === mockMatch.teams[0].playerIDs[0])!;
    await open();
    expect(await screen.findByText("4 players have a placeholder name")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: "Name players" }));
    await fireEvent.changeText(await screen.findByLabelText(first.name), "Kohli");
    await fireEvent.press(screen.getByRole("button", { name: "Save names" }));
    await waitFor(() => expect(mockRosterSave).toHaveBeenCalledTimes(1));
    const roster = mockRosterSave.mock.calls[0][0] as SavedRoster;
    expect(roster.players.find((p) => p.id === first.id)!.name).toBe("Kohli");
    // The match itself is never rewritten; it shows the roster name.
    expect(mockSave).not.toHaveBeenCalled();
    expect(await screen.findByText("3 players have a placeholder name")).toBeTruthy();
    expect(screen.getAllByText("Kohli").length).toBeGreaterThan(0);
  });
});

describe("the scoring screen at large text (panel #3, #9)", () => {
  const fullScreenSheet = () =>
    !!screen.queryByTestId("shotSheet.fullScreen");
  for (const fontScale of [1, 2, 3]) {
    it(`keeps the score, the keypad and the shot sheet usable at text size ${fontScale}×`, async () => {
      mockWindow = { ...mockWindow, fontScale };
      const large = fontScale > 1;
      await open();
      // The score is always on screen: the full card at normal size, a pinned line at large text.
      if (large) {
        expect(screen.getByTestId("scoring.compactScore")).toBeTruthy();
        expect(screen.queryByTestId("scoring.score")).toBeNull();
      } else {
        expect(screen.queryByTestId("scoring.compactScore")).toBeNull();
        expect(screen.getByTestId("scoring.score")).toBeTruthy();
      }
      // The keypad is there and every key answers.
      expect(screen.getByTestId("keypad")).toBeTruthy();
      await fireEvent.press(screen.getByRole("button", { name: "Four" }));
      expect(await screen.findByTestId("shotSheet")).toBeTruthy();
      expect(fullScreenSheet()).toBe(large);
      if (large) {
        // Regions as a list by default, labels in scalable text.
        await fireEvent.press(screen.getByRole("button", { name: "Cover, off side, boundary" }));
        await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(2));
        expect(mockSave.mock.calls.at(-1)![0].events.at(-1)).toMatchObject({ shot: { angleDeg: 58, distance: "boundary" } });
      } else {
        expect(screen.getByRole("button", { name: "Pick a region from a list" })).toBeTruthy();
      }
    });
  }
  it("keeps the run digits readable on compact keys in Sunlight mode (panel rerun: blank 0–6 keys)", async () => {
    mockPrefs = { haptics: true, sunlight: true };
    mockWindow = { ...mockWindow, fontScale: 3 };
    await open();
    const pad = within(screen.getByTestId("keypad"));
    for (const [name, digit] of [["Dot ball", "0"], ["1 run", "1"], ["Four", "4"], ["Six", "6"]] as const) {
      const text = within(pad.getByRole("button", { name })).getByText(digit);
      const style = StyleSheet.flatten(text.props.style);
      // Capped at 1.35×, the line (26 × 1.35 ≈ 35 pt) fits inside a 48 pt key with Sunlight's 2 pt border.
      expect(style.lineHeight * 1.35).toBeLessThanOrEqual(48 - 2 * 2);
      expect(text.props.minimumFontScale).toBeGreaterThanOrEqual(0.5);
    }
  });
  it("uses the compact layout on a small phone too", async () => {
    mockWindow = { ...mockWindow, height: 640, fontScale: 1 };
    await open();
    expect(screen.getByTestId("scoring.compactScore")).toBeTruthy();
  });
  it("expands the pinned score into the full card on tap", async () => {
    mockWindow = { ...mockWindow, fontScale: 3 };
    await open();
    const line = screen.getByTestId("scoring.compactScore");
    expect(line.props.accessibilityLabel).toMatch(/^Aces 0 for 0, 0\.0 overs, .+ on strike, 0 off 0 balls$/);
    await fireEvent.press(line);
    expect(screen.getByTestId("scoring.score")).toBeTruthy();
  });
  it("keeps the pad (and Undo in its place) after a wicket, with the scoring keys resting", async () => {
    mockMatch = started(3);
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Wicket" }));
    await fireEvent.press(await screen.findByRole("button", { name: "Bowled" }));
    await fireEvent.press(screen.getByRole("button", { name: "Record wicket: Bowled" }));
    await waitFor(() => expect(screen.getByText("Choose the next batter above to carry on.")).toBeTruthy());
    const pad = within(screen.getByTestId("keypad"));
    expect(pad.getByRole("button", { name: "Undo last event" }).props.accessibilityState.disabled).toBe(false);
    expect(pad.getByRole("button", { name: "1 run" }).props.accessibilityState.disabled).toBe(true);
  });
  it("toggles Sunlight from anywhere on its row, and keeps End innings apart", async () => {
    mockPrefs = { haptics: true, sunlight: false };
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "More actions" }));
    expect(screen.getByText("Ends the innings")).toBeTruthy();
    await fireEvent.press(screen.getByRole("switch", { name: "Sunlight mode" }));
    await waitFor(() => expect(mockPrefSave).toHaveBeenCalledWith(expect.objectContaining({ sunlight: true })));
  });
});

describe("banners clear themselves (panel #2)", () => {
  it("dismisses an error after a few seconds, and Back still works while it shows", async () => {
    mockSave.mockRejectedValue(new Error("Disk full"));
    await open();
    jest.useFakeTimers({ doNotFake: ["queueMicrotask", "nextTick", "setImmediate"] });
    try {
      await fireEvent.press(screen.getByRole("button", { name: "Four" }));
      await waitFor(() => expect(screen.getByText("Disk full")).toBeTruthy());
      expect(screen.getByRole("button", { name: "All matches" }).props.accessibilityState.disabled).toBe(false);
      await act(async () => {
        jest.advanceTimersByTime(bannerMs + 100);
      });
      expect(screen.queryByText("Disk full")).toBeNull();
    } finally {
      jest.useRealTimers();
    }
  });
});

describe("fearless fixes (panel #2, #7)", () => {
  const lastSaved = () => mockSave.mock.calls.at(-1)![0];
  const openBall = async (label: RegExp) => {
    await open();
    await fireEvent.press(screen.getByTestId("scoring.score"));
    await fireEvent.press(await screen.findByRole("button", { name: label }));
  };
  it("turns 2 into 3 with buttons, says what changed, closes the editor and marks the ball Edited", async () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 2 });
    await openBall(/^Ball 0\.1/);
    // Runs are buttons: no text field, so no number pad.
    expect(screen.queryByLabelText("Corrected bat runs")).toBeNull();
    await fireEvent.press(screen.getByRole("button", { name: "Runs off the bat: 3" }));
    expect(screen.getByText("Will change: 2 → 3 runs.")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: "Save fix" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(1));
    expect(lastSaved().events.at(-1)).toMatchObject({ type: "correction", edit: "ball", ball: { batRuns: 3 } });
    expect(await screen.findByText("Ball 0.1 fixed: 2 → 3 runs")).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Save fix" })).toBeNull();
    expect(screen.getByRole("button", { name: /^Ball 0\.1: 3 runs, edited/ })).toBeTruthy();
    expect(screen.getAllByText("Edited").length).toBeGreaterThan(0);
  });
  it("says Nothing changed only when nothing did, inline, without saving", async () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 2 });
    await openBall(/^Ball 0\.1/);
    await fireEvent.press(screen.getByRole("button", { name: "Save fix" }));
    expect(screen.getByTestId("fix.note")).toBeTruthy();
    expect(screen.getByText("Nothing changed yet. Change something above, or close.")).toBeTruthy();
    expect(mockSave).not.toHaveBeenCalled();
    // Change something and the note goes.
    await fireEvent.press(screen.getByRole("button", { name: "Runs off the bat: 1" }));
    await fireEvent.press(screen.getByRole("button", { name: "Save fix" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(1));
  });
  it("shows a specific error inline and keeps the editor open with the choices made", async () => {
    mockMatch = record(mockMatch, { type: "ball", batRuns: 2 });
    mockSave.mockRejectedValueOnce(new Error("Disk full"));
    await openBall(/^Ball 0\.1/);
    await fireEvent.press(screen.getByRole("button", { name: "Runs off the bat: 3" }));
    await fireEvent.press(screen.getByRole("button", { name: "Save fix" }));
    await waitFor(() => expect(screen.getAllByText("Disk full").length).toBeGreaterThan(0));
    expect(screen.getByRole("button", { name: "Save fix" })).toBeTruthy();
    expect(screen.getByRole("button", { name: "Runs off the bat: 3" }).props.accessibilityState.selected).toBe(true);
  });
  it("lists only the batters at the crease to face it, and only the bowling side to bowl", async () => {
    mockMatch = started(3);
    mockMatch = record(mockMatch, { type: "ball", batRuns: 1 });
    const [a1, a2, a3] = mockMatch.teams[0].playerIDs;
    const nameOf = (id: string) => mockMatch.players.find((p) => p.id === id)!.name;
    await openBall(/^Ball 0\.1/);
    const facing = within(screen.getByLabelText("Facing this ball"));
    expect(facing.getByRole("button", { name: nameOf(a1) })).toBeTruthy();
    expect(facing.getByRole("button", { name: nameOf(a2) })).toBeTruthy();
    expect(facing.queryByRole("button", { name: nameOf(a3) })).toBeNull();
    const bowling = within(screen.getByLabelText("Bowler"));
    for (const id of mockMatch.teams[1].playerIDs) expect(bowling.getByRole("button", { name: nameOf(id) })).toBeTruthy();
    for (const id of mockMatch.teams[0].playerIDs) expect(bowling.queryByRole("button", { name: nameOf(id) })).toBeNull();
  });
  it("can record who took the catch (contract wicket.fielder)", async () => {
    mockMatch = started(3);
    mockMatch = record(mockMatch, { type: "ball", batRuns: 0 });
    const keeper = mockMatch.teams[1].playerIDs[2];
    const keeperName = mockMatch.players.find((p) => p.id === keeper)!.name;
    await openBall(/^Ball 0\.1/);
    await fireEvent.press(screen.getByRole("button", { name: "Wicket: Caught" }));
    await fireEvent.press(within(screen.getByLabelText("Caught by (optional)")).getByRole("button", { name: keeperName }));
    await fireEvent.press(
      within(screen.getByLabelText("Who came in next")).getByRole("button", {
        name: mockMatch.players.find((p) => p.id === mockMatch.teams[0].playerIDs[2])!.name,
      }),
    );
    await fireEvent.press(screen.getByRole("button", { name: "Save fix" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalledTimes(1));
    expect(lastSaved().events.at(-1)).toMatchObject({
      type: "correction",
      ball: { wicket: { kind: "caught", fielder: keeper } },
    });
    expect(await screen.findByText(new RegExp(`wicket added: Caught, .+ \\(${keeperName}\\)`))).toBeTruthy();
  });
});

describe("the Matches list at large text", () => {
  it("always shows both team names, with the score under them", async () => {
    mockWindow = { ...mockWindow, fontScale: 3 };
    mockMatch = record(mockMatch, { type: "ball", batRuns: 4, isBoundary: true });
    await render(<MatchScreen />);
    expect(await screen.findByText("Aces v Bees")).toBeTruthy();
    expect(screen.getByText(/^4\/0 \(0\.1\) · /)).toBeTruthy();
  });
  it("shows the Format heading once on the full setup form", async () => {
    await render(<MatchScreen />);
    await screen.findByRole("button", { name: "Start scoring" });
    expect(screen.getAllByText(/^format$/i)).toHaveLength(1);
  });
});

describe("sharing the scorecard (panel #5)", () => {
  const router = jest.requireMock("expo-router") as { router: { push: jest.Mock } };
  const finished = () => {
    let m = record(mockMatch, { type: "ball", batRuns: 0, wicket: { kind: "bowled", batter: mockMatch.teams[0].playerIDs[0] } });
    m = record(m, { type: "startInnings", batting: "b", striker: m.teams[1].playerIDs[0], nonStriker: m.teams[1].playerIDs[1], bowler: m.teams[0].playerIDs[0] });
    return record(m, { type: "ball", batRuns: 1 });
  };
  beforeEach(() => {
    mockShareScorecard.mockReset();
    router.router.push.mockClear();
  });
  it("puts Share in plain sight on a finished match, shows progress, and names the file after the match", async () => {
    let done!: () => void;
    mockShareScorecard.mockImplementation(() => new Promise<void>((r) => { done = r; }));
    mockMatch = finished();
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Share scorecard" }));
    expect(screen.getByRole("button", { name: "Preparing PDF…" })).toBeTruthy();
    // The share sheet waits for anything still closing.
    expect(mockShareScorecard).not.toHaveBeenCalled();
    await waitFor(() => expect(mockShareScorecard).toHaveBeenCalledTimes(1));
    const [shared, fileName] = mockShareScorecard.mock.calls[0];
    expect((shared as Match).config.id).toBe("m1");
    expect(fileName).toMatch(/^Aces-v-Bees-\d{4}-\d{2}-\d{2}\.pdf$/);
    await act(async () => done());
    expect(await screen.findByRole("button", { name: "Share scorecard" })).toBeTruthy();
  });
  it("offers Share during a match too, and shows a plain error if it fails", async () => {
    mockShareScorecard.mockRejectedValue(new Error("File sharing is unavailable on this device."));
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "Share scorecard" }));
    expect(await screen.findByText("File sharing is unavailable on this device.")).toBeTruthy();
  });
  it("opens the share screen from Match actions only after the menu has closed", async () => {
    await open();
    await fireEvent.press(screen.getByRole("button", { name: "More actions" }));
    await fireEvent.press(screen.getByRole("button", { name: "Share match / PDF" }));
    expect(router.router.push).not.toHaveBeenCalled();
    await waitFor(() => expect(router.router.push).toHaveBeenCalledWith({ pathname: "/share", params: { matchId: "m1" } }));
  });
});
