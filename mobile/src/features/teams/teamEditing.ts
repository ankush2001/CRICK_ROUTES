import type { ScoringPlayer, ScoringTeam } from "@crick-routes/core/src/scoring/types";

/**
 * Field-level checks for the team and player editors, matching what the roster repository
 * accepts, so a save never fails with a vague message (Quinn, QA of #48). Pure, so tested.
 */
export const teamColours = [
  { id: "#F97316", name: "Ember" },
  { id: "#38BDF8", name: "Sky" },
  { id: "#EF4444", name: "Crimson" },
  { id: "#818CF8", name: "Indigo" },
  { id: "#14B8A6", name: "Teal" },
  { id: "#EAB308", name: "Gold" },
] as const;

/** The first colour no other team uses, so two new teams don't start alike. */
export function nextColour(teams: readonly Pick<ScoringTeam, "colorHex">[]): string {
  const used = new Set(teams.map((t) => t.colorHex.toUpperCase()));
  return (teamColours.find((c) => !used.has(c.id.toUpperCase())) ?? teamColours[teams.length % teamColours.length]!).id;
}

export interface TeamErrors {
  name?: string;
  shortName?: string;
}

export function teamErrors(team: ScoringTeam, others: readonly ScoringTeam[]): TeamErrors {
  const errors: TeamErrors = {};
  const name = team.name.trim(),
    short = team.shortName.trim().toUpperCase();
  if (!name) errors.name = "Give the team a name.";
  else if (name.length > 80) errors.name = "Keep the name to 80 characters.";
  else if (others.some((t) => t.id !== team.id && t.name.trim().toLowerCase() === name.toLowerCase()))
    errors.name = "Another team already has this name.";
  if (!short) errors.shortName = "Add a short name for the scoreboard, up to 6 letters or numbers.";
  else if (!/^[A-Z0-9]{1,6}$/.test(short)) errors.shortName = "Use up to 6 letters or numbers, no spaces.";
  return errors;
}

export function playerErrors(player: ScoringPlayer): { name?: string } {
  const name = player.name.trim();
  if (!name) return { name: "Give the player a name." };
  if (name.length > 120) return { name: "Keep the name to 120 characters." };
  return {};
}

/** Suggests a short name from the team name ("Riverside CC" → "RCC"). */
export function suggestShortName(name: string): string {
  const words = name.trim().toUpperCase().replace(/[^A-Z0-9 ]/g, "").split(/\s+/).filter(Boolean);
  return (words.length > 1 ? words.map((w) => w[0]).join("") : (words[0] ?? "")).slice(0, 3);
}
