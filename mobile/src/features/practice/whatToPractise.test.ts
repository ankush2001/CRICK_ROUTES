import { describe, it, expect } from "vitest";
import { decodeAnalysis, type AnalysisResult } from "@crick-routes/core/src/analysis";
import { evaluatePatterns } from "@crick-routes/core/src/analysis/patterns";
import { record, type Match } from "@crick-routes/core/src/scoring/match";
import type { Dismissal } from "@crick-routes/core/src/scoring/types";
import { createMatch } from "../matches/matchSetup";
import mixed from "../../../../contract/fixtures/session-nets-mixed-rhb.json";
import { practiseCandidates, whatToPractise } from "./whatToPractise";

// The contract fixtures are simulated; tests mark a copy as real to exercise the real path.
const real = (createdAt = "2026-10-15T10:00:00Z"): AnalysisResult => {
  const r = decodeAnalysis(mixed);
  return { ...r, createdAt, engine: { ...r.engine, isSimulated: false } };
};

let n = 0;
/** One match in which the batter is out the given way. */
function outMatch(batterOut: Dismissal, date: string): { match: Match; batter: string } {
  n++;
  let m = createMatch({
    id: `m${n}`,
    date,
    teams: [
      { id: "a", name: "Aces", shortName: "AC" },
      { id: "b", name: "Bees", shortName: "BE" },
    ],
    overs: 2,
    playersPerSide: 3,
    format: "standard",
    lineups: [
      [
        { id: "ravi", name: "Ravi" },
        { id: "sam", name: "Sam" },
        { id: "ana", name: "Ana" },
      ],
      [
        { id: "x1", name: "X1" },
        { id: "x2", name: "X2" },
        { id: "x3", name: "X3" },
      ],
    ],
  });
  m = record(m, { type: "toss", winner: "a", decision: "bat" });
  m = record(m, { type: "startInnings", batting: "a", striker: "ravi", nonStriker: "sam", bowler: "x1" });
  m = record(m, {
    type: "ball",
    batRuns: 0,
    wicket: { kind: batterOut, batter: "ravi", ...(batterOut === "caught" ? { fielder: "x2" } : {}) },
  });
  return { match: m, batter: "ravi" };
}

describe("What to practise", () => {
  it("is honestly empty with nothing recorded", () => {
    const p = whatToPractise({ playerId: "ravi", sessions: [], matches: [] });
    expect(p).toEqual({ state: "empty", items: [], sessionsUsed: 0, dismissalsUsed: 0 });
  });
  it("never uses simulated sessions", () => {
    const sim = decodeAnalysis(mixed);
    const p = whatToPractise({ playerId: "ravi", sessions: [{ id: "s", batterId: "ravi", result: sim }], matches: [] });
    expect(p.state).toBe("empty");
  });
  it("nets only: focus areas with counts that trace to the analysis", () => {
    const r = real();
    const p = whatToPractise({ playerId: "ravi", sessions: [{ id: "s1", batterId: "ravi", result: r }], matches: [] });
    expect(p.state).toBe("nets");
    expect(p.items.length).toBeGreaterThan(0);
    expect(p.items.length).toBeLessThanOrEqual(3);
    const detected = evaluatePatterns(r).filter((x) => x.status === "detected" && x.kind === "FOCUS_AREA");
    for (const item of p.items) {
      if (item.kind !== "nets") throw new Error("expected nets");
      const source = detected.find((d) => `nets:${d.id}` === item.id)!;
      // Every number in the text is a count from the analysis.
      expect(item.hits).toBe(source.evidenceIds.length);
      expect(item.sampleSize).toBe(source.sampleSize);
      expect(item.evidence).toBe(`${source.title} in ${source.evidenceIds.length} of ${source.sampleSize} balls`);
      expect(item.confidence).toBe(source.confidence);
      expect(item.evidenceIds).toEqual(source.evidenceIds);
      expect(item.sessionId).toBe("s1");
    }
  });
  it("unlinked sessions count for 'you' when no player is given (no linking needed first)", () => {
    const p = whatToPractise({ sessions: [{ id: "s1", result: real() }], matches: [] });
    expect(p.state).toBe("nets");
  });
  it("matches only: a repeated way of getting out, from at least 3 outs", () => {
    const games = [
      outMatch("caught", "2026-10-10T10:00:00Z"),
      outMatch("caught", "2026-10-11T10:00:00Z"),
      outMatch("bowled", "2026-10-12T10:00:00Z"),
    ];
    const p = whatToPractise({ playerId: "ravi", sessions: [], matches: games.map((g) => g.match), owner: "Ravi" });
    expect(p.state).toBe("matches");
    expect(p.items).toEqual([
      expect.objectContaining({
        kind: "matches",
        title: "Getting out caught",
        evidence: "2 of their last 3 outs: caught",
        count: 2,
        of: 3,
        linkedClips: 0,
      }),
    ]);
  });
  it("doesn't call two outs a pattern", () => {
    const games = [outMatch("caught", "2026-10-10T10:00:00Z"), outMatch("caught", "2026-10-11T10:00:00Z")];
    const p = whatToPractise({ playerId: "ravi", sessions: [], matches: games.map((g) => g.match) });
    expect(p.state).toBe("empty");
    expect(p.dismissalsUsed).toBe(2);
  });
  it("both: interleaves nets and matches, counts linked clips, at most 3 items", () => {
    const games = [
      outMatch("lbw", "2026-10-10T10:00:00Z"),
      outMatch("lbw", "2026-10-11T10:00:00Z"),
      outMatch("lbw", "2026-10-12T10:00:00Z"),
    ];
    const links = [
      {
        key: { matchID: games[0]!.match.config.id, eventIndex: 2 },
        batterID: "ravi",
        kindWhenLinked: "lbw" as const,
        clips: [{ sessionID: "s1" }, { sessionID: "s1", deliveryID: "d1" }],
        updatedAt: "2026-10-13T00:00:00Z",
      },
    ];
    const p = whatToPractise({
      playerId: "ravi",
      sessions: [{ id: "s1", batterId: "ravi", result: real() }],
      matches: games.map((g) => g.match),
      links,
    });
    expect(p.state).toBe("both");
    expect(p.items.length).toBe(3);
    expect(p.items[0]!.kind).toBe("nets");
    expect(p.items[1]).toMatchObject({ kind: "matches", evidence: "3 of your last 3 outs: LBW", linkedClips: 2 });
  });
  it("lists batters with something to show, newest first", () => {
    const g = outMatch("bowled", "2026-10-01T10:00:00Z");
    expect(
      practiseCandidates([{ id: "s", batterId: "sam", result: real("2026-10-16T10:00:00Z") }], [g.match]),
    ).toEqual(["sam", "ravi"]);
  });
});
