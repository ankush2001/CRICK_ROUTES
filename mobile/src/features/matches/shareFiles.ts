import type { Match } from "@crick-routes/core/src/scoring/types";

/** "Chennai Kings" → "Chennai-Kings": letters and digits (any script) kept, the rest become dashes. */
export function fileSafe(text: string, max = 40): string {
  const safe = text
    .normalize("NFC")
    .replace(/[^\p{L}\p{M}\p{N}]+/gu, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, max)
    .replace(/-+$/, "");
  return safe || "Team";
}

/** The match day as YYYY-MM-DD in the phone's time zone (not UTC, so an evening match keeps its date). */
export function matchDay(iso: string): string {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return "undated";
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

/**
 * The file name people see in WhatsApp or Files (panel #5: "5A2C….pdf" told them nothing):
 * "Chennai-Kings-v-Mumbai-Strikers-2026-10-16.pdf". Never an id.
 */
export function scorecardFileName(match: Pick<Match, "teams" | "config">, ext: "pdf" | "csv"): string {
  const [a, b] = match.teams.map((t) => fileSafe(t.name));
  return `${a ?? "Team"}-v-${b ?? "Team"}-${matchDay(match.config.date)}.${ext}`;
}
