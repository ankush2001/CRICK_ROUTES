import { requireOptionalNativeModule } from "expo";
import { Platform } from "react-native";
import {
  createAnalysisEngine,
  type NativeAnalysisModule,
} from "./analysisEngine";
const native = requireOptionalNativeModule<NativeAnalysisModule>("CrAnalysis");
export const analysisEngine = createAnalysisEngine(native);
export async function excludeVideoFromBackup(uri: string): Promise<void> {
  if (Platform.OS !== "ios") return; // Android disables app backup in native configuration.
  if (!native?.excludeVideoFromBackup)
    throw new Error(
      "Saving private video requires a Crick Routes development build with the analysis module.",
    );
  await native.excludeVideoFromBackup(uri);
}

export async function readNativeLegacyBackup(uri: string): Promise<string> {
  if (!native?.readLegacyBackup)
    throw new Error(
      "Opening .crbackup files requires a Crick Routes development build with the native backup importer. The original file is unchanged.",
    );
  return native.readLegacyBackup(uri);
}

export async function exportDeliveryVideo(
  uri: string,
  segments: readonly { start: number; end: number }[],
  signal?: AbortSignal,
): Promise<{ uri: string; durationSeconds: number; fileSizeBytes: number }> {
  if (!native?.exportVideo || !native.cancelExport)
    throw Error("Video export needs the latest native development build.");
  if (!uri.startsWith("file://") || !segments.length)
    throw Error("Choose a saved video with delivery windows.");
  if (signal?.aborted) throw Error("Video export cancelled.");
  const id = "export_" + Date.now() + "_" + Math.random().toString(36).slice(2),
    cancel = () => {
      void native.cancelExport!(id).catch(() => {});
    };
  signal?.addEventListener("abort", cancel, { once: true });
  try {
    const result = JSON.parse(
      await native.exportVideo(id, uri, JSON.stringify(segments)),
    );
    if (
      typeof result.uri !== "string" ||
      !result.uri.startsWith("file://") ||
      result.uri === uri ||
      !Number.isFinite(result.durationSeconds) ||
      result.durationSeconds <= 0 ||
      !Number.isFinite(result.fileSizeBytes) ||
      result.fileSizeBytes <= 0
    )
      throw Error("The native export result is invalid.");
    return result;
  } finally {
    signal?.removeEventListener("abort", cancel);
  }
}
