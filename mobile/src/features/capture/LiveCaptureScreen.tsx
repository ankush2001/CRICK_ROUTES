import { useCallback, useState } from "react";
import { router, useFocusEffect } from "expo-router";
import { randomUUID } from "expo-crypto";
import { Screen, Body, Button, ErrorText } from "../../components/ui";
import { LiveCapturePanel, type LiveCaptureOutcome } from "./LiveCapturePanel";
import { database } from "../../data/database";
import { auth } from "../../data/auth";
import { saveVideoToPhotos } from "../../data/photoExport";
export default function LiveCaptureScreen() {
  const [hand, setHand] = useState<"RIGHT" | "LEFT">("RIGHT"),
    [error, setError] = useState(""),
    [saved, setSaved] = useState(false);
  useFocusEffect(
    useCallback(() => {
      let active = true;
      void database()
        .then((db) => db.preferences.get())
        .then((p) => {
          if (active) setHand(p.defaultHand);
        })
        .catch((e) => {
          if (active) setError(e.message);
        });
      return () => {
        active = false;
      };
    }, []),
  );
  async function finish(outcome: LiveCaptureOutcome) {
    const db = await database();
    // Native saves the original recording and live metadata together before emitting completion.
    if (
      !(await db.videoDrafts.list()).some(
        (d) => d.videoUri === outcome.videoUri,
      )
    )
      await db.videoDrafts.add({
        id: randomUUID(),
        videoUri: outcome.videoUri,
        createdAt: new Date().toISOString(),
        ownerAccountId: (await auth.get()).currentId ?? undefined,
      });
    setSaved(true);
    if ((await db.preferences.get()).autoSavePhotos)
      try {
        await saveVideoToPhotos(outcome.videoUri);
      } catch (e) {
        setError(
          `The recording is saved in the app. Photos copy failed: ${e instanceof Error ? e.message : "Try again from Settings."}`,
        );
      }
  }
  return (
    <Screen title="Live bowling speed">
      <ErrorText message={error} />
      <LiveCapturePanel defaultHand={hand} onFinished={finish} />
      {saved && (
        <Body>
          Recording saved. Open Analysis to review the full video and reconcile
          live estimates.
        </Body>
      )}
      <Button
        title="Open saved recordings"
        onPress={() => router.navigate("/analysis")}
      />
    </Screen>
  );
}
