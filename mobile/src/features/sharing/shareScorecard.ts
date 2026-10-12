import { printToFileAsync } from "expo-print";
import { shareAsync, isAvailableAsync } from "expo-sharing";
import { File } from "expo-file-system";
import { scorecardHTML } from "@crick-routes/core/src/scoring/scorecard";
import type { Match } from "@crick-routes/core/src/scoring/types";
export async function shareScorecard(match: Match) {
  if (!(await isAvailableAsync()))
    throw new Error("File sharing is unavailable on this device.");
  const { uri } = await printToFileAsync({ html: scorecardHTML(match) });
  try {
    await shareAsync(uri, {
      mimeType: "application/pdf",
      UTI: "com.adobe.pdf",
      dialogTitle: "Share scorecard",
    });
  } finally {
    const file = new File(uri);
    if (file.exists) file.delete();
  }
}
