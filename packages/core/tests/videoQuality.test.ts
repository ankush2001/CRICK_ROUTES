import { it, expect } from "vitest";
import {
  checkVideo,
  captureProfile,
  type VideoMetadata,
} from "../src/videoQuality";
const good: VideoMetadata = {
  durationSeconds: 20,
  width: 1280,
  height: 720,
  fps: 24,
  fileSizeBytes: 1000,
  hasVideoTrack: true,
};
it("matches duration and FPS boundaries", () => {
  expect(checkVideo(good).canAnalyse).toBe(true);
  for (const change of [
    { durationSeconds: 19.99 },
    { durationSeconds: 5400.01 },
    { fps: 23.99 },
    { hasVideoTrack: false },
  ])
    expect(checkVideo({ ...good, ...change }).canAnalyse).toBe(false);
  expect(checkVideo({ ...good, durationSeconds: 5400 }).canAnalyse).toBe(true);
});
it("blocks corrupt numeric metadata", () => {
  for (const n of [NaN, Infinity, -1])
    expect(checkVideo({ ...good, fps: n }).canAnalyse).toBe(false);
});
it("does not promise precise analysis from high FPS alone", () => {
  expect(
    checkVideo({ ...good, fps: 120 }).issues.find((i) => i.code === "highFPS")
      ?.message,
  ).toContain("calibration");
});
it("handheld high FPS stays handheld", () => {
  expect(captureProfile({ ...good, fps: 120 }, false)).toBe("HANDHELD");
  expect(captureProfile({ ...good, fps: 120 }, true)).toBe("HIGH_FPS");
});
