import {
  isActionCamera,
  isDJI,
  metadataText,
  type ClipFacts,
  type CameraModel,
  type LensMode,
} from "./capture";
export function classifyLens(f: ClipFacts, camera: CameraModel): LensMode {
  if (!isActionCamera(camera))
    return camera === "apple.iphone" ? "STANDARD" : "UNKNOWN";
  const text = metadataText(f);
  if (
    [
      "fisheye",
      "superview",
      "hyperview",
      "ultra wide",
      "ultrawide",
      "fov: wide",
      "fov=wide",
      "wide fov",
    ].some((w) => text.includes(w))
  )
    return "WIDE";
  if (
    ["dewarp", "linear", "standard fov", "fov: standard", "fov=standard"].some(
      (w) => text.includes(w),
    )
  )
    return "STANDARD";
  return isDJI(camera) && f.hasTimedMetadataTrack ? "WIDE" : "UNKNOWN";
}
export interface LensProfile {
  id: string;
  status: "identity" | "validated" | "unvalidated";
  referenceWidth: number;
  referenceHeight: number;
  fx: number;
  fy: number;
  cx: number;
  cy: number;
  k1: number;
  k2: number;
  k3: number;
  p1: number;
  p2: number;
}
const identity: LensProfile = {
  id: "identity",
  status: "identity",
  referenceWidth: 1920,
  referenceHeight: 1080,
  fx: 1920,
  fy: 1920,
  cx: 960,
  cy: 540,
  k1: 0,
  k2: 0,
  k3: 0,
  p1: 0,
  p2: 0,
};
export function lensProfile(camera: CameraModel, lens: LensMode): LensProfile {
  return camera === "dji.osmo-nano" && lens === "WIDE"
    ? {
        ...identity,
        id: "dji.osmo-nano.1080p-16x9.wide",
        status: "unvalidated",
      }
    : { ...identity };
}
export const allowsGeometry = (camera: CameraModel, lens: LensMode) =>
  !(isActionCamera(camera) && lens === "WIDE");
export function lensNote(camera: CameraModel, lens: LensMode): string | null {
  if (!isActionCamera(camera) || lens === "STANDARD") return null;
  return lens === "WIDE"
    ? "Wide view bends the pitch near the edges. Length and speed are unavailable until a lens profile is measured and checked. Record in Standard (Dewarp) next time."
    : "The field of view is unknown. Confirm Standard (Dewarp) or Wide before interpreting pitch measurements.";
}
export interface ImagePoint {
  x: number;
  y: number;
}
function check(p: LensProfile) {
  if (
    ![p.referenceWidth, p.referenceHeight, p.fx, p.fy].every(
      (x) => Number.isFinite(x) && x > 0,
    ) ||
    ![p.cx, p.cy, p.k1, p.k2, p.k3, p.p1, p.p2].every(Number.isFinite)
  )
    throw new Error("Invalid camera lens model.");
}
export function distort(point: ImagePoint, p: LensProfile): ImagePoint {
  check(p);
  const x = (point.x * p.referenceWidth - p.cx) / p.fx,
    y = (point.y * p.referenceHeight - p.cy) / p.fy,
    r = x * x + y * y,
    radial = 1 + p.k1 * r + p.k2 * r * r + p.k3 * r * r * r;
  return {
    x:
      (p.fx * (x * radial + 2 * p.p1 * x * y + p.p2 * (r + 2 * x * x)) + p.cx) /
      p.referenceWidth,
    y:
      (p.fy * (y * radial + p.p1 * (r + 2 * y * y) + 2 * p.p2 * x * y) + p.cy) /
      p.referenceHeight,
  };
}
export function undistort(point: ImagePoint, p: LensProfile): ImagePoint {
  check(p);
  const xd = (point.x * p.referenceWidth - p.cx) / p.fx,
    yd = (point.y * p.referenceHeight - p.cy) / p.fy;
  let x = xd,
    y = yd;
  for (let i = 0; i < 20; i++) {
    const r = x * x + y * y,
      radial = 1 + p.k1 * r + p.k2 * r * r + p.k3 * r * r * r;
    if (radial <= 1e-6) break;
    const dx = 2 * p.p1 * x * y + p.p2 * (r + 2 * x * x),
      dy = p.p1 * (r + 2 * y * y) + 2 * p.p2 * x * y;
    x = (xd - dx) / radial;
    y = (yd - dy) / radial;
  }
  return {
    x: (p.fx * x + p.cx) / p.referenceWidth,
    y: (p.fy * y + p.cy) / p.referenceHeight,
  };
}
