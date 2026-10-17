import { useWindowDimensions } from "react-native";

/**
 * Text size at which the scoring screen switches to its compact layout (panel #3): iOS
 * "Larger Text" accessibility sizes start above 1.3×. Small phones get it too.
 */
export const largeTextScale = 1.3;
export const smallPhoneHeight = 700;

export interface ScoringLayout {
  /** One-line pinned score, tight keypad, full-screen shot sheet. */
  compact: boolean;
  fontScale: number;
}

export function scoringLayout(fontScale: number, height: number): ScoringLayout {
  return { compact: fontScale >= largeTextScale || height < smallPhoneHeight, fontScale };
}

/** Re-renders when the text size or window changes (no app reload needed). */
export function useScoringLayout(): ScoringLayout {
  const { fontScale, height } = useWindowDimensions();
  return scoringLayout(fontScale || 1, height);
}
