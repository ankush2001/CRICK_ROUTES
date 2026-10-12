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
