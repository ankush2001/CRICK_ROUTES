import React from "react";
import { describe, it, expect, jest } from "@jest/globals";
import { render, screen, fireEvent } from "@testing-library/react-native";
import TeamsScreen from "../src/features/teams/TeamsScreen";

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
      save: async () => {
        throw new Error("The roster changed. Reload before saving your edits.");
      },
    },
    matches: { list: async () => [] },
  }),
}));

describe("Teams", () => {
  // Regression (A11Y_AUDIT M1): a stray {" "} crashed this panel on iPhone with
  // "Text strings must be rendered within a <Text> component".
  it("opens a saved team without a text-node crash", async () => {
    await render(<TeamsScreen />);
    await fireEvent.press(await screen.findByRole("button", { name: /AC · Aces/ }));
    expect(await screen.findByText("Team details")).toBeTruthy();
    expect(screen.getByRole("button", { name: "Delete team" })).toBeTruthy();
    expect(screen.getByRole("button", { name: "Share saved team" })).toBeTruthy();
  });
  it("lists players with words for their role and opens a profile", async () => {
    await render(<TeamsScreen />);
    expect(await screen.findByText("Batter")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: /Ravi Kumar/ }));
    expect(await screen.findByText("Player profile")).toBeTruthy();
  });
  it("shows a save error next to Save, not off-screen at the top (Quinn)", async () => {
    await render(<TeamsScreen />);
    await fireEvent.press(await screen.findByRole("button", { name: /AC · Aces/ }));
    await fireEvent.press(screen.getByRole("button", { name: "Save team" }));
    const errors = await screen.findAllByText("The roster changed. Reload before saving your edits.");
    expect(errors).toHaveLength(1);
  });
});
