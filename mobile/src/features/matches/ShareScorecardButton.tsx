import { useRef, useState } from "react";
import { ActivityIndicator, View } from "react-native";
import type { Match } from "@crick-routes/core/src/scoring/types";
import { Button } from "../../components/ui";
import { announce } from "../../components/a11y";
import { useTheme } from "../../design";
import { shareScorecard } from "../sharing/shareScorecard";
import { scorecardFileName } from "./shareFiles";
import { afterSheetsClose } from "./shareTiming";

/**
 * Share the scorecard as a PDF, in plain sight (panel #5: it was behind "…"). Shows
 * "Preparing PDF…" while the 3–4 s build runs, names the file after the match, and waits for
 * any closing sheet before the share sheet opens (iOS shows only one at a time).
 */
export function ShareScorecardButton({
  match,
  primary = false,
  onError,
}: {
  /** The match as displayed (roster names resolved). */
  match: Match;
  primary?: boolean;
  onError: (message: string) => void;
}) {
  const t = useTheme();
  const [preparing, setPreparing] = useState(false);
  const lock = useRef(false);
  async function share() {
    if (lock.current) return;
    lock.current = true;
    setPreparing(true);
    announce("Preparing PDF.");
    try {
      await afterSheetsClose();
      await shareScorecard(match, scorecardFileName(match, "pdf"));
    } catch (e) {
      onError(e instanceof Error ? e.message : "Couldn't share the scorecard. Try again.");
    } finally {
      lock.current = false;
      setPreparing(false);
    }
  }
  return (
    <View style={{ flexDirection: "row", alignItems: "center", gap: t.space.xs }}>
      <View style={{ flex: 1 }}>
        <Button
          variant={primary ? "primary" : "secondary"}
          icon="share"
          title={preparing ? "Preparing PDF…" : "Share scorecard"}
          accessibilityHint="Makes a PDF of the scorecard to send"
          disabled={preparing}
          onPress={() => void share()}
        />
      </View>
      {preparing && <ActivityIndicator accessibilityLabel="Preparing PDF" color={t.color.textSecondary} />}
    </View>
  );
}
