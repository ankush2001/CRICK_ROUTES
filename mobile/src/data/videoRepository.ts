import { Directory, File, Paths } from "expo-file-system";
import { excludeVideoFromBackup } from "./nativeAnalysisEngine";
/** Retain camera output before its cache entry can disappear. Originals survive failed copies. */
export async function retainRecordedVideo(uri: string): Promise<string> {
  if (!uri.startsWith("file://"))
    throw new Error("The recording did not return a local video.");
  const source = new File(uri);
  if (!source.exists || source.size <= 0)
    throw new Error("The recorded video is empty or unavailable.");
  const folder = new Directory(Paths.document, "Videos");
  folder.create({ idempotent: true, intermediates: true });
  if (source.size > Paths.availableDiskSpace)
    throw new Error(
      "Not enough free space to retain this video. Free some space and retry.",
    );
  const extension = [".mov", ".mp4", ".m4v"].includes(
    source.extension.toLowerCase(),
  )
    ? source.extension.toLowerCase()
    : ".mp4";
  const destination = new File(
    folder,
    `recording_${Date.now()}_${Math.random().toString(36).slice(2, 10)}${extension}`,
  );
  try {
    source.copy(destination);
    if (!destination.exists || destination.size !== source.size)
      throw new Error(
        "The video copy did not finish. The original recording was kept.",
      );
    await excludeVideoFromBackup(destination.uri);
    return destination.uri;
  } catch (e) {
    if (destination.exists) destination.delete();
    throw e;
  }
}
