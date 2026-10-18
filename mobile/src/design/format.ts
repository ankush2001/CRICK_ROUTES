/**
 * Shared words for dates and counts (usability panel #7 and #8: raw ISO dates and "1 fours").
 * One formatter for every screen, so "16 Oct, 7:18 pm" reads the same everywhere. Pure and
 * unit-tested; uses the phone's local time zone.
 */

const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const monthsLong = [
  "January",
  "February",
  "March",
  "April",
  "May",
  "June",
  "July",
  "August",
  "September",
  "October",
  "November",
  "December",
];
const weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];

type DateInput = string | number | Date;

function toDate(value: DateInput): Date | null {
  const d = value instanceof Date ? value : new Date(typeof value === "string" && /^\d+$/.test(value) ? Number(value) : value);
  return Number.isNaN(d.getTime()) ? null : d;
}

/** "16 Oct", or "16 Oct 2025" when it isn't this year. "Unknown date" for bad input. */
export function humanDate(value: DateInput, now: Date = new Date()): string {
  const d = toDate(value);
  if (!d) return "Unknown date";
  const base = `${d.getDate()} ${months[d.getMonth()]}`;
  return d.getFullYear() === now.getFullYear() ? base : `${base} ${d.getFullYear()}`;
}

/** "7:18 pm". */
export function humanTime(value: DateInput): string {
  const d = toDate(value);
  if (!d) return "";
  const h = d.getHours(),
    m = d.getMinutes();
  return `${h % 12 || 12}:${String(m).padStart(2, "0")} ${h < 12 ? "am" : "pm"}`;
}

/** "16 Oct, 7:18 pm" (with the year when it isn't this year). */
export function humanDateTime(value: DateInput, now: Date = new Date()): string {
  const d = toDate(value);
  return d ? `${humanDate(d, now)}, ${humanTime(d)}` : "Unknown date";
}

/** "Thursday 16 October", for headings and VoiceOver. */
export function humanDateLong(value: DateInput, now: Date = new Date()): string {
  const d = toDate(value);
  if (!d) return "Unknown date";
  const base = `${weekdays[d.getDay()]} ${d.getDate()} ${monthsLong[d.getMonth()]}`;
  return d.getFullYear() === now.getFullYear() ? base : `${base} ${d.getFullYear()}`;
}

const irregular: Record<string, string> = {
  six: "sixes",
  match: "matches",
  innings: "innings",
  batch: "batches",
  "leg bye": "leg byes",
  "no-ball": "no-balls",
};

/** "1 four", "2 fours", "1 six", "3 sixes", "1 innings", "2 matches". */
export function plural(n: number, one: string, many?: string): string {
  return `${n} ${n === 1 ? one : (many ?? irregular[one] ?? `${one}s`)}`;
}

const modeWords: Record<string, string> = {
  NETS: "Nets",
  BOWLING_MACHINE: "Bowling machine",
  MATCH: "Match",
};

/**
 * A session's display title. Sessions saved before this formatter got automatic titles such as
 * "NETS · 10/16/2026"; those are shown as "Nets · 16 Oct". Titles a person typed are kept.
 */
export function sessionTitle(title: string, mode: string, createdAt: DateInput, now: Date = new Date()): string {
  const automatic = /^(NETS|BOWLING_MACHINE|MATCH) · /.test(title);
  return automatic ? `${modeWords[mode] ?? "Session"} · ${humanDate(createdAt, now)}` : title;
}
