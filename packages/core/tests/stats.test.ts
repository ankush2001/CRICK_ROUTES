import { it, expect } from "vitest";
import fixture from "../../../contract/scoring/fixtures/correction-ball-edit.json";
import { decodeMatch, record } from "../src/scoring/match";
import { careerStats, leaderboard } from "../src/scoring/stats";
it("keeps not-out averages unavailable and respects corrected runs", () => {
  const m = decodeMatch(fixture.match),
    stats = careerStats([m], "asha");
  expect(stats.batting.runs).toBe(4);
  expect(stats.batting.average).toBeNull();
  expect(stats.batting.balls).toBe(4);
  expect(stats.batting.matches).toBe(1);
  expect(careerStats([m], "nobody").batting.matches).toBe(0);
});
it("separates house-rule matches by default", () => {
  const m = decodeMatch(fixture.match);
  m.config.format = "box";
  expect(careerStats([m], "asha").batting.runs).toBe(0);
  expect(careerStats([m], "asha", "houseRules").batting.runs).toBe(4);
});
it("does not rank averages with fewer than three innings", () => {
  const m = decodeMatch(fixture.match);
  expect(leaderboard("strikeRate", m.players, [m])).toEqual([]);
  expect(leaderboard("runs", m.players, [m])[0]).toMatchObject({
    player: "ben",
    value: 7,
  });
});
it("counts overs using each match balls-per-over", () => {
  let m = decodeMatch(fixture.match);
  m = { ...m, events: m.events.slice(0, 2) };
  m.config.ballsPerOver = 8;
  for (let i = 0; i < 4; i++) m = record(m, { type: "ball", batRuns: 2 });
  const b = careerStats([m], "eli").bowling;
  expect(b.oversBowled).toBe(0.5);
  expect(b.economy).toBe(16);
  expect(b.average).toBeNull();
});
