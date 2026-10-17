import { describe, it, expect } from "vitest";
import { fixChanges, fixSummary } from "./fixWords";

const name = (id: string | null) => ({ r: "Ravi", s: "Sam", b: "Bumrah", k: "Kohli", f: "Fielder" })[id ?? ""] ?? "—";
const facts = (ball: object, more: object = {}) => ({ ball, striker: "r", bowler: "b", ...more });

describe("what a fix changed", () => {
  it("says runs changes plainly", () => {
    const c = fixChanges(facts({ batRuns: 2 }), facts({ batRuns: 3 }), name);
    expect(c).toEqual(["2 → 3 runs"]);
    expect(fixSummary("0.6", c)).toBe("Ball 0.6 fixed: 2 → 3 runs");
    expect(fixChanges(facts({ batRuns: 4 }), facts({ batRuns: 4, isBoundary: true }), name)).toEqual(["4 runs → a four"]);
    expect(fixChanges(facts({ batRuns: 1 }), facts({ batRuns: 0 }), name)).toEqual(["1 → 0 runs"]);
  });
  it("covers extras, wickets with a fielder, the striker and the bowler", () => {
    expect(fixChanges(facts({ batRuns: 0 }), facts({ extra: "wide", extraRuns: 1 }), name)).toEqual(["no extra → wide + 1"]);
    expect(
      fixChanges(facts({ batRuns: 0 }), facts({ batRuns: 0, wicket: { kind: "caught", batter: "r", fielder: "f" } }), name),
    ).toEqual(["wicket added: Caught, Ravi (Fielder)"]);
    expect(
      fixChanges(facts({ wicket: { kind: "bowled", batter: "r" } }), facts({}), name),
    ).toEqual(["wicket removed (Bowled, Ravi)"]);
    expect(fixChanges(facts({}), facts({}, { striker: "s" }), name)).toEqual(["facing: Ravi → Sam"]);
    expect(fixChanges(facts({}), facts({}, { bowler: "k", wholeOver: true }), name)).toEqual(["bowler: Bumrah → Kohli (whole over)"]);
  });
  it("is empty when nothing changed (defaults count as the same)", () => {
    expect(fixChanges(facts({ batRuns: 2 }), facts({ batRuns: 2, extra: null, extraRuns: 0, isBoundary: false, wicket: null }), name)).toEqual([]);
  });
});
