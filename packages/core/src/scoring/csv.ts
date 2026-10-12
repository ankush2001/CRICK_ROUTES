import { deliveries, replay } from "./match";
import type { Match } from "./types";
/** CSV strings are quoted and spreadsheet formula prefixes neutralized. */
export function csvCell(value: unknown): string {
  const raw = String(value ?? ""),
    safe = /^[\s]*[=+\-@]/.test(raw) ? `'${raw}` : raw;
  return `"${safe.replace(/"/g, '""')}"`;
}
export function matchCSV(match: Match): string {
  const state = replay(match),
    name = (id?: string | null) =>
      match.players.find((p) => p.id === id)?.name ?? id ?? "";
  const rows: unknown[][] = [
    [
      "Crick Routes scorecard",
      match.teams.map((t) => t.name).join(" v "),
      match.config.date,
      match.config.format ?? "standard",
    ],
    ["Result", state.result ?? "In progress"],
  ];
  for (const [i, inn] of state.innings.entries()) {
    rows.push(
      [],
      [
        "Innings",
        i + 1,
        "Runs",
        inn.runs,
        "Wickets",
        inn.wickets,
        "Overs",
        inn.oversText,
      ],
      ["Batter", "Dismissal", "Runs", "Balls", "Fours", "Sixes", "Strike rate"],
    );
    for (const b of inn.batting)
      rows.push([
        name(b.player),
        b.dismissal ??
          (b.retiredHurt
            ? "Retired hurt"
            : b.retiredAtCap
              ? "Retired at cap"
              : "Not out"),
        b.runs,
        b.balls,
        b.fours,
        b.sixes,
        b.strikeRate ?? "",
      ]);
    rows.push(
      [],
      [
        "Bowler",
        "Overs",
        "Maidens",
        "Runs",
        "Wickets",
        "Wides",
        "No balls",
        "Economy",
      ],
    );
    for (const b of inn.bowling)
      rows.push([
        name(b.player),
        b.oversText,
        b.maidens,
        b.runs,
        b.wickets,
        b.wides,
        b.noBalls,
        b.economy ?? "",
      ]);
  }
  rows.push(
    [],
    [
      "Event index",
      "Innings",
      "Over",
      "Batter",
      "Bowler",
      "Bat runs",
      "Extra",
      "Extra runs",
      "Wicket",
    ],
  );
  for (const d of deliveries(match))
    rows.push([
      d.eventIndex,
      d.innings,
      d.over,
      name(d.striker),
      name(d.bowler),
      d.ball.batRuns ?? 0,
      d.ball.extra ?? "",
      d.ball.extraRuns ?? 0,
      d.ball.wicket?.kind ?? "",
    ]);
  return rows.map((r) => r.map(csvCell).join(",")).join("\r\n") + "\r\n";
}
