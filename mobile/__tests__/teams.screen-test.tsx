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
  }),
}));

beforeEach(() => {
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
    expect(await screen.findByText("Batter")).toBeTruthy();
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
