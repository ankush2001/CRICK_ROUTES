import { printToFileAsync } from "expo-print";
import { shareAsync, isAvailableAsync } from "expo-sharing";
import { File, Paths } from "expo-file-system";
import { scorecardHTML } from "@crick-routes/core/src/scoring/scorecard";
import type { Match } from "@crick-routes/core/src/scoring/types";
import { shareableMatch } from "../../data/privacyStore";
export async function shareScorecard(match: Match) {
  if (!(await isAvailableAsync()))
    throw new Error("File sharing is unavailable on this device.");
  // Juniors by initials (4e). Every PDF goes through here, so callers needn't remember.
  match = await shareableMatch(match);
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

export async function shareCSV(name: string, content: string) {
  if (!(await isAvailableAsync()))
    throw Error("File sharing is unavailable on this device.");
  const file = new File(
    Paths.cache,
    `${name.replace(/[^A-Za-z0-9_-]/g, "_")}_${Date.now()}.csv`,
  );
  file.write("\uFEFF" + content);
  try {
    await shareAsync(file.uri, {
      mimeType: "text/csv",
      UTI: "public.comma-separated-values-text",
    });
  } finally {
    if (file.exists) file.delete();
  }
}
