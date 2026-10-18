import React from "react";
import { describe, it, expect, jest, beforeEach } from "@jest/globals";
import { render, screen, fireEvent } from "@testing-library/react-native";
import { StyleSheet } from "react-native";
import TeamsScreen from "../src/features/teams/TeamsScreen";
import { createMatch } from "../src/features/matches/matchSetup";
import { record, type Match, type MatchEvent } from "@crick-routes/core/src/scoring/match";

/** Panel #7: a batter's career wagon wheel on the player profile, from scored balls only. */
let mockFontScale = 1;
jest.mock("react-native/Libraries/Utilities/useWindowDimensions", () => ({
  __esModule: true,
  default: () => ({ width: 390, height: 844, scale: 3, fontScale: mockFontScale }),
}));
jest.mock("expo-router", () => ({
  router: { navigate: jest.fn(), push: jest.fn() },
  useFocusEffect: (callback: () => void) => require("react").useEffect(callback, [callback]),
}));
let mockMatches: { match: Match; revision: number }[] = [];
jest.mock("../src/data/database", () => ({
  database: async () => ({
    roster: {
      get: async () => ({
        teams: [{ id: "a", name: "Aces", shortName: "AC", colorHex: "#F97316", playerIDs: ["p1", "p2"] }],
        players: [
          { id: "p1", name: "Ravi Kumar", role: "batter", battingHand: "RIGHT" },
          { id: "p2", name: "Sam Lee" },
        ],
        revision: 1,
      }),
      save: async (r: unknown) => r,
    },
    matches: { list: async () => mockMatches },
    // No juniors here; the junior toggle is covered in teams.screen-test (4e).
    privacy: { juniors: async () => new Set<string>(), setJunior: async () => {} },
  }),
}));

function match(format: "standard" | "box", ...events: Omit<Extract<MatchEvent, { type: "ball" }>, "type">[]): Match {
  let m = createMatch({
    id: `m_${format}`,
    date: "2026-10-16T13:37:18.223Z",
    teams: [
      { id: "a", name: "Aces", shortName: "AC" },
      { id: "b", name: "Bees", shortName: "BE" },
    ],
    overs: 2,
    playersPerSide: 2,
    format,
    lineups: [
      [{ id: "p1", name: "Ravi Kumar" }, { id: "p2", name: "Sam Lee" }],
      [{ id: "q1", name: "Q One" }, { id: "q2", name: "Q Two" }],
    ],
  });
  m = record(m, { type: "toss", winner: "a", decision: "bat" });
  m = record(m, { type: "startInnings", batting: "a", striker: "p1", nonStriker: "p2", bowler: "q1" });
  return events.reduce((x, e) => record(x, { type: "ball", ...e }), m);
}
const cover = { angleDeg: 58, distance: "boundary" as const, type: "drive" as const };
const midWicket = { angleDeg: -60, distance: "outer" as const, type: "pull" as const };

async function openProfile(name: string) {
  await render(<TeamsScreen />);
  await fireEvent.press(await screen.findByRole("button", { name: new RegExp(`^${name}`) }));
  await screen.findByText("Career wagon wheel");
}

beforeEach(() => {
  mockFontScale = 1;
  // p1: a placed four, an unplaced two (strike stays), then a placed two to mid-wicket.
  mockMatches = [
    { match: match("standard", { batRuns: 4, isBoundary: true, shot: cover }, { batRuns: 2 }, { batRuns: 2, shot: midWicket }), revision: 1 },
  ];
});

describe("career wagon wheel on the player profile", () => {
  it("draws the batter's placed shots and shows how many there are", async () => {
    await openProfile("Ravi Kumar");
    expect(screen.getByTestId("wagonWheel")).toBeTruthy();
    expect(screen.getByText("Standard cricket · 6 runs from 2 shots with a direction, in 1 match.")).toBeTruthy();
    expect(screen.getByText("Balls scored without a direction aren't drawn.")).toBeTruthy();
    // The runs-by-region list is built from the same shots.
    expect(screen.getByTestId("zone.cover")).toBeTruthy();
  });
  it("shows an honest empty state for a player with no placed shots", async () => {
    await openProfile("Sam Lee");
    expect(screen.getByText("No shots with a direction yet")).toBeTruthy();
    expect(screen.queryByTestId("wagonWheel")).toBeNull();
  });
  it("follows the profile's format choice", async () => {
    mockMatches.push({ match: match("box", { batRuns: 1, shot: midWicket }), revision: 1 });
    await openProfile("Ravi Kumar");
    await fireEvent.press(screen.getByRole("button", { name: /House rules/ }));
    expect(await screen.findByText("House rules · 1 run from 1 shot with a direction, in 1 match.")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: /^All/ }));
    expect(await screen.findByText("All formats · 7 runs from 3 shots with a direction, in 2 matches.")).toBeTruthy();
  });
  it("stacks region rows and keeps words whole at the largest text sizes (panel rerun, Ravi)", async () => {
    mockFontScale = 3;
    await openProfile("Ravi Kumar");
    const row = StyleSheet.flatten(screen.getByTestId("zone.cover").props.style);
    expect(row.flexDirection).not.toBe("row");
    for (const text of [screen.getByText("Career wagon wheel"), screen.getByText("Cover")])
      expect([text.props.lineBreakStrategyIOS, text.props.textBreakStrategy]).toEqual(["standard", "simple"]);
  });
});
