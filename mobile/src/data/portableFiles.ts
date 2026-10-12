import {isOwnedVideo} from "./videoOwnership";
import {saveVideoSourceInfo,deleteVideoSourceInfo} from "./videoRepository";
import * as Picker from "expo-document-picker";
import { Directory, File, Paths } from "expo-file-system";
import * as Sharing from "expo-sharing";
import { excludeVideoFromBackup } from "./nativeAnalysisEngine";
export async function pickJSON(): Promise<unknown | null> {
  const result = await Picker.getDocumentAsync({
    type: ["application/json", "text/plain", "application/octet-stream"],
    copyToCacheDirectory: true,
  });
  if (result.canceled) return null;
  const file = new File(result.assets[0].uri);
  try {
    if (file.size > 25 * 1024 * 1024)
      throw new Error("This JSON file is too large (maximum 25 MB).");
    return JSON.parse(await file.text());
  } finally {
    if (file.exists) file.delete();
  }
}
export async function shareJSON(name: string, value: unknown) {
  if (!(await Sharing.isAvailableAsync()))
    throw new Error("File sharing is unavailable on this device.");
  const file = new File(
    Paths.cache,
    `${name.replace(/[^A-Za-z0-9_-]/g, "_")}_${Date.now()}.json`,
  );
  file.write(JSON.stringify(value, null, 2));
  try {
    await Sharing.shareAsync(file.uri, {
      mimeType: "application/json",
      UTI: "public.json",
    });
  } finally {
    if (file.exists) file.delete();
  }
}
export async function pickVideo(): Promise<string | null> {
  const result = await Picker.getDocumentAsync({
    type: "video/*",
    copyToCacheDirectory: true,
  });
  if (result.canceled) return null;
  const source = new File(result.assets[0].uri);
  const folder = new Directory(Paths.document, "Videos");
  folder.create({ idempotent: true, intermediates: true });
  const extension = source.extension.toLowerCase();
  if (![".mp4", ".mov", ".m4v", ".webm"].includes(extension))
    throw new Error("Choose an MP4, MOV, M4V or WebM video.");
  const dest = new File(
    folder,
    `video_${Date.now()}_${Math.random().toString(36).slice(2, 8)}${extension}`,
  );
  try {
    if (source.size > Paths.availableDiskSpace)
      throw new Error("Not enough free space to keep this video.");
    source.copy(dest);
    await excludeVideoFromBackup(dest.uri);
    saveVideoSourceInfo(dest.uri,{source:"imported-file",fileName:result.assets[0].name});
    return dest.uri;
  } catch (e) {
    if (dest.exists) dest.delete();
    throw e;
  } finally {
    if (source.exists) source.delete();
  }
}
export function deleteOwnedVideo(uri: string) {
  const root = new Directory(Paths.document, "Videos").uri;
  if (!isOwnedVideo(uri,root))
    throw new Error("The video is outside this app’s video folder.");
  const file = new File(uri);
  if (file.exists) file.delete();
  deleteVideoSourceInfo(uri);
}
