import React from "react";
import { describe, it, expect, jest, beforeEach } from "@jest/globals";
import { Share } from "react-native";
import { render, screen, fireEvent, waitFor } from "@testing-library/react-native";
import { record } from "@crick-routes/core/src/scoring/match";
import { decodeShare } from "@crick-routes/core/src/scoring/transfer";
import { planFirstMatch } from "../src/features/onboarding/firstMatch";
import ShareScreen from "../src/features/sharing/ShareScreen";

/** Panel #10 (4e): everything the Share screen sends shows juniors by initials. */
const plan = planFirstMatch({
  id: "m1",
  date: "2026-10-14T00:00:00Z",
  teamNames: ["Aces", "Bees"],
  overs: 2,
  playersPerSide: 2,
  format: "standard",
  playerNames: ["Aarav Sharma, Liam Ross", "Zed Khan, Beth Ross"],
});
let mockMatch = record(plan.match, { type: "toss", winner: plan.teams[0].id, decision: "bat" });
mockMatch = record(mockMatch, {
  type: "startInnings",
  batting: plan.teams[0].id,
  striker: plan.teams[0].playerIDs[0]!,
  nonStriker: plan.teams[0].playerIDs[1]!,
  bowler: plan.teams[1].playerIDs[0]!,
});
mockMatch = record(mockMatch, { type: "ball", batRuns: 4, isBoundary: true });
const mockPlan = plan;
const juniorId = plan.teams[0].playerIDs[0]!;
const mockJuniors = new Set<string>([juniorId]);
let mockJuniorsFail = false;
let mockParams: Record<string, string> = { matchId: "m1" };

const mockPrint = jest.fn(async (_: { html: string }) => ({ uri: "file:///tmp/card.pdf" }));
const mockShareFile = jest.fn(async (_uri: string, _options?: unknown) => {});
const mockWritten: string[] = [];
const mockShareJSON = jest.fn(async (_name: string, _value: unknown) => {});

jest.mock("expo-router", () => ({
  router: { back: jest.fn(), push: jest.fn() },
  useFocusEffect: (callback: () => void) => require("react").useEffect(callback, [callback]),
  useLocalSearchParams: () => mockParams,
}));
jest.mock("expo-camera", () => ({
  CameraView: () => null,
  useCameraPermissions: () => [{ granted: true }, async () => ({ granted: true })],
}));
jest.mock("react-native-qrcode-svg", () => ({
  __esModule: true,
  default: ({ value }: { value: string }) => {
    const { Text } = require("react-native");
    return <Text testID="qr">{value}</Text>;
  },
}));
jest.mock("expo-crypto", () => ({ randomUUID: () => "uuid" }));
jest.mock("expo-print", () => ({ printToFileAsync: (o: { html: string }) => mockPrint(o) }));
jest.mock("expo-sharing", () => ({
  isAvailableAsync: async () => true,
  shareAsync: (uri: string, o?: unknown) => mockShareFile(uri, o),
}));
jest.mock("expo-file-system", () => ({
  Paths: { cache: "file:///cache" },
  File: class {
    uri: string;
    exists = false;
    constructor(...parts: string[]) {
      this.uri = parts.join("/");
    }
    write(content: string) {
      mockWritten.push(content);
    }
    delete() {}
  },
}));
jest.mock("../src/data/portableFiles", () => ({
  pickJSON: async () => null,
  shareJSON: (name: string, value: unknown) => mockShareJSON(name, value),
}));
jest.mock("../src/data/auth", () => ({ auth: { get: async () => ({ accounts: [], currentId: null }) } }));
jest.mock("../src/data/database", () => ({
  database: async () => ({
    matches: { get: async () => ({ match: mockMatch, revision: 1, access: "editable" }) },
    roster: { get: async () => ({ teams: mockPlan.teams, players: mockPlan.players, revision: 1 }) },
    privacy: {
      juniors: async () => {
        if (mockJuniorsFail) throw new Error("disk");
        return new Set(mockJuniors);
      },
    },
  }),
}));

beforeEach(() => {
  mockParams = { matchId: "m1" };
  mockJuniorsFail = false;
  mockPrint.mockClear();
  mockShareFile.mockClear();
  mockShareJSON.mockClear();
  mockWritten.length = 0;
});

describe("sharing with a junior in the match (panel #10)", () => {
  it("shows the junior by initials in the QR code, share code, file, CSV and PDF", async () => {
    const shareSpy = jest.spyOn(Share, "share").mockResolvedValue({ action: "sharedAction" });
    await render(<ShareScreen />);
    expect(await screen.findByText("Juniors appear by initials only.")).toBeTruthy();

    const qr = decodeShare(String(screen.getByTestId("qr").props.children));
    if (qr.kind === "team") throw new Error("expected a match");
    expect(qr.match.players.find((p) => p.id === juniorId)!.name).toBe("A S");
    expect(JSON.stringify(qr)).not.toContain("Aarav");

    await fireEvent.press(screen.getByRole("button", { name: "Share code" }));
    await waitFor(() => expect(shareSpy).toHaveBeenCalled());
    const code = (shareSpy.mock.calls[0]![0] as { message: string }).message;
    expect(JSON.stringify(decodeShare(code))).not.toContain("Aarav");

    await fireEvent.press(screen.getByRole("button", { name: "Export as a file" }));
    await waitFor(() => expect(mockShareJSON).toHaveBeenCalled());
    expect(JSON.stringify(mockShareJSON.mock.calls[0]![1])).not.toContain("Aarav");

    await fireEvent.press(screen.getByRole("button", { name: "Share scorecard (CSV)" }));
    await waitFor(() => expect(mockWritten).toHaveLength(1));
    expect(mockWritten[0]).not.toContain("Aarav");
    expect(mockWritten[0]).toContain("A S");
    expect(mockWritten[0]).toContain("Zed Khan");

    await fireEvent.press(screen.getByRole("button", { name: "Share scorecard (PDF)" }));
    await waitFor(() => expect(mockPrint).toHaveBeenCalled());
    expect(mockPrint.mock.calls[0]![0].html).not.toContain("Aarav");
    expect(mockPrint.mock.calls[0]![0].html).toContain("Zed Khan");
    shareSpy.mockRestore();
  });

  it("shares a team with the junior by initials", async () => {
    mockParams = { teamId: plan.teams[0].id };
    const shareSpy = jest.spyOn(Share, "share").mockResolvedValue({ action: "sharedAction" });
    await render(<ShareScreen />);
    await fireEvent.press(await screen.findByRole("button", { name: "Share code" }));
    await waitFor(() => expect(shareSpy).toHaveBeenCalled());
    const team = decodeShare((shareSpy.mock.calls[0]![0] as { message: string }).message);
    if (team.kind !== "team") throw new Error("expected a team");
    expect(team.players.map((p) => p.name)).toEqual(["A S", "Liam Ross"]);
    shareSpy.mockRestore();
  });

  it("sends nothing if it can't tell who is a junior", async () => {
    mockJuniorsFail = true;
    await render(<ShareScreen />);
    expect(await screen.findByText(/Couldn't check which players are juniors/)).toBeTruthy();
    expect(screen.queryByTestId("qr")).toBeNull();
    expect(screen.queryByRole("button", { name: "Share code" })).toBeNull();
  });
});
