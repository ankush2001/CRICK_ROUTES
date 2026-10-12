import ballFixture from "../../../packages/core/tests/fixtures/swift-ball-conformance.json";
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
  it("uses real pose-only results with explicit low-frame-rate ball gaps", async () => {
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
    n.extractBalls = vi.fn(async () => {
      throw Error("must not extract");
    });
    const result = await createAnalysisEngine(n).analyze({
      ...request,
      cameraPosition: "BEHIND_BOWLER",
    });
    expect(n.extractBalls).not.toHaveBeenCalled();
    expect(result.warnings.some((w) => w.code === "LOW_FPS")).toBe(true);
    expect(result.deliveries).toEqual([]);
  });

  it("merges real Android tracks through the same calibrated Swift conformance case", async () => {
    const n = native();
    n.extractPoses = vi.fn(async () =>
      JSON.stringify({
        frames: [],
        sampleRate: 15,
        videoFPS: 240,
        width: 1080,
        height: 1920,
        durationSeconds: 20,
      }),
    );
    n.extractBalls = vi.fn(async () =>
      JSON.stringify({
        timeBase: "realSeconds",
        width: 1080,
        height: 1920,
        videoFPS: 240,
        durationSeconds: 20,
        candidatesChecked: 1,
        tracks: [
          {
            points: ballFixture.points,
            extendedCount: 0,
            bounce: ballFixture.points.at(-1),
            noBounce: null,
          },
        ],
      }),
    );
    const point = (i: number): [number, number] => [
      ballFixture.taps[i].image[0] / 1080,
      ballFixture.taps[i].image[1] / 1920,
    ];
    const result = await createAnalysisEngine(n).analyze({
      ...request,
      cameraPosition: "BEHIND_BOWLER",
      calibration: {
        method: "TAP_STUMPS_BOTH_ENDS",
        imagePoints: [point(3), point(0), point(4), point(5)],
        extraImagePoints: [point(1), point(2), point(7), point(6)],
        homography: ballFixture.homography as [
          number,
          number,
          number,
          number,
          number,
          number,
          number,
          number,
          number,
        ],
      },
      ballType: "LEATHER",
    });
    expect(n.extractBalls).toHaveBeenCalledOnce();
    expect(result.engine.isSimulated).toBe(false);
    expect(result.deliveries).toHaveLength(1);
    expect(result.deliveries[0].ball?.speedKph?.value).toBeGreaterThan(0);
    expect(result.deliveries[0].ball?.speedKph?.confidence).toBeLessThanOrEqual(
      0.75,
    );
  });
  it('preserves calibrated segments and movement gaps when checking a live recording',async()=>{
    const n=native();n.extractPoses=vi.fn(async()=>JSON.stringify({frames:[],sampleRate:15,videoFPS:240,width:1080,height:1920,durationSeconds:20}));
    const first=ballFixture.points,second=first.map(p=>({...p,time:p.time+4}));
    n.extractBalls=vi.fn(async()=>JSON.stringify({timeBase:'realSeconds',width:1080,height:1920,videoFPS:240,durationSeconds:20,candidatesChecked:2,tracks:[first,second].map(points=>({points,extendedCount:0,bounce:points.at(-1),noBounce:null}))}));
    const point=(i:number):[number,number]=>[ballFixture.taps[i].image[0]/1080,ballFixture.taps[i].image[1]/1920];
    const calibration:NonNullable<import('./analysisEngine').AnalysisRequest['calibration']>={method:'TAP_STUMPS_BOTH_ENDS',imagePoints:[point(3),point(0),point(4),point(5)],extraImagePoints:[point(1),point(2),point(7),point(6)],homography:ballFixture.homography as [number,number,number,number,number,number,number,number,number]};
    const result=await createAnalysisEngine(n).analyze({...request,cameraPosition:'BEHIND_BOWLER',calibrationSegments:[{start:0,calibration},{start:2,calibration:null},{start:4,calibration}],ballType:'LEATHER'});
    expect(n.extractBalls).toHaveBeenCalledOnce();
    expect(result.deliveries).toHaveLength(2);
    expect(result.deliveries.every(d=>(d.ball?.speedKph?.value??0)>0)).toBe(true);
    expect(result.warnings.some(w=>w.code==='CAMERA_MOVING'&&w.message.includes('2s to 4s'))).toBe(true);
  });

});
