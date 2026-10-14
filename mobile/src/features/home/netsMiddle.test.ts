import { describe, it, expect } from "vitest";
import { decodeAnalysis, type AnalysisResult } from "@crick-routes/core/src/analysis";
import { record, type Match } from "@crick-routes/core/src/scoring/match";
import { createMatch } from "../matches/matchSetup";
import sample from "../../../../contract/fixtures/session-nets-pace-rhb.json";
import { netsMiddle } from "./netsMiddle";

function matchWithDismissal(): { match: Match; batter: string } {
  let m = createMatch({
    id: "m1",
    date: "2026-10-12T00:00:00Z",
    teams: [
      { id: "a", name: "Aces", shortName: "AC" },
      { id: "b", name: "Bees", shortName: "BE" },
    ],
    overs: 2,
    playersPerSide: 3,
    format: "standard",
  });
  const [striker, partner] = m.teams[0].playerIDs;
  m = record(m, { type: "toss", winner: "a", decision: "bat" });
  m = record(m, {
    type: "startInnings",
    batting: "a",
    striker: striker!,
    nonStriker: partner!,
    bowler: m.teams[1].playerIDs[0]!,
  });
  m = record(m, { type: "ball", batRuns: 0, wicket: { kind: "bowled", batter: striker! } });
  return { match: m, batter: striker! };
}

const real = (): AnalysisResult => {
  const r = decodeAnalysis(sample);
  return { ...r, engine: { ...r.engine, isSimulated: false } };
};

describe("Nets ↔ middle", () => {
  it("shows nothing without a real session linked to a batter", () => {
    const { match, batter } = matchWithDismissal();
    expect(netsMiddle([], [match])).toBeNull();
    // The fixture is simulated example data, so even a batter with dismissals gets no card.
    expect(
      netsMiddle([{ id: "s1", batterId: batter, result: decodeAnalysis(sample) }], [match]),
    ).toBeNull();
  });
  it("pairs the batter's dismissals with their latest real session", () => {
    const { match, batter } = matchWithDismissal();
    const link = netsMiddle([{ id: "s1", batterId: batter, result: real() }], [match]);
    expect(link?.batterId).toBe(batter);
    expect(link?.middle).toEqual({ howOut: "bowled", count: 1, of: 1, last: "bowled" });
  });
  it("leaves the match half empty rather than inventing one", () => {
    const { match } = matchWithDismissal();
    const link = netsMiddle([{ id: "s1", batterId: "someone-else", result: real() }], [match]);
    if (link) expect(link.middle).toBeNull();
  });
});
