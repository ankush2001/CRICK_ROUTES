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
    saveVideoSourceInfo(destination.uri, {
      source: "phone",
      fileName: source.name,
    });
    return destination.uri;
  } catch (e) {
    if (destination.exists) destination.delete();
    throw e;
  }
}

export interface VideoSourceInfo {
  source: "phone" | "imported-file";
  fileName?: string;
}
export function saveVideoSourceInfo(uri: string, value: VideoSourceInfo) {
  new File(uri + ".source.json").write(JSON.stringify(value));
}
export async function readVideoSourceInfo(
  uri: string,
): Promise<VideoSourceInfo | null> {
  const file = new File(uri + ".source.json");
  if (!file.exists) return null;
  if (file.size > 4096) throw new Error("Invalid video source metadata.");
  const value = JSON.parse(await file.text());
  if (!["phone", "imported-file"].includes(value.source))
    throw new Error("Invalid video source.");
  return value;
}
export function deleteVideoSourceInfo(uri: string) {
  const file = new File(uri + ".source.json");
  if (file.exists) file.delete();
  const live = new File(uri + ".live.json");
  if (live.exists) live.delete();
}

export async function readLiveVideoInfo(
  uri: string,
): Promise<{
  calibrationSegments: NonNullable<
    import("./analysisEngine").AnalysisRequest["calibrationSegments"]
  >;
} | null> {
  const file = new File(uri + ".live.json");
  if (!file.exists) return null;
  if (file.size > 25 * 1024 * 1024)
    throw Error("Live recording metadata is too large.");
  const data = JSON.parse(await file.text());
  if (
    !Array.isArray(data.calibrationSegments) ||
    data.calibrationSegments.length > 10000 ||
    data.calibrationSegments.some(
      (s: { start: number }) => !Number.isFinite(s.start) || s.start < 0,
    )
  )
    throw Error("Invalid live calibration history.");
  return data;
}
