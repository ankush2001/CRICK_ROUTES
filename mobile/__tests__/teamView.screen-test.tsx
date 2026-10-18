import React from "react";
import { describe, it, expect, jest, beforeEach } from "@jest/globals";
import { render, screen, fireEvent } from "@testing-library/react-native";
import { StyleSheet } from "react-native";
import { router } from "expo-router";
import TeamsScreen from "../src/features/teams/TeamsScreen";
import { createMatch } from "../src/features/matches/matchSetup";
import { record, type Match } from "@crick-routes/core/src/scoring/match";

/** Panel #7 and the rerun ("Tapping a team still opens Edit team"): a team row opens its page. */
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
        teams: [
          { id: "a", name: "Chennai Super Strikers Cricket Club", shortName: "CSS", colorHex: "#F97316", playerIDs: ["p1", "p2"] },
        ],
        players: [
          { id: "p1", name: "Ravi Kumar", role: "batter" },
          { id: "p2", name: "Sam Lee", role: "bowler" },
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

function played(): Match {
  let m = createMatch({
    id: "m1",
    date: "2026-10-16T13:37:18.223Z",
    teams: [
      { id: "a", name: "Chennai Super Strikers Cricket Club", shortName: "CSS" },
      { id: "b", name: "Bees", shortName: "BE" },
    ],
    overs: 2,
    playersPerSide: 2,
    format: "standard",
    lineups: [
      [{ id: "p1", name: "Ravi Kumar" }, { id: "p2", name: "Sam Lee" }],
      [{ id: "q1", name: "Q One" }, { id: "q2", name: "Q Two" }],
    ],
  });
  m = record(m, { type: "toss", winner: "a", decision: "bat" });
  m = record(m, { type: "startInnings", batting: "a", striker: "p1", nonStriker: "p2", bowler: "q1" });
  m = record(m, { type: "ball", batRuns: 4, isBoundary: true });
  return record(m, { type: "ball", batRuns: 1 });
}

async function openTeam() {
  await render(<TeamsScreen />);
  await fireEvent.press(await screen.findByRole("button", { name: /CSS · Chennai Super Strikers Cricket Club/ }));
  await screen.findByText("Squad");
}

beforeEach(() => {
  mockFontScale = 1;
  mockMatches = [{ match: played(), revision: 1 }];
  (router.push as jest.Mock).mockClear();
});

describe("team view", () => {
  it("opens the team's page, not the edit form", async () => {
    await openTeam();
    expect(screen.queryByRole("button", { name: "Save team" })).toBeNull();
    expect(screen.getByText("CSS · 2 players · 1 match")).toBeTruthy();
    expect(screen.getByRole("button", { name: /Ravi Kumar, Batter/ })).toBeTruthy();
    expect(screen.getByText("Recent matches")).toBeTruthy();
    expect(screen.getByText("16 Oct · Unfinished")).toBeTruthy();
  });
  it("shows top performers from scored balls, with the match count", async () => {
    await openTeam();
    expect(screen.getByText("From 1 saved match, all formats.")).toBeTruthy();
    // Ravi faced both balls (4 then 1); Sam hasn't scored, so he isn't listed with 0.
    expect(screen.getByText("Most runs · 5 runs")).toBeTruthy();
    expect(screen.queryByText(/^Runs · /)).toBeNull();
    // No wicket-takers are made up when nobody in the squad bowled.
    expect(screen.queryByText(/wickets? ·|· \d+ wickets?/)).toBeNull();
  });
  it("keeps Edit inside: the sheet opens from the team page", async () => {
    await openTeam();
    await fireEvent.press(screen.getByRole("button", { name: "Edit team" }));
    expect(await screen.findByRole("button", { name: "Save team" })).toBeTruthy();
  });
  it("opens a squad player's profile and comes back to the team", async () => {
    await openTeam();
    await fireEvent.press(screen.getByRole("button", { name: /Ravi Kumar, Batter/ }));
    expect(await screen.findByText("Career wagon wheel")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: "Back to roster" }));
    expect(await screen.findByText("Squad")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: "Back to teams" }));
    expect(await screen.findByText("Your teams")).toBeTruthy();
  });
  it("opens a recent match on the Matches tab", async () => {
    await openTeam();
    await fireEvent.press(screen.getByRole("button", { name: /16 Oct · Unfinished/ }));
    expect(router.push).toHaveBeenCalledWith({ pathname: "/matches", params: { matchId: "m1" } });
  });
  it("says plainly when the team has no saved matches", async () => {
    mockMatches = [];
    await openTeam();
    expect(screen.getByText("No saved matches for this team yet.")).toBeTruthy();
    expect(screen.getByText("Save a match with this team to see its top run-scorers and wicket-takers.")).toBeTruthy();
  });
  it("keeps whole words and stacks the buttons at the largest text sizes (panel rerun, Ravi)", async () => {
    mockFontScale = 3;
    await openTeam();
    for (const text of ["Chennai Super Strikers Cricket Club", "Squad", "Most runs · 5 runs"].map((s) => screen.getAllByText(s)[0]!))
      expect([text.props.lineBreakStrategyIOS, text.props.textBreakStrategy]).toEqual(["standard", "simple"]);
    // Edit and Share go full width, one under the other.
    expect(StyleSheet.flatten(screen.getByTestId("teamView.actions").props.style).flexDirection).toBe("column");
  });
});
