import React from "react";
import { describe, it, expect, jest, beforeEach } from "@jest/globals";
import { render, screen, fireEvent, waitFor } from "@testing-library/react-native";
import TeamsScreen from "../src/features/teams/TeamsScreen";

type RosterArg = {
  revision: number;
  teams: { id: string; name: string; shortName: string; colorHex: string; playerIDs: string[] }[];
  players: { id: string; name: string }[];
};
const mockSave = jest.fn<(r: RosterArg) => Promise<RosterArg>>();
const mockJuniors = new Set<string>();
const mockSetJunior = jest.fn(async (id: string, junior: boolean) => {
  if (junior) mockJuniors.add(id);
  else mockJuniors.delete(id);
});

// React Native's test default is fontScale 2 (large text); one test below checks the default size.
let mockFontScale = 2;
jest.mock("react-native/Libraries/Utilities/useWindowDimensions", () => ({
  __esModule: true,
  default: () => ({ width: 375, height: 812, scale: 2, fontScale: mockFontScale }),
}));
jest.mock("expo-router", () => ({
  router: { navigate: jest.fn(), push: jest.fn() },
  useFocusEffect: (callback: () => void) => require("react").useEffect(callback, [callback]),
}));
jest.mock("../src/data/database", () => ({
  database: async () => ({
    roster: {
      get: async () => ({
        teams: [{ id: "t1", name: "Aces", shortName: "AC", colorHex: "#F97316", playerIDs: ["p1"] }],
        players: [{ id: "p1", name: "Ravi Kumar", role: "batter" }],
        revision: 1,
      }),
      save: (r: RosterArg) => mockSave(r),
    },
    matches: { list: async () => [] },
    privacy: {
      juniors: async () => new Set(mockJuniors),
      setJunior: (id: string, junior: boolean) => mockSetJunior(id, junior),
    },
  }),
}));

beforeEach(() => {
  mockFontScale = 2;
  mockJuniors.clear();
  mockSetJunior.mockClear();
  mockSave.mockReset();
  mockSave.mockImplementation(async (r) => ({ ...r, revision: r.revision + 1 }));
});

