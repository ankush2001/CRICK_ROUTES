import { it, expect } from "vitest";
import { readFileSync, readdirSync } from "node:fs";
import { decodeMatch, record, undo, replay } from "../src/scoring/match";
const folder = new URL("../../../contract/scoring/fixtures/", import.meta.url);
function subset(actual: unknown, expected: unknown): void {
  if (Array.isArray(expected)) {
    expect(Array.isArray(actual)).toBe(true);
    const rows = actual as unknown[];
    if (expected.some((x) => x && typeof x === "object" && "player" in x)) {
      for (const row of expected)
        subset(
          rows.find((r: any) => r.player === row.player),
          row,
        );
    } else {
      expect(rows.length).toBe(expected.length);
      expected.forEach((x, i) => subset(rows[i], x));
    }
    return;
  }
  if (expected !== null && typeof expected === "object") {
    expect(actual).toBeTruthy();
    for (const [key, value] of Object.entries(expected))
      subset((actual as Record<string, unknown>)[key], value);
    return;
  }
  if (typeof expected === "number") expect(actual).toBeCloseTo(expected, 8);
  else expect(actual).toEqual(expected);
}
for (const file of readdirSync(folder).filter((f) => f.endsWith(".json")))
  it(`scoring conformance: ${file}`, () => {
    const fixture = JSON.parse(readFileSync(new URL(file, folder), "utf8"));
    let match = decodeMatch(fixture.match);
    for (const step of fixture.then ?? []) {
      if (step.op === "undo") match = undo(match);
      else if (step.expectError) {
        const previous = JSON.stringify(match);
        expect(() => record(match, step.event)).toThrowError(
          expect.objectContaining({ code: step.expectError }),
        );
        expect(JSON.stringify(match)).toBe(previous);
      } else match = record(match, step.event);
    }
    subset(replay(match), fixture.expected);
    expect(replay(decodeMatch(JSON.parse(JSON.stringify(match))))).toEqual(
      replay(match),
    );
  });
