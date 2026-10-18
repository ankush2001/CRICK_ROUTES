import { File, Paths } from "expo-file-system";
import type { SetupAnswers } from "./analysisSetupModel";

/**
 * The last answers on the "Analyse this video" card, kept on this phone only so the next video
 * starts where the last one left off. Holds no names. Reading never throws: a missing or broken
 * file just means first-time answers.
 */
const fileName = "analysis-setup.json";

export function readSetupMemory(): unknown {
  try {
    const file = new File(Paths.document, fileName);
    return file.exists ? JSON.parse(file.textSync()) : null;
  } catch {
    return null;
  }
}

export function writeSetupMemory(answers: SetupAnswers) {
  try {
    const file = new File(Paths.document, fileName);
    if (!file.exists) file.create();
    file.write(JSON.stringify(answers));
  } catch {
    // Remembering is a convenience; analysis goes ahead without it.
  }
}
