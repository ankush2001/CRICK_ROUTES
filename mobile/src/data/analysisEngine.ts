import {
  prepareBallPlans,
  finishSegmentedBallAnalysis,
  type BallPlan,
  type BallOutput,
} from "@crick-routes/core/src/analysis/ballAnalysis";
import {
  poseAnalysis,
  type PoseSequence,
} from "@crick-routes/core/src/analysis/pose";
import {
  decodeAnalysis,
  type AnalysisResult,
} from "@crick-routes/core/src/analysis";
export interface VideoMetadata {
  durationSeconds: number;
  width: number;
  height: number;
  fps: number;
  fileSizeBytes: number;
  hasVideoTrack: boolean;
  hasAudio: boolean;
  fileName?: string;
  make?: string;
  model?: string;
  software?: string;
  otherMetadata?: string[];
  hasTimedMetadataTrack?: boolean;
  captureFPSHint?: number;
}
export interface Capabilities {
  available: boolean;
  platform: string;
  measurements: string[];
  unavailable: string[];
  live: boolean;
  reason: string;
}
export interface AnalysisRequest {
  sessionId: string;
  videoUri: string;
  mode: AnalysisResult["context"]["mode"];
  battingHand: AnalysisResult["input"]["battingHand"];
  captureProfile: AnalysisResult["input"]["captureProfile"];
  cameraPosition: AnalysisResult["input"]["cameraPosition"];
  bowlers: AnalysisResult["context"]["bowlers"];
  calibration?: AnalysisResult["input"]["calibration"];
  capture?: AnalysisResult["input"]["capture"];
  calibrationSegments?: {
    start: number;
    calibration: AnalysisResult["input"]["calibration"] | null;
    gravity?: number[] | null;
  }[];
  slowMotionFactor: number;
  ballType?: "LEATHER" | "TENNIS";
}
/** Strings keep native JSON encoding identical to the versioned analysis contract. */
export interface NativeAnalysisModule {
  capabilities(): Promise<string>;
  metadata(uri: string): Promise<string>;
  excludeVideoFromBackup?(uri: string): Promise<void>;
  readLegacyBackup?(uri: string): Promise<string>;
  exportVideo?(id: string, uri: string, json: string): Promise<string>;
  cancelExport?(id: string): Promise<void>;
  analyze?(requestID: string, json: string): Promise<string>;
  extractPoses?(requestID: string, json: string): Promise<string>;
  extractBalls?(requestID: string, json: string): Promise<string>;
  cancel(requestID: string): Promise<void>;
}
const missing =
  "On-device analysis needs a Crick Routes development build with the analysis module.";
