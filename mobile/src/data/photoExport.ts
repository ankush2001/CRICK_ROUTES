import { Asset, requestPermissionsAsync } from "expo-media-library";
import { File } from "expo-file-system";
import { isAvailableAsync, shareAsync } from "expo-sharing";
export async function saveVideoToPhotos(uri: string) {
  if (!uri.startsWith("file://") || !new File(uri).exists)
    throw new Error("The saved video is unavailable.");
  const access = await requestPermissionsAsync(true, ["video"]);
  if (!access.granted)
    throw new Error("Allow saving videos in Photos to keep an external copy.");
  await Asset.create(uri);
}
export async function exportVideo(uri: string) {
  if (!new File(uri).exists) throw new Error("The saved video is unavailable.");
  if (!(await isAvailableAsync()))
    throw new Error("Sharing is unavailable on this device.");
  await shareAsync(uri, {
    mimeType: "video/*",
    dialogTitle: "Export cricket video",
  });
}
