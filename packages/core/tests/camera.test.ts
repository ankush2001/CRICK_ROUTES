import { describe, it, expect } from "vitest";
import {
  parseCameraFileName,
  groupRecordings,
  recognizeCamera,
  resolveCaptureRate,
  classifyLens,
  lensProfile,
  distort,
  undistort,
  planDeliveryCuts,
  importCard,
  rememberAnswer,
  contractCapture,
  type ClipFacts,
} from "../src/camera";
const facts: ClipFacts = {
  fileFPS: 30,
  hasAudio: false,
  hasTimedMetadataTrack: false,
  width: 1920,
  height: 1080,
  durationSeconds: 120,
  otherMetadata: [],
};
describe("Camera Link portable parity", () => {
  it("parses DJI timestamps and rejects impossible dates", () => {
    expect(
      parseCameraFileName("/media/DJI_20250731171839_0066_D.MP4"),
    ).toMatchObject({
      brand: "dji",
      kind: "video",
      number: 66,
      recordingKey: "dji-20250731171839-0066",
    });
    expect(parseCameraFileName("DJI_20260230171839_0066_D.MP4")).toBeNull();
  });
  it("groups GoPro chapters with their proxy in playback order", () => {
    expect(
      groupRecordings([
        "GX020078.MP4",
        "GX010078.MP4",
        "GL010078.LRV",
        "IMG_1.MOV",
      ]),
    ).toEqual([
      {
        key: "gopro-78",
        videos: ["GX010078.MP4", "GX020078.MP4"],
        proxies: ["GL010078.LRV"],
      },
    ]);
  });
  it("rejects invalid GoPro chapter and non-media names", () => {
    expect(parseCameraFileName("GX000078.MP4")).toBeNull();
    expect(parseCameraFileName("GX010000.MP4")).toBeNull();
    expect(parseCameraFileName("GX010078.exe")).toBeNull();
  });
  it("prefers model metadata over brand filenames", () => {
    expect(
      recognizeCamera({
        ...facts,
        fileName: "DJI_0001.MP4",
        model: "Osmo Nano",
      }),
    ).toMatchObject({ model: "dji.osmo-nano", evidence: "metadata" });
    expect(recognizeCamera({ ...facts, fileName: "DJI_0001.MP4" }).model).toBe(
      "dji.camera",
    );
    expect(recognizeCamera(facts).model).toBe("unknown");
  });
  it("asks for silent conformed DJI slow motion and respects sound", () => {
    expect(resolveCaptureRate(facts, "dji.osmo-nano").kind).toBe("ask");
    expect(
      resolveCaptureRate({ ...facts, hasAudio: true }, "dji.osmo-nano"),
    ).toMatchObject({ kind: "known", factor: 1, source: "file" });
  });
  it("metadata capture rate wins and uncertain answers are never remembered", () => {
    expect(
      resolveCaptureRate(
        { ...facts, fileFPS: 29.97, captureFPSHint: 240 },
        "dji.osmo-nano",
        "4x",
      ),
    ).toMatchObject({ kind: "known", factor: 8, source: "metadata" });
    expect(rememberAnswer({}, "dji.osmo-nano", "unsure")).toEqual({});
    expect(rememberAnswer({}, "unknown", "8x")).toEqual({});
  });
  it("classifies wide modes conservatively without inventing lens coefficients", () => {
    expect(
      classifyLens({ ...facts, otherMetadata: ["FOV: wide"] }, "gopro"),
    ).toBe("WIDE");
    expect(
      classifyLens({ ...facts, hasTimedMetadataTrack: true }, "dji.osmo-nano"),
    ).toBe("WIDE");
    expect(classifyLens(facts, "dji.osmo-nano")).toBe("UNKNOWN");
    expect(lensProfile("dji.osmo-nano", "WIDE").status).toBe("unvalidated");
  });
  it("round-trips a measured Brown-Conrady model accurately", () => {
    const model = {
      ...lensProfile("apple.iphone", "STANDARD"),
      status: "validated" as const,
      k1: -0.15,
      k2: 0.02,
      p1: 0.001,
      p2: -0.002,
    };
    const point = { x: 0.12, y: 0.24 };
    const result = undistort(distort(point, model), model);
    expect(result.x).toBeCloseTo(point.x, 7);
    expect(result.y).toBeCloseTo(point.y, 7);
  });
  it("pads slow-motion release in real time but exports file timestamps", () => {
    const plan = planDeliveryCuts(
      [{ id: "d001", timing: { start: 60, release: 80, end: 110 } }],
      1000,
      8,
    );
    expect(plan.segments).toEqual([
      { start: 72, end: 96, deliveryIDs: ["d001"] },
    ]);
  });
  it("joins overlapping cuts and preserves pose-only windows", () => {
    const plan = planDeliveryCuts(
      [
        { id: "d2", timing: { start: 2.5, release: 3, end: 5 } },
        { id: "d1", timing: { start: 0, release: 0.4, end: 2 } },
        { id: "d3", timing: { start: 20, end: 24.5 } },
      ],
      60,
    );
    expect(plan.segments).toEqual([
      { start: 0, end: 5, deliveryIDs: ["d1", "d2"] },
      { start: 20, end: 24.5, deliveryIDs: ["d3"] },
    ]);
  });
  it("does not scan or suggest personal photos without opt-in permission", () => {
    const candidates = [
      {
        id: "1",
        fileName: "DJI_0001.MP4",
        createdAt: "2026-10-12T09:00:00Z",
        durationSeconds: 60,
        bytes: 100,
      },
    ];
    expect(
      importCard(candidates, "2026-10-12T08:00:00Z", false, "granted"),
    ).toBeNull();
    expect(
      importCard(candidates, "2026-10-12T08:00:00Z", true, "denied"),
    ).toBeNull();
    expect(importCard(candidates, null, true, "granted")).toBeNull();
    expect(
      importCard(candidates, "2026-10-12T08:00:00Z", true, "granted")?.camera,
    ).toBe("dji.camera");
  });
  it("preserves capture provenance for source contract fields", () => {
    expect(
      contractCapture({
        source: "imported-file",
        camera: "dji.osmo-nano",
        captureRate: { fileFPS: 30, factor: 8 },
        rateSource: "userAnswer",
        lensMode: "STANDARD",
      }),
    ).toEqual({
      source: "IMPORT",
      cameraModel: "Osmo Nano",
      recordedFps: 240,
      fileFps: 30,
      lensMode: "STANDARD",
    });
  });
});
