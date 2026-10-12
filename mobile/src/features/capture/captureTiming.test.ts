import { describe, it, expect } from "vitest";
import {
  resolveCaptureRate,
  realSeconds,
  fileSeconds,
  calibrationFromTaps,
  fitVideoPoint,
} from "./captureTiming";
describe("camera timing and calibration", () => {
  it("asks about silent low-rate DJI files instead of assuming 240 FPS", () => {
    expect(
      resolveCaptureRate({ fileFPS: 29.97, hasAudio: false, isDJI: true }),
    ).toEqual({ kind: "ask", fileFPS: 29.97 });
  });
  it("prefers capture metadata and snaps 29.97 to 240 slow motion", () => {
    expect(
      resolveCaptureRate({
        fileFPS: 29.97,
        hasAudio: false,
        isDJI: true,
        captureFPSHint: 240,
      }),
    ).toEqual({ kind: "known", fileFPS: 29.97, factor: 8, source: "metadata" });
  });
  it("keeps actual timestamps when converting slow motion", () => {
    expect(realSeconds(4, 8)).toBe(0.5);
    expect(fileSeconds(0.5, 8)).toBe(4);
  });
  it("does not remember uncertain answers", () => {
    expect(
      resolveCaptureRate({
        fileFPS: 30,
        hasAudio: false,
        isDJI: true,
        remembered: "unsure",
      }).kind,
    ).toBe("ask");
    expect(
      resolveCaptureRate({ fileFPS: 30, hasAudio: true, isDJI: true }).kind,
    ).toBe("known");
  });
  it("rejects invalid factors", () => {
    expect(() => realSeconds(3, 0)).toThrow();
    expect(() => fileSeconds(3, Infinity)).toThrow();
  });
  it("maps touches only inside the upright video excluding letterbox", () => {
    expect(fitVideoPoint(50, 5, 100, 100, 1920, 1080)).toBeNull();
    expect(fitVideoPoint(50, 50, 100, 100, 1920, 1080)).toEqual([0.5, 0.5]);
  });
  it("maps crease off/leg ends according to handedness", () => {
    const points: [
      [number, number],
      [number, number],
      [number, number],
      [number, number],
      [number, number],
      [number, number],
    ] = [
      [0.5, 0.9],
      [0.1, 0.8],
      [0.9, 0.8],
      [0.5, 0.1],
      [0.4, 0.2],
      [0.6, 0.2],
    ];
    expect(calibrationFromTaps(points, "RIGHT").extraImagePoints).toEqual([
      points[1],
      points[2],
    ]);
    expect(calibrationFromTaps(points, "LEFT").extraImagePoints).toEqual([
      points[2],
      points[1],
    ]);
    expect(() => calibrationFromTaps(points.slice(0, 4), "RIGHT")).toThrow();
  });
});
