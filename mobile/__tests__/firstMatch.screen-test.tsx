import React from "react";
import { describe, it, expect, jest, beforeEach } from "@jest/globals";
import { render, screen, fireEvent, waitFor } from "@testing-library/react-native";
import { router } from "expo-router";
import FirstMatchFlow from "../src/features/onboarding/FirstMatchFlow";

const mockRosterSave = jest.fn(async (r: { revision: number }) => ({ ...r, revision: r.revision + 1 }));
const mockMatchSave = jest.fn(async () => 1);
jest.mock("expo-router", () => ({ router: { replace: jest.fn(), back: jest.fn(), push: jest.fn() } }));
jest.mock("../src/data/auth", () => ({ auth: { get: async () => ({ currentId: "acc1", accounts: [{ id: "acc1" }] }) } }));
jest.mock("../src/data/cloudSync", () => ({ queueMatchForSync: async () => {} }));
jest.mock("../src/data/database", () => ({
  database: async () => ({
    roster: { get: async () => ({ teams: [], players: [], revision: 3 }), save: (r: { revision: number }) => mockRosterSave(r) },
    matches: { save: (...a: unknown[]) => mockMatchSave(...(a as [])) },
  }),
}));

beforeEach(() => {
  mockRosterSave.mockClear();
  mockMatchSave.mockClear();
  (router.replace as jest.Mock).mockClear();
});

describe("Set up your first match", () => {
  it("goes from team names to the toss in three steps, naming players later", async () => {
    await render(<FirstMatchFlow />);
    await fireEvent.changeText(screen.getByLabelText("First team"), "Aces");
    await fireEvent.changeText(screen.getByLabelText("Second team"), "Bees");
    expect(screen.getByText(/ACE and BEE/)).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: "Next" }));
    await fireEvent.press(screen.getByRole("button", { name: "8" }));
    await fireEvent.press(screen.getByRole("button", { name: "Next" }));
    await fireEvent.changeText(screen.getByLabelText(/Aces players/), "Ravi\nSam");
    await fireEvent.press(screen.getByRole("button", { name: "Start match" }));
    await waitFor(() => expect(router.replace).toHaveBeenCalled());
    const roster = mockRosterSave.mock.calls[0]![0] as unknown as {
      teams: { name: string; playerIDs: string[] }[];
      players: { name: string }[];
    };
    expect(roster.teams.map((t) => t.name)).toEqual(["Aces", "Bees"]);
    expect(roster.players).toHaveLength(16);
    expect(roster.players[0]!.name).toBe("Ravi");
    expect(roster.players[2]!.name).toBe("ACE Player 3");
    const [match, revision] = mockMatchSave.mock.calls[0] as unknown as [
      { config: { ownerAccountID?: string; oversPerInnings: number; playersPerSide: number; id: string } },
      number,
    ];
    expect(revision).toBe(0);
    expect(match.config).toMatchObject({ ownerAccountID: "acc1", oversPerInnings: 6, playersPerSide: 8 });
    expect(router.replace).toHaveBeenCalledWith({ pathname: "/matches", params: { matchId: match.config.id } });
  });
  it("can skip player names from the match step", async () => {
    await render(<FirstMatchFlow />);
    await fireEvent.press(screen.getByRole("button", { name: "Next" }));
    await fireEvent.press(screen.getByRole("button", { name: "Skip names and start" }));
    await waitFor(() => expect(mockMatchSave).toHaveBeenCalled());
    const roster = mockRosterSave.mock.calls[0]![0] as unknown as { teams: { name: string }[] };
    expect(roster.teams.map((t) => t.name)).toEqual(["Home", "Away"]);
  });
  it("keeps you on the step with a plain error when the names clash", async () => {
    await render(<FirstMatchFlow />);
    await fireEvent.changeText(screen.getByLabelText("First team"), "Aces");
    await fireEvent.changeText(screen.getByLabelText("Second team"), "aces");
    await fireEvent.press(screen.getByRole("button", { name: "Next" }));
    await fireEvent.press(screen.getByRole("button", { name: "Skip names and start" }));
    expect(await screen.findByText("Give the two teams different names.")).toBeTruthy();
    expect(mockRosterSave).not.toHaveBeenCalled();
  });
});
