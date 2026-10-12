import { parseCameraFileName } from "./files";
import { cameraNames, isDJI, type CameraModel } from "./capture";
export interface CameraClipCandidate {
  id: string;
  fileName: string;
  createdAt: string;
  durationSeconds: number;
  bytes?: number;
}
function candidateCamera(c: CameraClipCandidate): CameraModel {
  const f = parseCameraFileName(c.fileName);
  return f?.kind === "video"
    ? f.brand === "dji"
      ? "dji.camera"
      : "gopro"
    : "unknown";
}
export function importCard(
  candidates: readonly CameraClipCandidate[],
  lastCheck: string | null,
  optedIn: boolean,
  access: "granted" | "denied" | "notAsked",
  djiModel: CameraModel = "dji.camera",
) {
  if (
    !optedIn ||
    access !== "granted" ||
    !lastCheck ||
    !Number.isFinite(Date.parse(lastCheck))
  )
    return null;
  const fresh = candidates
    .filter(
      (c) =>
        Date.parse(c.createdAt) > Date.parse(lastCheck) &&
        candidateCamera(c) !== "unknown",
    )
    .sort((a, b) => Date.parse(b.createdAt) - Date.parse(a.createdAt));
  const newest = fresh[0];
  if (!newest) return null;
  const source = candidateCamera(newest),
    camera = source === "dji.camera" && isDJI(djiModel) ? djiModel : source,
    clips = fresh.filter((c) => candidateCamera(c) === source);
  return {
    camera,
    clips,
    newest,
    title:
      clips.length === 1
        ? `New ${cameraNames[camera]} clip — analyse?`
        : `${clips.length} new ${cameraNames[camera]} clips — analyse the latest?`,
    totalBytes: clips.every((c) => c.bytes != null)
      ? clips.reduce((n, c) => n + c.bytes!, 0)
      : null,
    lastCheck: clips[0].createdAt,
  };
}
export function initialLastCheck(enabledAt: Date) {
  const d = new Date(enabledAt);
  d.setHours(0, 0, 0, 0);
  return d.toISOString();
}
