import { it, expect } from "vitest";
import { csvCell, matchCSV } from "../src/scoring/csv";
import { readFileSync, readdirSync } from "node:fs";
import { decodeMatch, replay } from "../src/scoring/match";
it("escapes spreadsheet formulas, quotes and line breaks", () => {
  expect(csvCell("=1+1")).toBe('"\'=1+1"');
  expect(csvCell(' A,"B"\nC')).toBe('" A,""B""\nC"');
});

it("exports every golden scorecard from replay", () => {
  const dir = new URL("../../../contract/scoring/fixtures/", import.meta.url);
  for (const file of readdirSync(dir).filter((f) => f.endsWith(".json"))) {
    const m = decodeMatch(
      JSON.parse(readFileSync(new URL(file, dir), "utf8")).match,
    );
    m.teams[0].name = '=HYPERLINK("x")';
    const out = matchCSV(m);
    expect(out).toContain(csvCell(m.teams.map((t) => t.name).join(" v ")));
    for (const inn of replay(m).innings)
      expect(out).toContain(csvCell(inn.oversText));
  }
});
