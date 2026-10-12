import type { Fields } from "./syncProtocol";
const object = (v: unknown): Fields =>
  v !== null && typeof v === "object" && !Array.isArray(v) ? (v as Fields) : {};
const text = (v: unknown, fallback = "—") =>
  typeof v === "string" ? v : fallback;
const number = (v: unknown) =>
  typeof v === "number" && Number.isFinite(v) && v >= 0 ? v : 0;
const list = (v: unknown) => (Array.isArray(v) ? v : []);
/** Follow data is untrusted. A malformed public score must not crash the mobile screen. */
export function publicScore(data: Fields) {
  const summary = object(data.summary),
    teams = object(data.teamNames),
    lineup = object(data.lineup);
  const name = (id: unknown) => text(lineup[text(id)], text(id));
  return {
    title: text(data.title, "Live match"),
    ready: summary.seq === data.lastSeq,
    result: text(summary.result, "Live score"),
    striker: name(summary.striker),
    nonStriker: name(summary.nonStriker),
    bowler: name(summary.bowler),
    thisOver: list(summary.thisOver)
      .map((v) => text(v, "?"))
      .join(" · "),
    innings: list(summary.innings)
      .slice(0, 4)
      .map((value) => {
        const i = object(value);
        return {
          team: text(teams[text(i.batting)], text(i.batting)),
          runs: number(i.runs),
          wickets: number(i.wickets),
          overs: text(i.overs),
          batters: list(i.batters).map((value) => {
            const b = object(value);
            return {
              name: name(b.p),
              runs: number(b.r),
              balls: number(b.b),
              dismissal: b.out
                ? text(object(b.out).k, "out")
                : b.rh
                  ? "retired hurt"
                  : "not out",
            };
          }),
          bowlers: list(i.bowlers).map((value) => {
            const b = object(value);
            return {
              name: name(b.p),
              overs: text(b.o),
              maidens: number(b.m),
              runs: number(b.r),
              wickets: number(b.w),
            };
          }),
        };
      }),
  };
}
