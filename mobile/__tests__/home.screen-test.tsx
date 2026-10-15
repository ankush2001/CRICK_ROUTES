import React from "react";
import { describe, it, expect, jest, beforeEach } from "@jest/globals";
import { render, screen, fireEvent } from "@testing-library/react-native";
import { StyleSheet } from "react-native";
import { router } from "expo-router";
import { createMatch } from "../src/features/matches/matchSetup";
import { record, type Match } from "@crick-routes/core/src/scoring/match";
import HomeScreen, { greeting } from "../src/features/home/HomeScreen";
import { day, floodlit } from "../src/design/palette";

jest.mock("expo-router", () => ({
  router: { navigate: jest.fn(), push: jest.fn() },
  useFocusEffect: (callback: () => void) => require("react").useEffect(callback, [callback]),
}));
let mockScheme: "light" | "dark" = "dark";
jest.mock("react-native/Libraries/Utilities/useColorScheme", () => ({
  __esModule: true,
  default: () => mockScheme,
}));
let mockMatches: { match: Match; revision: number }[] = [];
let mockSessions: unknown[] = [];
let mockTeams: unknown[] | null = null;
jest.mock("../src/data/database", () => ({
  database: async () => ({
    matches: { list: async () => mockMatches },
    sessions: { list: async () => mockSessions },
    ...(mockTeams ? { roster: { get: async () => ({ teams: mockTeams, players: [], revision: 0 }) } } : {}),
  }),
}));

function liveMatch() {
  let m = createMatch({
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
  m = record(m, { type: "toss", winner: "a", decision: "bat" });
  m = record(m, {
    type: "startInnings",
    batting: "a",
    striker: m.teams[0].playerIDs[0],
    nonStriker: m.teams[0].playerIDs[1],
    bowler: m.teams[1].playerIDs[0],
  });
  return record(m, { type: "ball", batRuns: 4, isBoundary: true });
}

beforeEach(() => {
  mockMatches = [];
  mockSessions = [];
  mockTeams = null;
  (router.navigate as jest.Mock).mockClear();
});

describe("Home", () => {
  it("greets by time of day", () => {
    expect(greeting(7)).toBe("Good morning");
    expect(greeting(13)).toBe("Good afternoon");
    expect(greeting(21)).toBe("Good evening");
  });
  it("shows an honest empty state with no data and no fake numbers", async () => {
    await render(<HomeScreen />);
    expect(await screen.findByText("No net sessions yet")).toBeTruthy();
    expect(screen.getByRole("button", { name: "Score a match" })).toBeTruthy();
    expect(screen.getByRole("button", { name: "Record nets" })).toBeTruthy();
    expect(screen.queryByText(/Live match/)).toBeNull();
  });
  it("offers the guided first match on a fresh phone", async () => {
    mockTeams = [];
    await render(<HomeScreen />);
    await fireEvent.press(await screen.findByRole("button", { name: "Set up your first match" }));
    expect(router.push).toHaveBeenCalledWith("/first-match");
  });
  it("puts an unfinished match first with its score and this over", async () => {
    mockMatches = [{ match: liveMatch(), revision: 1 }];
    await render(<HomeScreen />);
    expect(await screen.findByText("Live match")).toBeTruthy();
    expect(screen.getByLabelText("Aces 4 for 0, 0.1 overs")).toBeTruthy();
    expect(screen.getByLabelText("Four")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: "Resume scoring, AC v BE" }));
    expect(router.navigate).toHaveBeenCalledWith({
      pathname: "/matches",
      params: { matchId: "m1" },
    });
  });
  it("follows the phone: Floodlit in dark mode, Day in light mode", async () => {
    mockScheme = "dark";
    const dark = await render(<HomeScreen />);
    expect(StyleSheet.flatten(screen.getByText("Your cricket").props.style).color).toBe(
      floodlit.textPrimary,
    );
    await dark.unmount();
    mockScheme = "light";
    await render(<HomeScreen />);
    expect(StyleSheet.flatten(screen.getByText("Your cricket").props.style).color).toBe(
      day.textPrimary,
    );
    mockScheme = "dark";
  });
});
