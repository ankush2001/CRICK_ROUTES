import { replay } from "./match";
import type { Match } from "./types";
const escape = (value: unknown) =>
  String(value ?? "—").replace(
    /[&<>"']/g,
    (c) =>
      ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[
        c
      ]!,
  );
export function scorecardHTML(match: Match): string {
  const bpo = match.config.ballsPerOver ?? 6,
    state = replay(match),
    name = (id: string | null) =>
      escape(match.players.find((p) => p.id === id)?.name ?? id),
    team = (id: string) =>
      escape(match.teams.find((t) => t.id === id)?.name ?? id);
  return `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><style>body{font:12px -apple-system,Arial,sans-serif;color:#172335;padding:24px}h1{font-size:25px}h2{margin-top:28px}table{border-collapse:collapse;width:100%;margin:10px 0 18px}th,td{text-align:left;padding:7px;border-bottom:1px solid #d9dfe7}th{background:#eef2f6}.note{color:#526174}tr{break-inside:avoid}thead{display:table-header-group}footer{margin-top:24px}</style><title>Crick Routes scorecard</title></head><body><h1>${match.teams.map((t) => escape(t.name)).join(" v ")}</h1><p>${escape(match.config.date)} · ${match.config.oversPerInnings} overs · ${bpo} balls per over · ${escape(match.config.format)}</p><h2>${escape(state.result ?? "Match in progress")}</h2>${state.innings.map((inn, index) => `<section><h2>Innings ${index + 1}: ${team(inn.battingTeam)} · ${inn.runs}/${inn.wickets}</h2><p>${inn.oversText} overs · Extras ${inn.extras.total} (WD ${inn.extras.wides}, NB ${inn.extras.noBalls}, B ${inn.extras.byes}, LB ${inn.extras.legByes})</p><table><thead><tr><th>Batter</th><th>Dismissal</th><th>R</th><th>B</th><th>4s</th><th>6s</th><th>SR</th></tr></thead><tbody>${inn.batting.map((b) => `<tr><td>${name(b.player)}</td><td>${b.out ? `${escape(b.dismissal)}${b.fielder ? " · " + name(b.fielder) : ""}${b.dismissedBy ? " b " + name(b.dismissedBy) : ""}` : b.retiredHurt ? "Retired hurt" : b.retiredAtCap ? "Retired at cap" : "Not out"}</td><td>${b.runs}</td><td>${b.balls}</td><td>${b.fours}</td><td>${b.sixes}</td><td>${b.strikeRate?.toFixed(2) ?? "—"}</td></tr>`).join("")}</tbody></table><table><thead><tr><th>Bowler</th><th>O</th><th>M</th><th>R</th><th>W</th><th>WD</th><th>NB</th><th>Econ</th></tr></thead><tbody>${inn.bowling.map((b) => `<tr><td>${name(b.player)}</td><td>${b.oversText}</td><td>${b.maidens}</td><td>${b.runs}</td><td>${b.wickets}</td><td>${b.wides}</td><td>${b.noBalls}</td><td>${b.economy?.toFixed(2) ?? "—"}</td></tr>`).join("")}</tbody></table><p>Fall of wickets: ${inn.fallOfWickets.map((w) => `${w.runs}/${w.wicketNumber} (${name(w.batter)}, ${Math.floor(w.ballsIntoInnings / bpo)}.${w.ballsIntoInnings % bpo})`).join("; ") || "None"}</p></section>`).join("")}<footer class="note">Crick Routes · Saved scorecard copy. Later corrections may change these figures.</footer></body></html>`;
}
