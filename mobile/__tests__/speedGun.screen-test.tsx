import React from "react";
import { describe, it, expect, jest, beforeEach } from "@jest/globals";
import { render, screen, fireEvent, waitFor } from "@testing-library/react-native";
import { decodeAnalysis } from "@crick-routes/core/src/analysis";
import real from "../../contract/fixtures/session-ondevice-pose-ball.json";
import SpeedGunScreen from "../src/features/speedGun/SpeedGunScreen";

/** Maya on 4e: no shareable junior speeds before #9 (DECISIONS 2026-10-06). */
const mockResult = decodeAnalysis(real);
const mockSpell = {
  id: "spell1",
  revision: 1,
  sessionId: mockResult.sessionId,
  bowlerId: mockResult.context.bowlers[0]?.id ?? "bwl_1",
  bowlerPlayerId: "kid",
  recordedAt: mockResult.createdAt,
  live: [],
  skippedLive: 0,
};
const mockJuniors = new Set<string>();
let mockJuniorsFail = false;
const mockShareJSON = jest.fn(async (_name: string, _value: unknown) => {});

jest.mock("expo-router", () => ({
  router: { back: jest.fn(), push: jest.fn() },
  useFocusEffect: (callback: () => void) => require("react").useEffect(callback, [callback]),
}));
jest.mock("../src/data/portableFiles", () => ({
  shareJSON: (name: string, value: unknown) => mockShareJSON(name, value),
}));
jest.mock("../src/data/nativeAnalysisEngine", () => ({
  analysisEngine: { capabilities: async () => ({ live: false, reason: "Test build." }) },
}));
jest.mock("../src/data/database", () => ({
  database: async () => ({
    sessions: { list: async () => [{ id: mockResult.sessionId, revision: 1, title: "Nets", result: mockResult }] },
    spells: { list: async () => [mockSpell] },
    roster: { get: async () => ({ teams: [], players: [{ id: "kid", name: "Aarav Sharma" }], revision: 1 }) },
    privacy: {
      juniors: async () => {
        if (mockJuniorsFail) throw new Error("disk");
        return new Set(mockJuniors);
      },
    },
  }),
}));

beforeEach(() => {
  mockJuniors.clear();
  mockJuniorsFail = false;
  mockShareJSON.mockClear();
});

async function openSpell() {
  await render(<SpeedGunScreen />);
  await fireEvent.press(await screen.findByRole("button", { name: /Aarav Sharma/ }));
  await screen.findByText("This spell");
}

describe("sharing a speed spell", () => {
  it("offers sharing for an adult's spell", async () => {
    await openSpell();
    await fireEvent.press(screen.getByRole("button", { name: "Share spell summary" }));
    await waitFor(() => expect(mockShareJSON).toHaveBeenCalled());
  });
  it("doesn't offer sharing for a junior's spell, and says why", async () => {
    mockJuniors.add("kid");
    await openSpell();
    expect(screen.getByText("Sharing is off for juniors' speeds.")).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Share spell summary" })).toBeNull();
  });
  it("doesn't offer sharing if it can't tell who is a junior", async () => {
    mockJuniorsFail = true;
    await openSpell();
    expect(screen.getByText(/couldn't check which players are juniors/)).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Share spell summary" })).toBeNull();
  });
});
