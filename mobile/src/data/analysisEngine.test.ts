import { describe, it, expect, vi } from "vitest";
import {
  createAnalysisEngine,
  type NativeAnalysisModule,
} from "./analysisEngine";
import fixture from "../../../contract/fixtures/session-nets-pace-rhb.json";
const request = {
  sessionId: "local_1",
  videoUri: "file:///private/video.mp4",
  mode: "NETS" as const,
  battingHand: "RIGHT" as const,
  captureProfile: "TRIPOD_NETS" as const,
  cameraPosition: "SIDE_ON_OFF" as const,
  bowlers: [],
  slowMotionFactor: 1,
};
const capabilities = {
  available: true,
  platform: "ios",
  measurements: ["POSE"],
  unavailable: [],
  live: false,
  reason: "Beta",
};
function native(): NativeAnalysisModule {
  return {
    capabilities: vi.fn(async () => JSON.stringify(capabilities)),
    metadata: vi.fn(async () =>
      JSON.stringify({
        durationSeconds: 25,
        width: 1280,
        height: 720,
        fps: 30,
        fileSizeBytes: 100,
        hasVideoTrack: true,
        hasAudio: false,
      }),
    ),
    analyze: vi.fn(async () =>
      JSON.stringify({
        ...fixture,
        sessionId: "local_1",
        engine: { ...fixture.engine, isSimulated: false },
      }),
    ),
    cancel: vi.fn(async () => {}),
  };
}
describe("real analysis boundary", () => {
  it("keeps a missing native build explicitly unavailable", async () => {
    const e = createAnalysisEngine(null);
    expect((await e.capabilities()).available).toBe(false);
    await expect(e.analyze(request)).rejects.toThrow(/development build/i);
  });
  it("rejects simulated native results", async () => {
    const n = native();
    n.analyze = vi.fn(async () => JSON.stringify(fixture));
    await expect(createAnalysisEngine(n).analyze(request)).rejects.toThrow(
      /simulated/i,
    );
  });
  it("rejects another session and malformed contract outputs", async () => {
    const n = native();
    n.analyze = vi.fn(async () =>
      JSON.stringify({
        ...fixture,
        engine: { ...fixture.engine, isSimulated: false },
      }),
    );
    await expect(createAnalysisEngine(n).analyze(request)).rejects.toThrow(
      /session/i,
    );
    n.analyze = vi.fn(async () => "{}");
    await expect(createAnalysisEngine(n).analyze(request)).rejects.toThrow(
      /invalid/i,
    );
  });
  it("cancels a native request and discards a late result", async () => {
    const n = native();
    let finish!: (s: string) => void;
    n.analyze = vi.fn(
      () =>
        new Promise<string>((resolve) => {
          finish = resolve;
        }),
    );
    const abort = new AbortController();
    const promise = createAnalysisEngine(n).analyze(request, abort.signal);
    await vi.waitFor(() => expect(n.analyze).toHaveBeenCalled());
    abort.abort();
    finish(
      JSON.stringify({
        ...fixture,
        sessionId: "local_1",
        engine: { ...fixture.engine, isSimulated: false },
      }),
    );
    await expect(promise).rejects.toThrow(/cancelled/i);
    expect(n.cancel).toHaveBeenCalledOnce();
  });
  it("rejects remote media and invalid capture factors before native execution", async () => {
    const n = native(),
      e = createAnalysisEngine(n);
    await expect(
      e.analyze({ ...request, videoUri: "https://example.com/a.mp4" }),
    ).rejects.toThrow(/local/i);
    await expect(
      e.analyze({ ...request, slowMotionFactor: NaN }),
    ).rejects.toThrow(/slow.motion/i);
    expect(n.analyze).not.toHaveBeenCalled();
  });
  it("validates unreadable metadata rather than inventing FPS", async () => {
    const n = native();
    n.metadata = vi.fn(async () => JSON.stringify({ fps: 0 }));
    await expect(
      createAnalysisEngine(n).metadata(request.videoUri),
    ).rejects.toThrow(/metadata/i);
  });
  it("uses a unique job ID across repeat analysis of a session", async () => {
    const n = native(),
      e = createAnalysisEngine(n);
    await e.analyze(request);
    await e.analyze(request);
    expect(vi.mocked(n.analyze!).mock.calls[0][0]).not.toBe(
      vi.mocked(n.analyze!).mock.calls[1][0],
    );
  });
  it("uses actual Android extracted poses with the shared pipeline", async () => {
    const n = native();
    n.extractPoses = vi.fn(async () =>
      JSON.stringify({
        frames: [],
        sampleRate: 15,
        videoFPS: 30,
        width: 1280,
        height: 720,
        durationSeconds: 25,
      }),
    );
    const result = await createAnalysisEngine(n).analyze(request);
    expect(result.engine.isSimulated).toBe(false);
    expect(result.engine.id).toBe("ondevice-pose-mlkit");
    expect(result.status).toBe("FAILED");
    expect(result.deliveries).toEqual([]);
    expect(n.analyze).not.toHaveBeenCalled();
  });
});
