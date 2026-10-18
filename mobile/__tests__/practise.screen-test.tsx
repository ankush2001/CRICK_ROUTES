import React from "react";
import { describe, it, expect, jest, beforeEach } from "@jest/globals";
import { render, screen, fireEvent, waitFor } from "@testing-library/react-native";
import { router } from "expo-router";
import { decodeAnalysis, type AnalysisResult } from "@crick-routes/core/src/analysis";
import { record, type Match } from "@crick-routes/core/src/scoring/match";
import type { Dismissal } from "@crick-routes/core/src/scoring/types";
import { createMatch } from "../src/features/matches/matchSetup";
import { WhatToPractiseCard } from "../src/features/practice/WhatToPractiseCard";
import { PractiseSection } from "../src/features/practice/PractiseSection";
import { whatToPractise } from "../src/features/practice/whatToPractise";
import mixed from "../../contract/fixtures/session-nets-mixed-rhb.json";

jest.mock("expo-router", () => ({
  router: { navigate: jest.fn(), push: jest.fn() },
  useFocusEffect: (callback: () => void) => require("react").useEffect(callback, [callback]),
}));
jest.mock("../src/data/auth", () => ({ auth: { get: async () => ({ currentId: null, accounts: [] }) } }));
let mockSessions: { id: string; revision: number; title: string; batterId?: string; result: AnalysisResult }[] = [];
let mockMatches: { match: Match; revision: number }[] = [];
const mockSessionSave = jest.fn(async (s: (typeof mockSessions)[number]) => ({ ...s, revision: s.revision + 1 }));
jest.mock("../src/data/database", () => ({
  database: async () => ({
    sessions: { list: async () => mockSessions, save: (s: (typeof mockSessions)[number]) => mockSessionSave(s) },
    matches: { list: async () => mockMatches },
    roster: { get: async () => ({ teams: [], players: [{ id: "ravi", name: "Ravi" }], revision: 1 }) },
    dismissals: { list: async () => [] },
  }),
}));

// The fixtures are simulated; tests mark a copy as real to exercise the real path.
const real = (): AnalysisResult => {
  const r = decodeAnalysis(mixed);
  return { ...r, engine: { ...r.engine, isSimulated: false } };
};
let n = 0;
function out(kind: Dismissal): Match {
  n++;
  let m = createMatch({
    id: `m${n}`,
    date: `2026-10-1${n}T10:00:00Z`,
    teams: [
      { id: "a", name: "Aces", shortName: "AC" },
      { id: "b", name: "Bees", shortName: "BE" },
    ],
    overs: 2,
    playersPerSide: 2,
    format: "standard",
    lineups: [
      [
        { id: "ravi", name: "Ravi" },
        { id: "sam", name: "Sam" },
      ],
      [
        { id: "x1", name: "X1" },
        { id: "x2", name: "X2" },
      ],
    ],
  });
  m = record(m, { type: "toss", winner: "a", decision: "bat" });
  m = record(m, { type: "startInnings", batting: "a", striker: "ravi", nonStriker: "sam", bowler: "x1" });
  return record(m, { type: "ball", batRuns: 0, wicket: { kind, batter: "ravi" } });
}

beforeEach(() => {
  mockSessions = [];
  mockMatches = [];
  mockSessionSave.mockClear();
  (router.navigate as jest.Mock).mockClear();
  (router.push as jest.Mock).mockClear();
});

const card = (p: ReturnType<typeof whatToPractise>, owner = "you", playerId?: string) => (
  <WhatToPractiseCard practise={p} owner={owner} playerId={playerId} emptyAction={{ title: "Record a net session", onPress: jest.fn() }} />
);

