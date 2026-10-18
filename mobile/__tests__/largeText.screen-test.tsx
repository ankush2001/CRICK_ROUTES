import React from "react";
import { describe, it, expect, jest, beforeEach } from "@jest/globals";
import { renderRouter } from "expo-router/testing-library";
import { render, screen, fireEvent } from "@testing-library/react-native";
import { StyleSheet } from "react-native";
import Layout from "../src/app/_layout";
import { Toggle } from "../src/components/ui";
import { FieldCanvas } from "../src/components/FieldMap";
import HomeScreen from "../src/features/home/HomeScreen";
import TeamsScreen from "../src/features/teams/TeamsScreen";
import { createMatch } from "../src/features/matches/matchSetup";
import { record, type Match } from "@crick-routes/core/src/scoring/match";

/**
 * Panel #4 and #8: at the largest text sizes words must never break mid-word, rows stack and
 * the tab bar shows icons only. fontScale is mocked through useWindowDimensions, which is also
 * what makes the layout follow a text-size change without a reload.
 */
let mockFontScale = 3;
jest.mock("react-native/Libraries/Utilities/useWindowDimensions", () => ({
  __esModule: true,
  default: () => ({ width: 390, height: 844, scale: 3, fontScale: mockFontScale }),
}));
jest.mock("../src/data/cloudSync", () => ({ retryCloudSync: async () => {}, queueMatchForSync: async () => {} }));
jest.mock("expo-router", () => {
  const actual = jest.requireActual("expo-router") as Record<string, unknown>;
  // Screens rendered on their own have no navigator; run focus effects as plain effects.
  return {
    ...actual,
    useFocusEffect: (callback: () => void) => require("react").useEffect(callback, [callback]),
  };
});
let mockMatches: { match: Match; revision: number }[] = [];
jest.mock("../src/data/database", () => ({
  database: async () => ({
    matches: { list: async () => mockMatches },
    roster: {
      get: async () => ({
        teams: [
          { id: "t1", name: "Chennai Super Strikers Cricket Club", shortName: "CSS", colorHex: "#F97316", playerIDs: ["p1"] },
        ],
        players: [{ id: "p1", name: "Ravi Kumar", role: "batter" }],
        revision: 1,
      }),
    },
    sessions: { list: async () => [] },
    privacy: { juniors: async () => new Set<string>() },
  }),
}));

function liveMatch(): Match {
  let m = createMatch({
    id: "m1",
    date: "2026-10-16T13:37:18.223Z",
    teams: [
      { id: "a", name: "Aces", shortName: "AC" },
      { id: "b", name: "Bees", shortName: "BE" },
    ],
    overs: 2,
    playersPerSide: 2,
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

/** Every visible text keeps words whole: word-boundary wrapping on both platforms. */
function expectWholeWords(texts: { props: Record<string, unknown> }[]) {
  const broken = texts.filter(
    (t) => t.props.lineBreakStrategyIOS !== "standard" || t.props.textBreakStrategy !== "simple",
  );
  return broken;
}

const Stub = () => null;

beforeEach(() => {
  mockFontScale = 3;
  mockMatches = [];
});

describe("largest text sizes (panel #4)", () => {
  it("shows tab icons only, each with its spoken name, above the 1.3x cap", async () => {
    const view = await renderRouter(
      {
        _layout: Layout,
        index: HomeScreen,
        matches: Stub,
        analysis: Stub,
        teams: Stub,
        me: Stub,
      },
      { initialUrl: "/" },
    );
    await view.findByText("Your cricket");
    for (const name of ["Home", "Matches", "Analysis", "Teams", "Me"])
      expect(view.getByLabelText(name)).toBeTruthy();
    // No visible tab label text that could break as "Matc/hes".
    expect(view.queryByText("Matches")).toBeNull();
    expect(view.queryByText("Analysis")).toBeNull();
  });
  it("shows tab labels at normal sizes", async () => {
    mockFontScale = 1;
    const view = await renderRouter(
      { _layout: Layout, index: HomeScreen, matches: Stub, analysis: Stub, teams: Stub, me: Stub },
      { initialUrl: "/" },
    );
    await view.findByText("Your cricket");
    expect(view.getByText("Matches")).toBeTruthy();
  });
  it("Home: titles, buttons and rows wrap at word boundaries and the tiles stack", async () => {
    mockMatches = [{ match: liveMatch(), revision: 1 }];
    await render(<HomeScreen />);
    await screen.findByText("Live match");
    const titles = ["Your cricket", "Score a match", "Record nets", "Resume scoring", "Aces v Bees"].map(
      (text) => screen.getByText(text),
    );
    expect(titles.length).toBeGreaterThanOrEqual(4);
    expect(expectWholeWords(titles)).toEqual([]);
    // The two tiles go full width, one above the other.
    const style = StyleSheet.flatten(screen.getByTestId("home.tiles").props.style);
    expect(style?.flexDirection).toBe("column");
    // A date is human, never ISO.
    expect(screen.queryByText(/2026-10-16T/)).toBeNull();
    expect(screen.getByText("16 Oct")).toBeTruthy();
  });
  it("Teams: long team names keep whole words and the full name is spoken", async () => {
    await render(<TeamsScreen />);
    const name = await screen.findByText("Chennai Super Strikers Cricket Club");
    expect(expectWholeWords([name])).toEqual([]);
    // The team's short name sits beside its ring colour (panel #10: not colour alone).
    expect(screen.getByText("CSS · Batter")).toBeTruthy();
    // At this size the header action is a round icon: no visible word, but a label and hint.
    const importTeam = screen.getByRole("button", { name: "Import shared team" });
    expect(importTeam.props.accessibilityHint).toMatch(/Share & import/);
    expect(screen.queryByText("Import")).toBeNull();
    expect(screen.getByRole("button", { name: /CSS · Chennai Super Strikers Cricket Club · 1 player/ })).toBeTruthy();
  });
  it("updates the layout when the text size changes, without a reload (panel #8)", async () => {
    mockFontScale = 1;
    mockMatches = [{ match: liveMatch(), revision: 1 }];
    const view = await render(<HomeScreen />);
    await screen.findByText("Live match");
    const flat = () => StyleSheet.flatten(screen.getByTestId("home.tiles").props.style);
    expect(flat()?.flexDirection).toBe("row");
    mockFontScale = 3;
    await view.rerender(<HomeScreen />);
    expect(flat()?.flexDirection).toBe("column");
  });
});

describe("whole-row switches and field labels", () => {
  it("toggles when the row's words are tapped, not only the switch (panel #9)", async () => {
    const changes: boolean[] = [];
    await render(<Toggle label="Sunlight mode" value={false} onValueChange={(v) => changes.push(v)} />);
    await fireEvent.press(screen.getByText("Sunlight mode", { includeHiddenElements: true }));
    expect(changes).toEqual([true]);
    // VoiceOver still finds exactly one switch with the name.
    expect(screen.getAllByLabelText("Sunlight mode")).toHaveLength(1);
  });
  it("scales region labels, and hides them at the largest sizes where the region list carries them", async () => {
    mockFontScale = 1.5;
    // SVG text isn't a host <Text>, so look at the rendered tree.
    const view = await render(<FieldCanvas width={300} />);
    const tree = () => JSON.stringify(view.toJSON());
    expect(tree()).toContain("Cover");
    expect(tree()).toMatch(/"fontSize":"?17/); // 11 pt x 1.5
    mockFontScale = 3;
    await view.rerender(<FieldCanvas width={300} />);
    expect(tree()).not.toContain("Cover");
  });
});
