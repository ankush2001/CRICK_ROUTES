import { useEffect, useRef } from "react";
import { AccessibilityInfo, findNodeHandle, type View } from "react-native";

/**
 * Speaks a message with VoiceOver or TalkBack. On iOS `accessibilityLiveRegion` does nothing, so
 * results ("Four. Aces 24 for 1, 3.2 overs") and errors are announced explicitly.
 */
export function announce(message: string): void {
  if (message) AccessibilityInfo.announceForAccessibility(message);
}

/** Moves screen-reader focus to a mounted element (a panel's heading), if there is one. */
export function focusOn(element: Parameters<typeof findNodeHandle>[0] | null | undefined): void {
  const handle = element ? findNodeHandle(element) : null;
  if (handle) AccessibilityInfo.setAccessibilityFocus(handle);
}

/** Moves screen-reader focus to the returned ref when the component appears (opened panels). */
export function useFocusOnMount<T extends View>() {
  const ref = useRef<T>(null);
  useEffect(() => {
    const handle = ref.current ? findNodeHandle(ref.current) : null;
    if (handle) AccessibilityInfo.setAccessibilityFocus(handle);
  }, []);
  return ref;
}

/** "24/1" read as "24 for 1". */
export const spokenScore = (runs: number, wickets: number) =>
  `${runs} for ${wickets}`;

/** "3.2" read as "3.2 overs" ("1 over" for exactly one). */
export const spokenOvers = (oversText: string) =>
  `${oversText} ${oversText === "1.0" || oversText === "1" ? "over" : "overs"}`;
