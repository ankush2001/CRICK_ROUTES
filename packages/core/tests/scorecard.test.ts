import { it, expect } from "vitest";
import { readFileSync, readdirSync } from "node:fs";
import { decodeMatch, record, undo, replay } from "../src/scoring/match";
import { scorecardHTML } from "../src/scoring/scorecard";
it("exports replayed golden scorecards with escaped names and match-specific balls per over", () => {
  const folder = new URL(
    "../../../contract/scoring/fixtures/",
    import.meta.url,
  );
  for (const file of readdirSync(folder).filter((f) => f.endsWith(".json"))) {
    const fixture = JSON.parse(readFileSync(new URL(file, folder), "utf8"));
    let m = decodeMatch(fixture.match);
    for (const step of fixture.then ?? [])
      if (!step.expectError)
        m = step.op === "undo" ? undo(m) : record(m, step.event);
    m.teams[0].name = "<script>alert(1)</script>";
    const html = scorecardHTML(m);
    expect(html).not.toContain("<script>");
    expect(html).toContain("&lt;script&gt;");
    for (const i of replay(m).innings) {
      expect(html).toContain(`${i.runs}/${i.wickets}`);
      expect(html).toContain(`${i.oversText} overs`);
    }
    expect(html).toContain(`${m.config.ballsPerOver ?? 6} balls per over`);
  }
});