export class AnalysisError extends Error {
  constructor(
    readonly code:
      | "UNAVAILABLE"
      | "INVALID_INPUT"
      | "INVALID_RESULT"
      | "CANCELLED"
      | "PROCESSING",
    message: string,
  ) {
    super(message);
    this.name = "AnalysisError";
  }
}
function localURI(uri: string) {
  if (!uri.startsWith("file://"))
    throw new AnalysisError(
      "INVALID_INPUT",
      "Choose a local video saved in this app first.",
    );
}
function abortError() {
  return new AnalysisError(
    "CANCELLED",
    "Analysis cancelled. Your video is still saved.",
  );
}
let sequence = 0;
export function createAnalysisEngine(native: NativeAnalysisModule | null) {
  return {
    async capabilities(): Promise<Capabilities> {
      if (!native)
        return {
          available: false,
          platform: "unknown",
          measurements: [],
          unavailable: ["POSE", "PITCH_LOCATION", "BALL_SPEED"],
          live: false,
          reason: missing,
        };
      const c = JSON.parse(await native.capabilities()) as Capabilities;
      if (
        typeof c.available !== "boolean" ||
        !Array.isArray(c.measurements) ||
        !Array.isArray(c.unavailable) ||
        typeof c.live !== "boolean"
      )
        throw new AnalysisError(
          "INVALID_RESULT",
          "Invalid native capabilities.",
        );
      return c;
    },
    async metadata(uri: string): Promise<VideoMetadata> {
      localURI(uri);
      if (!native) throw new AnalysisError("UNAVAILABLE", missing);
      const m = JSON.parse(await native.metadata(uri)) as VideoMetadata;
      if (
        !m.hasVideoTrack ||
        ![m.durationSeconds, m.width, m.height, m.fps].every(
          (n) => Number.isFinite(n) && n > 0,
        ) ||
        !Number.isFinite(m.fileSizeBytes) ||
        m.fileSizeBytes < 0
      )
        throw new AnalysisError(
          "INVALID_INPUT",
          "Video metadata could not be read. Export the clip again or record a new video.",
        );
      return m;
    },
    async analyze(
      request: AnalysisRequest,
      signal?: AbortSignal,
    ): Promise<AnalysisResult> {
      localURI(request.videoUri);
      if (
        !Number.isFinite(request.slowMotionFactor) ||
        request.slowMotionFactor < 1 ||
        request.slowMotionFactor > 16
      )
        throw new AnalysisError(
          "INVALID_INPUT",
          "Choose a valid slow-motion factor (1–16).",
        );
      if (!native) throw new AnalysisError("UNAVAILABLE", missing);
      if (signal?.aborted) throw abortError();
      const caps = await this.capabilities();
      if (!caps.available) throw new AnalysisError("UNAVAILABLE", caps.reason);
      if (signal?.aborted) throw abortError();
      const id = `${request.sessionId}_${Date.now()}_${++sequence}`;
      let activeID = id;
      const cancel = () => {
        void native.cancel(activeID).catch(() => {});
      };
      signal?.addEventListener("abort", cancel, { once: true });
      try {
        const extract = typeof native.extractPoses === "function";
        const action = extract ? native.extractPoses : native.analyze;
        if (!action)
          throw new AnalysisError(
            "UNAVAILABLE",
            "This build has no native analysis implementation.",
          );
        const raw = await action.call(native, id, JSON.stringify(request));
        if (signal?.aborted) throw abortError();
        let parsed: unknown;
        try {
          parsed = JSON.parse(raw);
        } catch {
          throw new AnalysisError(
            "INVALID_RESULT",
            "The native engine returned invalid JSON.",
          );
        }
        let analysis = extract
          ? poseAnalysis(
              parsed as PoseSequence,
              request,
              new Date().toISOString(),
            )
          : parsed;
        if (extract && native.extractBalls) {
          const sequence = parsed as PoseSequence;
          const plans=prepareBallPlans(request,{width:sequence.width,height:sequence.height,fps:sequence.videoFPS,durationSeconds:sequence.durationSeconds});
          const parts:{plan:BallPlan;output:BallOutput|null}[]=[],cached=new Map<string,BallOutput>();
          for(const [index,plan] of plans.entries()){
            if(signal?.aborted)throw abortError();
            const prepared=plan.prepared;
            let output:BallOutput|null=null;
            if(!('skipped' in prepared)){
              const geometry=JSON.stringify({region:prepared.region,target:prepared.target});
              output=cached.get(geometry)??null;
              if(!output){activeID=id+'_ball_'+index;output=JSON.parse(await native.extractBalls(activeID,JSON.stringify({videoUri:request.videoUri,slowMotionFactor:request.slowMotionFactor,region:prepared.region,target:prepared.target}))) as BallOutput;cached.set(geometry,output);}
              if(signal?.aborted)throw abortError();
            }
            parts.push({plan,output});
          }
          analysis=finishSegmentedBallAnalysis(parts,analysis as AnalysisResult,request);
        }
        const result = decodeAnalysis(analysis);
        if (result.engine.isSimulated)
          throw new AnalysisError(
            "INVALID_RESULT",
            "A real analysis request returned simulated data; the result was discarded.",
          );
        if (result.sessionId !== request.sessionId)
          throw new AnalysisError(
            "INVALID_RESULT",
            "The native result belongs to a different session.",
          );
        return result;
      } catch (error) {
        if (signal?.aborted) throw abortError();
        throw error;
      } finally {
        signal?.removeEventListener("abort", cancel);
      }
    },
  };
}
