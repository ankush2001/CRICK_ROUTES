import { parseCameraFileName } from "./files";
export type CameraModel =
  | "dji.osmo-nano"
  | "dji.osmo-action"
  | "dji.camera"
  | "gopro"
  | "apple.iphone"
  | "unknown";
export const cameraNames: Record<CameraModel, string> = {
  "dji.osmo-nano": "Osmo Nano",
  "dji.osmo-action": "Osmo Action",
  "dji.camera": "DJI camera",
  gopro: "GoPro",
  "apple.iphone": "iPhone",
  unknown: "Camera",
};
export const isDJI = (model: CameraModel) => model.startsWith("dji.");
export const isActionCamera = (model: CameraModel) =>
  isDJI(model) || model === "gopro";
export interface ClipFacts {
  fileName?: string;
  make?: string;
  model?: string;
  software?: string;
  otherMetadata: string[];
  fileFPS: number;
  hasAudio: boolean;
  hasTimedMetadataTrack: boolean;
  width: number;
  height: number;
  durationSeconds: number;
  captureFPSHint?: number;
}
export const metadataText = (f: ClipFacts) =>
  [f.make, f.model, f.software, ...f.otherMetadata]
    .filter(Boolean)
    .join(" | ")
    .toLowerCase();
export function recognizeCamera(f: ClipFacts) {
  const parsed = f.fileName ? parseCameraFileName(f.fileName) : null,
    text = metadataText(f),
    squashed = text.replaceAll(" ", "");
  let model: CameraModel = "unknown";
  if (squashed.includes("osmonano")) model = "dji.osmo-nano";
  else if (squashed.includes("osmoaction")) model = "dji.osmo-action";
  else if (text.includes("gopro")) model = "gopro";
  else if (
    f.make?.toLowerCase().includes("apple") ||
    f.model?.toLowerCase().includes("iphone")
  )
    model = "apple.iphone";
  else if (text.includes("dji")) model = "dji.camera";
  return model !== "unknown"
    ? { model, evidence: "metadata" as const, fileName: parsed }
    : parsed
      ? {
          model:
            parsed.brand === "dji"
              ? ("dji.camera" as const)
              : ("gopro" as const),
          evidence: "fileName" as const,
          fileName: parsed,
        }
      : {
          model: "unknown" as const,
          evidence: "none" as const,
          fileName: null,
        };
}
export type SlowMotionAnswer = "1x" | "4x" | "8x" | "unsure";
export type RateSource = "file" | "metadata" | "userAnswer" | "remembered";
export type RateDecision =
  | { kind: "ask"; fileFPS: number }
  | { kind: "known"; fileFPS: number; factor: number; source: RateSource };
export function resolveCaptureRate(
  f: ClipFacts,
  camera: CameraModel,
  remembered?: SlowMotionAnswer,
): RateDecision {
  const fps = f.fileFPS;
  if (!Number.isFinite(fps) || fps <= 0)
    throw new Error("File frame rate is unavailable.");
  if (
    f.captureFPSHint &&
    Number.isFinite(f.captureFPSHint) &&
    f.captureFPSHint > fps * 1.5
  ) {
    let factor = f.captureFPSHint / fps;
    for (const n of [4, 8]) if (Math.abs(factor - n) / n < 0.1) factor = n;
    return { kind: "known", fileFPS: fps, factor, source: "metadata" };
  }
  if (
    !isDJI(camera) ||
    ![24, 25, 30].some((v) => Math.abs(fps - v) < 0.6) ||
    f.hasAudio
  )
    return { kind: "known", fileFPS: fps, factor: 1, source: "file" };
  if (remembered && remembered !== "unsure")
    return {
      kind: "known",
      fileFPS: fps,
      factor: Number.parseInt(remembered, 10),
      source: "remembered",
    };
  return { kind: "ask", fileFPS: fps };
}
export function fpsHint(texts: readonly string[]): number | undefined {
  for (const text of texts) {
    const m = /\b(\d{3})(?:\.\d+)?\s?fps\b/i.exec(text);
    if (m && +m[1] >= 100 && +m[1] <= 1000) return +m[1];
  }
  return undefined;
}
export function rememberAnswer(
  answers: Partial<Record<CameraModel, SlowMotionAnswer>>,
  camera: CameraModel,
  answer: SlowMotionAnswer,
) {
  return answer === "unsure" || camera === "unknown"
    ? { ...answers }
    : { ...answers, [camera]: answer };
}
export type LensMode = "STANDARD" | "WIDE" | "UNKNOWN";
export interface CapturedClipInfo {
  source: "phone" | "imported-file" | "osmo-nano-import";
  camera: CameraModel;
  fileName?: string;
  captureRate: { fileFPS: number; factor: number };
  rateSource: RateSource;
  lensMode: LensMode;
}
export function contractCapture(c: CapturedClipInfo) {
  return {
    source: c.source === "phone" ? ("PHONE" as const) : ("IMPORT" as const),
    ...(c.camera === "unknown" ? {} : { cameraModel: cameraNames[c.camera] }),
    recordedFps: c.captureRate.fileFPS * c.captureRate.factor,
    fileFps: c.captureRate.fileFPS,
    lensMode: c.lensMode,
  };
}
export function captureSummary(c: CapturedClipInfo) {
  return `${c.camera === "unknown" ? (c.source === "phone" ? "This phone" : "Imported video") : cameraNames[c.camera]} · ${c.captureRate.factor > 1 ? `Slow motion ${c.captureRate.factor}× → ` : ""}${Math.round(c.captureRate.fileFPS * c.captureRate.factor)} fps`;
}
export function sourceCapabilities(source: CapturedClipInfo["source"]) {
  return source === "phone"
    ? (["control", "livePreview"] as const)
    : (["importOnly"] as const);
}
