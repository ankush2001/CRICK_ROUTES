import { Alert } from "react-native";
import { auth } from "../../data/auth";
import { needsJuniorConfirm } from "../../data/privacy";
import { juniorIds } from "../../data/privacyStore";

/**
 * On a shared phone, a junior's practice clip asks before it opens (panel #10), unless the
 * current profile is that junior's. If the junior list can't be read, it asks anyway.
 */
export async function mayOpenClip(batterId: string | undefined, batterName?: string): Promise<boolean> {
  if (!batterId) return true;
  const [juniors, book] = await Promise.all([
    juniorIds().catch(() => new Set([batterId])),
    auth.get(),
  ]);
  const current = book.accounts.find((a) => a.id === book.currentId);
  if (!needsJuniorConfirm(batterId, juniors, current?.playerId)) return true;
  return new Promise((resolve) =>
    Alert.alert(
      "Open a junior's practice clip?",
      `${batterName ?? "This player"} is marked as a junior on this phone. Open it only if you're their coach, parent or guardian, or they're with you.`,
      [
        { text: "Cancel", style: "cancel", onPress: () => resolve(false) },
        { text: "Open clip", onPress: () => resolve(true) },
      ],
      { cancelable: true, onDismiss: () => resolve(false) },
    ),
  );
}
