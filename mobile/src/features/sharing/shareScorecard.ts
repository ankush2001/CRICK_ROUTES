import { printToFileAsync } from "expo-print";
import { shareAsync, isAvailableAsync } from "expo-sharing";
import { File, Paths } from "expo-file-system";
import { scorecardHTML } from "@crick-routes/core/src/scoring/scorecard";
import type { Match } from "@crick-routes/core/src/scoring/types";
import { shareableMatch } from "../../data/privacyStore";
/**
 * `fileName` (optional) is what people see in WhatsApp or Files, e.g.
 * "Aces-v-Bees-2026-10-16.pdf" (panel #5). Without it, the printed file keeps its own name.
 */
export async function shareScorecard(match: Match, fileName?: string) {
  if (!(await isAvailableAsync()))
    throw new Error("File sharing is unavailable on this device.");
  // Juniors by initials (4e). Every PDF goes through here, so callers needn't remember.
  match = await shareableMatch(match);
  const { uri } = await printToFileAsync({ html: scorecardHTML(match) });
  let file = new File(uri);
  if (fileName) {
    const named = new File(Paths.cache, fileName);
    file.moveSync(named, { overwrite: true });
    file = named;
  }
  try {
    await shareAsync(file.uri, {
      mimeType: "application/pdf",
      UTI: "com.adobe.pdf",
      dialogTitle: "Share scorecard",
    });
  } finally {
    if (file.exists) file.delete();
  }
}

/** A `name` ending in ".csv" is used as the file name as it is; anything else gets a suffix. */
export async function shareCSV(name: string, content: string) {
  if (!(await isAvailableAsync()))
    throw Error("File sharing is unavailable on this device.");
  const file = new File(
    Paths.cache,
    name.endsWith(".csv") ? name : `${name.replace(/[^A-Za-z0-9_-]/g, "_")}_${Date.now()}.csv`,
  );
  if (file.exists) file.delete();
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
