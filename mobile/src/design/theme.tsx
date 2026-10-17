import {
  createContext,
  useContext,
  useEffect,
  useState,
  type PropsWithChildren,
} from "react";
import {
  AccessibilityInfo,
  Platform,
  useColorScheme,
  useWindowDimensions,
  type TextStyle,
} from "react-native";
import { StatusBar } from "expo-status-bar";
import { palettes, type Palette, type PaletteName } from "./palette";

/**
 * The one place the Expo app's look is defined: colours (palette.ts), type, spacing, radius and
 * motion. Components read it with `useTheme()`. Values follow docs/UI_DIRECTION.md §2.
 */

/** iOS: SF Pro Rounded for numbers. Android: the system font with tabular figures. */
const rounded = Platform.select({ ios: "ui-rounded", default: undefined });

type TypeToken = TextStyle & { fontSize: number; lineHeight: number };
const number = (size: number, line: number, weight: TextStyle["fontWeight"]): TypeToken => ({
  fontSize: size,
  lineHeight: line,
  fontWeight: weight,
  fontFamily: rounded,
  fontVariant: ["tabular-nums"],
});

export const type = {
  /** The live score only. */
  score: number(56, 62, "700"),
  /** One hero number per block. */
  display: number(44, 50, "700"),
  largeTitle: { fontSize: 34, lineHeight: 41, fontWeight: "700" } as TypeToken,
  title: { fontSize: 28, lineHeight: 34, fontWeight: "700" } as TypeToken,
  title2: { fontSize: 22, lineHeight: 28, fontWeight: "600" } as TypeToken,
  headline: { fontSize: 17, lineHeight: 22, fontWeight: "600" } as TypeToken,
  body: { fontSize: 17, lineHeight: 24, fontWeight: "400" } as TypeToken,
  callout: { fontSize: 15, lineHeight: 21, fontWeight: "400" } as TypeToken,
  /** Stats in rows (run rate, partnership). */
  number: number(20, 24, "600"),
  /** Scoring keys. */
  key: number(30, 34, "700"),
  caption: { fontSize: 13, lineHeight: 18, fontWeight: "500" } as TypeToken,
  /** Uppercase labels ("PARTNERSHIP", "BETA"). The smallest text in the app. */
  micro: {
    fontSize: 12,
    lineHeight: 16,
    fontWeight: "600",
    letterSpacing: 0.6,
    textTransform: "uppercase",
  } as TypeToken,
} as const;

/** Rounded tabular numerals at any size (for scores inside rows and chips). */
export const numeral = (size: number, weight: TextStyle["fontWeight"] = "600") =>
  number(size, Math.round(size * 1.15), weight);

/**
 * Dynamic Type caps. Text scales with the phone's setting; keys and the live score stop growing
 * here (as the SwiftUI keypad did at XXXL) so the pad still fits four keys across.
 */
export const fontScaleCap = { key: 1.35, score: 1.2, glyph: 1.35 } as const;

export const space = {
  xxs: 4,
  xs: 8,
  s: 12,
  m: 16,
  l: 24,
  xl: 32,
  xxl: 48,
  xxxl: 64,
} as const;

export const radius = {
  chip: 10,
  control: 14,
  key: 18,
  card: 22,
  sheet: 32,
  pill: 999,
} as const;

/** Minimum touch targets. */
export const target = { min: 48, primary: 56, key: 78 } as const;

/** Built-in Animated timings (Reanimated is not a dependency; UI_DIRECTION §3). */
export const motion = {
  reduced: 150,
  select: 220,
  rope: 480,
  bails: 300,
} as const;

export interface Theme {
  name: PaletteName;
  dark: boolean;
  color: Palette;
  type: typeof type;
  space: typeof space;
  radius: typeof radius;
}

export function themeFor(name: PaletteName): Theme {
  return {
    name,
    dark: name === "floodlit",
    color: palettes[name],
    type,
    space,
    radius,
  };
}

/** Lets one screen force a palette (the scoring screen's Sunlight mode). */
const Override = createContext<PaletteName | null>(null);

export function ThemeOverride({
  palette,
  children,
}: PropsWithChildren<{ palette: PaletteName | null }>) {
  return (
    <Override.Provider value={palette}>
      {/* A forced palette sets the status bar too: dark text on Sunlight's white (Maya should-fix 5). */}
      {palette && <StatusBar style={palette === "floodlit" ? "light" : "dark"} />}
      {children}
    </Override.Provider>
  );
}

/** Floodlit or Day, following the phone, unless a screen overrides it. */
export function useTheme(): Theme {
  const scheme = useColorScheme();
  const forced = useContext(Override);
  return themeFor(forced ?? (scheme === "light" ? "day" : "floodlit"));
}

/** True while the phone's Reduce Motion setting is on: animations become 150 ms fades. */
/**
 * The phone's text size as a multiplier (1 at the default "Large"). It comes from
 * useWindowDimensions, so every component using it re-renders when the setting changes, with no
 * app reload (panel #8: a stale layout after changing text size).
 */
export function useFontScale(): number {
  return useWindowDimensions().fontScale || 1;
}

/** Above this, rows stack, tab labels give way to icons and side-by-side buttons go full width. */
export const largeTextAt = 1.3;

/**
 * Between the largest standard size (xxxLarge, about 1.35) and the first accessibility size
 * (AX1, about 1.65). Visible words that must not vanish at standard sizes switch here.
 */
export const accessibilityTextAt = 1.5;

/** True at the larger accessibility text sizes (panel #4: words breaking mid-word). */
export function useLargeText(): boolean {
  return useFontScale() > largeTextAt;
}

export function useReducedMotion(): boolean {
  const [reduced, setReduced] = useState(false);
  useEffect(() => {
    let live = true;
    void AccessibilityInfo.isReduceMotionEnabled()
      .then((v) => {
        if (live) setReduced(v);
      })
      .catch(() => {});
    const sub = AccessibilityInfo.addEventListener(
      "reduceMotionChanged",
      setReduced,
    );
    return () => {
      live = false;
      sub?.remove();
    };
  }, []);
  return reduced;
}