describe("What to practise card", () => {
  it("no data: an honest empty state and one action", async () => {
    await render(card(whatToPractise({ playerId: "ravi", sessions: [], matches: [] })));
    expect(screen.getByText("Nothing to suggest yet")).toBeTruthy();
    expect(screen.getByRole("button", { name: "Record a net session" })).toBeTruthy();
    expect(screen.queryByText(/of \d+ balls/)).toBeNull();
  });
  it("nets only: evidence with sample size and badge, Watch opens the first ball, drill opens", async () => {
    const p = whatToPractise({ playerId: "ravi", sessions: [{ id: "s1", batterId: "ravi", result: real() }], matches: [] });
    await render(card(p));
    const first = p.items[0]!;
    if (first.kind !== "nets") throw new Error("expected nets");
    expect(screen.getByText(first.evidence)).toBeTruthy();
    expect(screen.getAllByLabelText(new RegExp(`confidence, based on ${first.sampleSize} balls`)).length).toBeGreaterThan(0);
    expect(screen.getByText("From your last 1 net session.")).toBeTruthy();
    await fireEvent.press(screen.getAllByRole("button", { name: new RegExp(`^Watch the ${first.evidenceIds.length} balls?$`) })[0]!);
    expect(router.navigate).toHaveBeenCalledWith({
      pathname: "/analysis",
      params: { sessionId: "s1", deliveryId: first.evidenceIds[0] },
    });
    if (first.drill) {
      await fireEvent.press(screen.getAllByRole("button", { name: `Drill: ${first.drill.title}` })[0]!);
      expect(await screen.findByRole("header", { name: first.drill.title })).toBeTruthy();
    }
  });
  it("matches only: scored records, no badge, and a link to the outs", async () => {
    const p = whatToPractise({ playerId: "ravi", sessions: [], matches: [out("caught"), out("caught"), out("bowled")], owner: "Ravi" });
    await render(card(p, "Ravi", "ravi"));
    expect(screen.getByText("2 of their last 3 outs: caught")).toBeTruthy();
    expect(screen.queryByLabelText(/confidence/)).toBeNull();
    await fireEvent.press(screen.getByRole("button", { name: "See the outs" }));
    expect(router.push).toHaveBeenCalledWith({ pathname: "/dismissals", params: { playerId: "ravi" } });
  });
  it("both: shows nets and matches evidence together", async () => {
    const p = whatToPractise({
      playerId: "ravi",
      sessions: [{ id: "s1", batterId: "ravi", result: real() }],
      matches: [out("lbw"), out("lbw"), out("lbw")],
    });
    await render(card(p));
    expect(screen.getByText("3 of your last 3 outs: LBW")).toBeTruthy();
    expect(screen.getByText("From your last 1 net session and 3 recent outs.")).toBeTruthy();
  });
});

describe("What to practise on Home", () => {
  it("counts unlinked sessions with no linking step, and links the latest in one tap", async () => {
    mockSessions = [{ id: "s1", revision: 1, title: "NETS · 15/10/2026", result: real() }];
    await render(<PractiseSection />);
    expect(await screen.findByText("Your next session")).toBeTruthy();
    expect(screen.getByText("From your last 1 net session.")).toBeTruthy();
    await fireEvent.press(screen.getByRole("button", { name: "Ravi" }));
    await waitFor(() => expect(mockSessionSave).toHaveBeenCalled());
    expect(mockSessionSave.mock.calls[0]![0]).toMatchObject({ id: "s1", batterId: "ravi" });
  });
  it("never uses example (simulated) sessions", async () => {
    mockSessions = [{ id: "ex", revision: 1, title: "Example", result: decodeAnalysis(mixed) }];
    await render(<PractiseSection />);
    expect(await screen.findByText("Nothing to suggest yet")).toBeTruthy();
  });
  it("a coach opens it per player on the profile", async () => {
    mockMatches = [out("stumped"), out("stumped"), out("caught")].map((match) => ({ match, revision: 1 }));
    await render(<PractiseSection playerId="ravi" owner="Ravi" />);
    expect(await screen.findByText("Ravi's next session")).toBeTruthy();
    expect(screen.getByText("2 of their last 3 outs: stumped")).toBeTruthy();
  });
});
