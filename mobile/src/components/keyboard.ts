import { createContext, useCallback, useContext, useEffect, type RefObject } from "react";
import { findNodeHandle, Keyboard, TextInput, type ScrollView } from "react-native";

/**
 * Keeps the field you're typing in above the keyboard (Quinn, QA of #48: Teams › New team).
 * `automaticallyAdjustKeyboardInsets` makes room under the content; this scrolls the focused
 * field into that room once the keyboard's frame is known, when the frame changes (the QuickType
 * bar), and when focus moves to another field while the keyboard is already up.
 */
export function useKeepFocusedFieldVisible(scroll: RefObject<ScrollView | null>, gap = 96) {
  const reveal = useCallback(() => {
    const input = TextInput.State.currentlyFocusedInput();
    // findNodeHandle accepts the focused host element at runtime; its types predate Fabric.
    const handle = input ? findNodeHandle(input as unknown as Parameters<typeof findNodeHandle>[0]) : null;
    if (handle && scroll.current)
      scroll.current.scrollResponderScrollNativeHandleToKeyboard(handle, gap, true);
  }, [scroll, gap]);
  useEffect(() => {
    const subs = [
      Keyboard.addListener("keyboardDidShow", reveal),
      Keyboard.addListener("keyboardDidChangeFrame", reveal),
    ];
    return () => subs.forEach((s) => s.remove());
  }, [reveal]);
  return reveal;
}

/** Lets a field ask its scroll container to reveal it when it gains focus. */
export const KeyboardReveal = createContext<() => void>(() => {});

/** Called by Field on focus: if the keyboard is already up, scroll this field into view. */
export function useRevealOnFocus() {
  const reveal = useContext(KeyboardReveal);
  return useCallback(() => {
    if (Keyboard.isVisible()) setTimeout(reveal, 50);
  }, [reveal]);
}
