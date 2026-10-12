import { it, expect } from "vitest";
import { publicScore } from "./cloudScore";
it("renders safe public initials and the confirmed summary", () => {
  const score = publicScore({
    title: "Match",
    lastSeq: 2,
    lineup: { a: "AC" },
    summary: {
      seq: 2,
      striker: "a",
      innings: [
        {
          batting: "t",
          runs: 3,
          wickets: 0,
          overs: "0.1",
          batters: [{ p: "a", r: 3, b: 1, out: null }],
          bowlers: [],
        },
      ],
    },
  });
  expect(score.ready).toBe(true);
  expect(score.striker).toBe("AC");
  expect(score.innings[0].batters[0].runs).toBe(3);
});
it("cannot crash the UI with malformed nested cloud data", () => {
  expect(() =>
    publicScore({
      title: { bad: true },
      summary: {
        seq: 5,
        innings: [null, { batters: [null, { p: {}, r: {} }], bowlers: "bad" }],
      },
    }),
  ).not.toThrow();
  expect(publicScore({ lastSeq: 3, summary: { seq: 2 } }).ready).toBe(false);
});