describe("Teams", () => {
  // Regression (A11Y_AUDIT M1): a stray {" "} crashed this panel on iPhone with
  // "Text strings must be rendered within a <Text> component".
  it("opens a saved team in a sheet without a text-node crash", async () => {
    await render(<TeamsScreen />);
    await fireEvent.press(await screen.findByRole("button", { name: /AC · Aces/ }));
    await fireEvent.press(await screen.findByRole("button", { name: "Edit team" }));
    // The sheet title, as well as the team view's Edit button behind it.
    expect(await screen.findAllByText("Edit team")).toHaveLength(2);
    expect(screen.getByRole("button", { name: "Delete team" })).toBeTruthy();
    expect(screen.getByRole("button", { name: "Share this team" })).toBeTruthy();
  });
  it("lists players with words for their role and opens a profile with one title", async () => {
    await render(<TeamsScreen />);
    expect(await screen.findByText("AC · Batter")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: /Ravi Kumar/ }));
    expect(await screen.findAllByText("Player profile")).toHaveLength(1);
  });
  it("shows a save error inside the sheet next to Save (Quinn)", async () => {
    mockSave.mockRejectedValue(new Error("The roster changed. Reload before saving your edits."));
    await render(<TeamsScreen />);
    await fireEvent.press(await screen.findByRole("button", { name: /AC · Aces/ }));
    await fireEvent.press(await screen.findByRole("button", { name: "Edit team" }));
    await fireEvent.press(screen.getByRole("button", { name: "Save team" }));
    const errors = await screen.findAllByText("The roster changed. Reload before saving your edits.");
    expect(errors).toHaveLength(1);
  });
  it("marks the empty field instead of a vague error, and saves nothing (Quinn)", async () => {
    await render(<TeamsScreen />);
    await fireEvent.press(await screen.findByRole("button", { name: "New team" }));
    await fireEvent.press(screen.getByRole("button", { name: "Save team" }));
    expect(screen.getByText("Give the team a name.", { includeHiddenElements: true })).toBeTruthy();
    expect(screen.getByLabelText("Team name").props.accessibilityHint).toBe("Give the team a name.");
    expect(mockSave).not.toHaveBeenCalled();
  });
  it("suggests a short name and gives a new team the next unused colour", async () => {
    await render(<TeamsScreen />);
    await fireEvent.press(await screen.findByRole("button", { name: "New team" }));
    await fireEvent.changeText(screen.getByLabelText("Team name"), "Riverside Cricket Club");
    await fireEvent.press(screen.getByRole("button", { name: "Save team" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalled());
    const added = mockSave.mock.calls[0]![0].teams.find((t) => t.id !== "t1")!;
    expect(added).toMatchObject({ name: "Riverside Cricket Club", shortName: "RCC", colorHex: "#38BDF8" });
  });
  it("keeps a full two-word name typed quickly, then Return, then Save (Quinn)", async () => {
    await render(<TeamsScreen />);
    await fireEvent.press(await screen.findByRole("button", { name: "New player" }));
    const field = screen.getByLabelText("Player name");
    let typed = "";
    for (const ch of "Rohit Sharma") {
      typed += ch;
      await fireEvent.changeText(field, typed);
    }
    await fireEvent(field, "submitEditing");
    await fireEvent.press(screen.getByRole("button", { name: "Save player" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalled());
    expect(mockSave.mock.calls[0]![0].players.map((p) => p.name)).toContain("Rohit Sharma");
  });
});

describe("Junior (under 18) on the player editor (panel #10)", () => {
  it("explains itself in one line, saves the flag, and shows it on the profile", async () => {
    await render(<TeamsScreen />);
    await fireEvent.press(await screen.findByRole("button", { name: /Ravi Kumar/ }));
    await fireEvent.press(await screen.findByRole("button", { name: "Edit player" }));
    const toggle = screen.getByLabelText("Junior (under 18)");
    expect(toggle.props.accessibilityHint).toBe("Shares, PDFs and follow links show initials only.");
    expect(toggle.props.value).toBe(false);
    await fireEvent(toggle, "valueChange", true);
    await fireEvent.press(screen.getByRole("button", { name: "Save player" }));
    await waitFor(() => expect(mockSave).toHaveBeenCalled());
    expect(mockSetJunior).toHaveBeenCalledWith("p1", true);
    // Saved before the roster, so a failed roster save can't leave the junior unprotected.
    expect(mockSetJunior.mock.invocationCallOrder[0]!).toBeLessThan(mockSave.mock.invocationCallOrder[0]!);
    // Still on the profile after saving.
    expect(await screen.findByLabelText("Junior · initials on shares")).toBeTruthy();
  });
  it("opens with the saved flag on, and can turn it off", async () => {
    mockJuniors.add("p1");
    await render(<TeamsScreen />);
    await fireEvent.press(await screen.findByRole("button", { name: /Ravi Kumar/ }));
    await fireEvent.press(await screen.findByRole("button", { name: "Edit player" }));
    const toggle = screen.getByLabelText("Junior (under 18)");
    expect(toggle.props.value).toBe(true);
    await fireEvent(toggle, "valueChange", false);
    await fireEvent.press(screen.getByRole("button", { name: "Save player" }));
    await waitFor(() => expect(mockSetJunior).toHaveBeenCalledWith("p1", false));
  });
});

describe("labels, not bare icons or colour alone (panel #10)", () => {
  it("shows Import as a word next to the share icon, with a hint", async () => {
    mockFontScale = 1;
    await render(<TeamsScreen />);
    const button = await screen.findByRole("button", { name: "Import shared team" });
    expect(button.props.accessibilityHint).toBe("Opens Share & import, to add a team from another phone");
    expect(screen.getByText("Import")).toBeTruthy();
  });
  it.each([
    [1.35, "keeps the word at xxxLarge, a standard size", true],
    [1.65, "drops the word at AX1, an accessibility size", false],
  ])("fontScale %d: %s", async (scale, _what, shown) => {
    mockFontScale = scale;
    await render(<TeamsScreen />);
    await screen.findByRole("button", { name: "Import shared team" });
    expect(!!screen.queryByText("Import")).toBe(shown);
  });
  it("names each player's team beside the ring colour, and says Junior", async () => {
    mockJuniors.add("p1");
    await render(<TeamsScreen />);
    expect(await screen.findByText("AC · Batter · Junior")).toBeTruthy();
  });
});
