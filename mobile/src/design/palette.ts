/**
 * Colour palettes for the Expo app: Floodlit (dark), Day (light) and Sunlight (scoring only).
 *
 * Values follow docs/UI_DIRECTION.md §2.1 ("Under lights, on the strip", proposal, 2026-10-13).
 * They are kept Expo-only until the founder decides whether the shared design/tokens.json changes
 * too (UI_DIRECTION §7.2). To apply a new direction, edit this file: every component reads colour
 * through `useTheme()`, never from here directly.
 *
 * All text colours are solid (no alpha) so contrast is predictable on every surface.
 */
export interface Palette {
  /** Screen background. */
  background: string;
  /** Bottom sheets, tab bar, grouped sections. */
  backgroundRaised: string;
  /** Cards and keys. */
  surface: string;
  /** Pressed state, nested blocks, selected rows. */
  surfaceHigh: string;
  /** 1 px decorative hairline around cards and keys. */
  stroke: string;
  /** Outlined buttons, chips, empty glyph slots (at least 3:1 on every background). */
  strokeStrong: string;
  textPrimary: string;
  textSecondary: string;
  textTertiary: string;
  /** Volt: the ball you're looking at, the one primary action. Never decorative. */
  accent: string;
  onAccent: string;
  /** Wicket, beaten, destructive. */
  wicket: string;
  onWicket: string;
  /** Four, six, middled. */
  boundary: string;
  /** Extras, edges, low confidence, Edited. */
  warning: string;
  /** Simulated / example data only. */
  simulated: string;
  pads: string;
  noContact: string;
  turf: string;
  turfStripe: string;
  pitch: string;
  chalk: string;
  pitchLabel: string;
  /**
   * Marks drawn on the pitch and turf (creases, unselected and low-confidence ball markers):
   * at least 3:1 on both in every palette (WCAG non-text contrast). Chalk under lights, ink by day.
   */
  marker: string;
}

export const floodlit: Palette = {
  background: "#06100C",
  backgroundRaised: "#0C1914",
  surface: "#12211B",
  surfaceHigh: "#1A2C24",
  stroke: "#FFFFFF14",
  strokeStrong: "#7F8C85",
  textPrimary: "#F2EFE6",
  textSecondary: "#AEB6AE",
  textTertiary: "#8C978F",
  accent: "#C8FF2E",
  onAccent: "#0A1406",
  wicket: "#FF7B7B",
  onWicket: "#1A0606",
  boundary: "#3DDC97",
  warning: "#FFB547",
  simulated: "#7FD1FF",
  pads: "#B79CFF",
  noContact: "#8FA3B0",
  turf: "#0E2419",
  turfStripe: "#11291D",
  pitch: "#5E4E31",
  chalk: "#F2EFE6",
  pitchLabel: "#F2EFE6BF",
  marker: "#F2EFE6",
};

export const day: Palette = {
  background: "#F4F2EA",
  backgroundRaised: "#FFFFFF",
  surface: "#FFFFFF",
  surfaceHigh: "#EAE6D8",
  stroke: "#0B181414",
  strokeStrong: "#737B75",
  textPrimary: "#0B1812",
  textSecondary: "#46524B",
  textTertiary: "#5B665F",
  accent: "#3F6B00",
  onAccent: "#FFFFFF",
  wicket: "#B8282A",
  onWicket: "#FFFFFF",
  boundary: "#0B6E47",
  warning: "#7A4A00",
  simulated: "#0A5F8E",
  pads: "#5E40B5",
  noContact: "#55646E",
  turf: "#D5E6D6",
  turfStripe: "#CCDFCD",
  pitch: "#DCC693",
  chalk: "#FFFFFF",
  pitchLabel: "#3D2F14",
  marker: "#0B1812",
};

/** Scoring screen only, for bright sun: pure white, black text, heavier strokes. */
export const sunlight: Palette = {
  ...day,
  background: "#FFFFFF",
  backgroundRaised: "#FFFFFF",
  surface: "#FFFFFF",
  surfaceHigh: "#F0F0F0",
  stroke: "#000000",
  strokeStrong: "#000000",
  textPrimary: "#000000",
  textSecondary: "#33403A",
  textTertiary: "#33403A",
  accent: "#2F5200",
  wicket: "#A3001B",
  warning: "#6B3E00",
  boundary: "#00573A",
  marker: "#000000",
};

export type PaletteName = "floodlit" | "day" | "sunlight";
export const palettes: Record<PaletteName, Palette> = { floodlit, day, sunlight };

/** `#RRGGBB` plus an opacity (0–1), for tints such as a 10% warning key fill. */
export function withAlpha(hex: string, opacity: number): string {
  const base = hex.length === 9 ? hex.slice(0, 7) : hex;
  const a = Math.round(Math.max(0, Math.min(1, opacity)) * 255)
    .toString(16)
    .padStart(2, "0")
    .toUpperCase();
  return `${base}${a}`;
}
