import type { AnalysisResult } from "@crick-routes/core/src/analysis";
export type SlowMotionAnswer = "1x" | "4x" | "8x" | "unsure";
export function resolveCaptureRate(facts: {
  fileFPS: number;
  hasAudio: boolean;
  isDJI: boolean;
  captureFPSHint?: number;
  remembered?: SlowMotionAnswer;
}):
  | { kind: "ask"; fileFPS: number }
  | {
      kind: "known";
      fileFPS: number;
      factor: number;
      source: "file" | "metadata" | "remembered";
    } {
  const { fileFPS: fps } = facts;
  if (!Number.isFinite(fps) || fps <= 0)
    throw new Error("The file frame rate is unavailable.");
  if (
    facts.captureFPSHint &&
    Number.isFinite(facts.captureFPSHint) &&
    facts.captureFPSHint > fps * 1.5
  ) {
    let factor = facts.captureFPSHint / fps;
    for (const f of [4, 8]) if (Math.abs(factor - f) / f < 0.1) factor = f;
    return { kind: "known", fileFPS: fps, factor, source: "metadata" };
  }
  if (
    !facts.isDJI ||
    ![24, 25, 30].some((f) => Math.abs(fps - f) < 0.6) ||
    facts.hasAudio
  )
    return { kind: "known", fileFPS: fps, factor: 1, source: "file" };
  if (facts.remembered && facts.remembered !== "unsure")
    return {
      kind: "known",
      fileFPS: fps,
      factor: Number.parseInt(facts.remembered, 10),
      source: "remembered",
    };
  return { kind: "ask", fileFPS: fps };
}
function validTiming(t: number, factor: number) {
  if (
    !Number.isFinite(t) ||
    t < 0 ||
    !Number.isFinite(factor) ||
    factor < 1 ||
    factor > 16
  )
    throw new Error("Invalid video timing or slow-motion factor.");
}
export function realSeconds(fileTime: number, factor: number) {
  validTiming(fileTime, factor);
  return fileTime / factor;
}
export function fileSeconds(realTime: number, factor: number) {
  validTiming(realTime, factor);
  return realTime * factor;
}
export const tapLabels = [
  "Near middle stump base",
  "Near popping crease left end",
  "Near popping crease right end",
  "Far middle stump base",
  "Far popping crease left end",
  "Far popping crease right end",
] as const;
export function fitVideoPoint(
  x: number,
  y: number,
  viewWidth: number,
  viewHeight: number,
  videoWidth: number,
  videoHeight: number,
): [number, number] | null {
  if (
    ![viewWidth, viewHeight, videoWidth, videoHeight].every(
      (v) => Number.isFinite(v) && v > 0,
    )
  )
    return null;
  const scale = Math.min(viewWidth / videoWidth, viewHeight / videoHeight),
    w = videoWidth * scale,
    h = videoHeight * scale,
    u = (x - (viewWidth - w) / 2) / w,
    v = (y - (viewHeight - h) / 2) / h;
  return Number.isFinite(u) &&
    Number.isFinite(v) &&
    u >= 0 &&
    u <= 1 &&
    v >= 0 &&
    v <= 1
    ? [u, v]
    : null;
}
export function calibrationFromTaps(
  points: readonly (readonly [number, number])[],
  hand: "RIGHT" | "LEFT" | "UNKNOWN",
): NonNullable<AnalysisResult["input"]["calibration"]> {
  if (
    points.length !== 6 ||
    points.some((p) => p.some((v) => !Number.isFinite(v) || v < 0 || v > 1))
  )
    throw new Error("Tap all six pitch points inside the video frame.");
  if (points[3][1] >= points[0][1])
    throw new Error(
      "The far stumps must be above the near stumps in this view.",
    );
  if (points[1][0] >= points[2][0] || points[4][0] >= points[5][0])
    throw new Error("Check the left and right crease ends.");
  const left = hand !== "LEFT";
  return {
    method: "TAP_STUMPS_BOTH_ENDS",
    imagePoints: [
      [...points[3]],
      [...points[0]],
      [...points[left ? 4 : 5]],
      [...points[left ? 5 : 4]],
    ],
    extraImagePoints: [[...points[left ? 1 : 2]], [...points[left ? 2 : 1]]],
    homography: [1, 0, 0, 0, 1, 0, 0, 0, 1],
  };
}

/**
 * The simpler "Mark the pitch" order (analysis rescue B): both stump bases first, then the ends
 * of each popping crease. Six points, because the engine needs them: two stump bases alone
 * can't fit a camera (four equations, seven unknowns, and the two points sit on one line), and
 * four points fit exactly with nothing left over to catch a bad tap: with 3 px of tap error the
 * length was off by a median 0.9–1.9 m in our synthetic check, against 0.13–0.64 m with six
 * (analysisSetupModel.test.ts).
 */
export const pitchPointSteps = [
  { label: "Tap the bottom of the far stumps", short: "Far stumps, bottom" },
  { label: "Tap the bottom of the near stumps", short: "Near stumps, bottom" },
  { label: "Tap the left end of the far crease line", short: "Far crease, left end" },
  { label: "Tap the right end of the far crease line", short: "Far crease, right end" },
  { label: "Tap the left end of the near crease line", short: "Near crease, left end" },
  { label: "Tap the right end of the near crease line", short: "Near crease, right end" },
] as const;
/** Points in `pitchPointSteps` order → the engine's `tapLabels` order. */
export function tapsFromPitchPoints<T>(points: readonly T[]): T[] {
  if (points.length !== 6) throw new Error("Mark all six pitch points.");
  const [farBase, nearBase, farLeft, farRight, nearLeft, nearRight] = points as [T, T, T, T, T, T];
  return [nearBase, nearLeft, nearRight, farBase, farLeft, farRight];
}
