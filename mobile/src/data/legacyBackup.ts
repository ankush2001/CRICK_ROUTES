import * as Picker from "expo-document-picker";
import { File } from "expo-file-system";
import { readNativeLegacyBackup } from "./nativeAnalysisEngine";
import { decodeLegacyBackupEnvelope } from "./legacyBackupFormat";
/** Reads a picker cache copy; the original user-selected backup is never changed. */
export async function pickBackup(): Promise<unknown | null> {
  const choice = await Picker.getDocumentAsync({
    type: "*/*",
    copyToCacheDirectory: true,
  });
  if (choice.canceled) return null;
  const file = new File(choice.assets[0].uri);
  try {
    if (file.size > 25 * 1024 * 1024)
      throw new Error("Choose a backup under 25 MB.");
    const data = await file.bytes();
    const binary =
      data.length >= 4 &&
      data[0] === 67 &&
      data[1] === 82 &&
      data[2] === 66 &&
      data[3] === 75;
    if (binary)
      return decodeLegacyBackupEnvelope(await readNativeLegacyBackup(file.uri));
    if (choice.assets[0].name.toLowerCase().endsWith(".crbackup"))
      throw new Error(
        "This binary backup has a damaged CRBK header. The original file was kept.",
      );
    return JSON.parse(await file.text());
  } finally {
    if (file.exists) file.delete();
  }
}
