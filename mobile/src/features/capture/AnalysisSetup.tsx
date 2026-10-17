import { floodlit } from "../../design/palette";
import { hydrateAnalysisSetup } from "./analysisResources";
import { useFocusEffect } from "expo-router";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { AppState, Pressable, View, Text } from "react-native";
import { useVideoPlayer, VideoView } from "expo-video";
import {
  Card,
  Body,
  Button,
  Choices,
  ErrorText,
  Field,
  useScreenReader,
  wholeWords,
} from "../../components/ui";
import { StripProgress } from "../../components/Strip";

import { analysisEngine } from "../../data/nativeAnalysisEngine";
import type {
  AnalysisRequest,
  Capabilities,
  VideoMetadata,
} from "../../data/analysisEngine";
import { checkVideo } from "@crick-routes/core/src/videoQuality";
import type { AnalysisResult } from "@crick-routes/core/src/analysis";
import { calibrationFromTaps, fitVideoPoint, tapLabels } from "./captureTiming";
import { CameraImportReview } from "../cameraLink/CameraImportReview";
import {
  contractCapture,
  fpsHint,
  allowsGeometry,
  type CapturedClipInfo,
  type ClipFacts,
} from "@crick-routes/core/src/camera";
import {
  readVideoSourceInfo,
  readLiveVideoInfo,
  type VideoSourceInfo,
} from "../../data/videoRepository";
import { database } from "../../data/database";
/** The analysis pipeline as the strip shows it. Each stage is real, never a timer. */
export const pipelineSteps = [
  "Checking the video",
  "Saving the video on this phone",
  "Finding and measuring deliveries",
  "Done",
] as const;
type Props = {
  sessionId: string;
  videoUri: string;
  onResult: (result: AnalysisResult) => Promise<void>;
  onBusyChange?: (busy: boolean) => void;
  defaultHand?: "RIGHT" | "LEFT";
};
export function AnalysisSetup(props: Props) {
  return <AnalysisSetupSession key={props.videoUri} {...props} />;
}
function AnalysisSetupSession({
  sessionId,
  videoUri,
  onResult,
  onBusyChange,
  defaultHand,
}: Props) {
  const [metadata, setMetadata] = useState<VideoMetadata | null>(null),
    [capabilities, setCapabilities] = useState<Capabilities | null>(null),
    [error, setError] = useState(""),
    [busy, setBusy] = useState(false),
    [hand, setHand] = useState<"RIGHT" | "LEFT">(defaultHand ?? "RIGHT"),
    [position, setPosition] =
      useState<AnalysisRequest["cameraPosition"]>("SIDE_ON_OFF"),
    [mode, setMode] = useState<AnalysisRequest["mode"]>("NETS"),
    [profile, setProfile] =
      useState<AnalysisRequest["captureProfile"]>("TRIPOD_NETS"),
    [capture, setCapture] = useState<CapturedClipInfo | null>(null),
    [sourceInfo, setSourceInfo] = useState<VideoSourceInfo | null>(null),
    [liveSegments, setLiveSegments] =
      useState<AnalysisRequest["calibrationSegments"]>(undefined),
    [bowler, setBowler] = useState("Bowler 1"),
    [bowlerType, setBowlerType] = useState("PACE"),
    [ballType, setBallType] = useState("UNKNOWN"),
    [points, setPoints] = useState<[number, number][]>([]),
    [calibrating, setCalibrating] = useState(false),
    [size, setSize] = useState({ width: 1, height: 250 }),
    [stage, setStage] = useState(0);
  // Calibration taps need sight; with VoiceOver on we never guess a point (A11Y_AUDIT M11).
  const screenReader = useScreenReader();
  const abort = useRef<AbortController | null>(null),
    lock = useRef(false);
  const player = useVideoPlayer(videoUri);
  useFocusEffect(
    useCallback(
      () => () => {
        abort.current?.abort();
      },
      [],
    ),
  );
  const quality = metadata
    ? checkVideo({
        ...metadata,
        fps: metadata.fps * (capture?.captureRate.factor ?? 1),
      })
    : null;
  useEffect(() => {
    let active = true;
    void hydrateAnalysisSetup(
      {
        metadata: () => analysisEngine.metadata(videoUri),
        capabilities: () => analysisEngine.capabilities(),
        source: () => readVideoSourceInfo(videoUri),
        liveInfo: () => readLiveVideoInfo(videoUri),
      },
      () => active,
      (resources) => {
        setMetadata(resources.metadata);
        setCapabilities(resources.capabilities);
        setSourceInfo(resources.source);
        setLiveSegments(resources.liveInfo?.calibrationSegments);
        if (resources.liveInfo?.calibrationSegments.length)
          setPosition("BEHIND_BOWLER");
      },
    ).catch((e) => {
      if (active) setError(e.message);
    });
    return () => {
      active = false;
      abort.current?.abort();
    };
  }, [videoUri]);
  useEffect(() => {
    const subscription = AppState.addEventListener("change", (s) => {
      if (s !== "active") abort.current?.abort();
    });
    return () => subscription.remove();
  }, []);
  async function analyze() {
    if (lock.current || !metadata || !capture || !quality?.canAnalyse) return;
    lock.current = true;
    setBusy(true);
    onBusyChange?.(true);
    setError("");
    const controller = new AbortController();
    abort.current = controller;
    try {
      setStage(1);
      await (await database()).cameraLink.saveClip(sessionId, capture);
      setStage(2);
      const request: AnalysisRequest = {
        capture: contractCapture(capture),
        calibrationSegments: points.length ? undefined : liveSegments,
        sessionId,
        videoUri,
        mode,
        battingHand: hand,
        captureProfile: profile,
        cameraPosition: position,
        slowMotionFactor: capture?.captureRate.factor ?? 1,
        bowlers: [
          {
            id: "bwl_1",
            name: bowler.trim() || "Bowler 1",
            type: bowlerType as "PACE" | "SPIN" | "MACHINE",
          },
        ],
        ...(ballType === "UNKNOWN"
          ? {}
          : { ballType: ballType as "LEATHER" | "TENNIS" }),
        ...(points.length && allowsGeometry(capture.camera, capture.lensMode)
          ? { calibration: calibrationFromTaps(points, hand) }
          : {}),
      };
      const result = await analysisEngine.analyze(request, controller.signal);
      if (!controller.signal.aborted) {
        setStage(3);
        await onResult(result);
      }
    } catch (e) {
      setError(e instanceof Error ? e.message : "Analysis failed.");
    } finally {
      lock.current = false;
      setBusy(false);
      setStage(0);
      onBusyChange?.(false);
      abort.current = null;
    }
  }
  const facts = useMemo<ClipFacts | null>(
    () =>
      metadata
        ? {
            fileName: sourceInfo?.fileName ?? metadata.fileName,
            make: metadata.make,
            model: metadata.model,
            software: metadata.software,
            otherMetadata: metadata.otherMetadata ?? [],
            fileFPS: metadata.fps,
            hasAudio: metadata.hasAudio,
            hasTimedMetadataTrack: metadata.hasTimedMetadataTrack ?? false,
            width: metadata.width,
            height: metadata.height,
            durationSeconds: metadata.durationSeconds,
            captureFPSHint:
              metadata.captureFPSHint ?? fpsHint(metadata.otherMetadata ?? []),
          }
        : null,
    [metadata, sourceInfo],
  );
  return (
    <Card title="Analyse this video" focusOnMount>
      <ErrorText message={error} />
      {metadata && (
        <Body>
          {metadata.width} × {metadata.height} · {metadata.fps.toFixed(2)} file
          fps · {metadata.durationSeconds.toFixed(1)} seconds. Actual
          presentation timestamps are used; frame rate alone does not guarantee
          accurate speed.
        </Body>
      )}
      {capabilities && <Body>{capabilities.reason}</Body>}
      {!!liveSegments?.length && (
        <Body>
          Saved live calibration history will be used, including intervals
          paused because the phone moved. Adding new taps below replaces that
          history for this analysis.
        </Body>
      )}
      {quality?.issues.map((issue) => (
        <Body key={issue.code}>{issue.message}</Body>
      ))}
      <Choices
        label="Recording setup"
        values={[
          { id: "TRIPOD_NETS", name: "Tripod nets" },
          { id: "HIGH_FPS", name: "High frame rate" },
          { id: "HANDHELD", name: "Handheld" },
          { id: "BROADCAST", name: "Broadcast clip" },
        ]}
        selected={profile}
        onSelect={(v) => setProfile(v as typeof profile)}
        disabled={busy}
      />
      <Body>
        Keep the app open during analysis. Moving it to the background cancels
        processing; the saved video remains available.
      </Body>
      <Choices
        label="Batting hand"
        values={[
          { id: "RIGHT", name: "Right" },
          { id: "LEFT", name: "Left" },
        ]}
        selected={hand}
        onSelect={(v) => {
          setHand(v as typeof hand);
          setPoints([]);
        }}
        disabled={busy}
      />
      <Choices
        label="Session"
        values={[
          { id: "NETS", name: "Nets" },
          { id: "BOWLING_MACHINE", name: "Bowling machine" },
          { id: "MATCH", name: "Match" },
        ]}
        selected={mode}
        onSelect={(v) => setMode(v as typeof mode)}
        disabled={busy}
      />
      <Choices
        label="Camera position"
        values={[
          { id: "SIDE_ON_OFF", name: "Side on · off" },
          { id: "SIDE_ON_LEG", name: "Side on · leg" },
          { id: "BEHIND_BOWLER", name: "Behind bowler" },
          { id: "BEHIND_BATTER", name: "Behind batter" },
        ]}
        selected={position}
        onSelect={(v) => {
          setPosition(v as typeof position);
          setPoints([]);
        }}
        disabled={busy}
      />
      {facts && (
        <CameraImportReview
          facts={facts}
          sessionId={sessionId}
          source={sourceInfo?.source ?? "imported-file"}
          disabled={busy}
          onResolved={setCapture}
        />
      )}
      <Field label="Bowler name" value={bowler} onChangeText={setBowler} />
      <Choices
        label="Bowler type"
        values={[
          { id: "PACE", name: "Pace" },
          { id: "SPIN", name: "Spin" },
          { id: "MACHINE", name: "Machine" },
        ]}
        selected={bowlerType}
        onSelect={setBowlerType}
        disabled={busy}
      />
      <Choices
        label="Ball type"
        values={[
          { id: "UNKNOWN", name: "Not sure" },
          { id: "LEATHER", name: "Leather" },
          { id: "TENNIS", name: "Tennis" },
        ]}
        selected={ballType}
        onSelect={setBallType}
        disabled={busy}
      />
      {position === "BEHIND_BOWLER" &&
        metadata &&
        capture &&
        allowsGeometry(capture.camera, capture.lensMode) && (
          <>
            {screenReader ? (
              <Body>
                Calibration needs sight: someone has to tap six points on the
                stumps and creases in the picture. Ask someone to do it, or skip
                it. Analysis still runs, and length and speed will say
                “Camera not calibrated” instead of guessing.
              </Body>
            ) : (
              <Body>
                Pause on a clear frame. Tap six pitch points for length and speed;
                skip this for body movement only. Native analysis checks whether
                the points fit a real pitch.
              </Body>
            )}
            <View
              style={{ height: 250 }}
              onLayout={(e) => setSize(e.nativeEvent.layout)}
            >
              <VideoView
                player={player}
                style={{ width: "100%", height: 250 }}
                contentFit="contain"
                nativeControls={!calibrating}
              />
              {calibrating && !screenReader && (
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel={
                    tapLabels[points.length] ?? "Calibration complete"
                  }
                  style={{ position: "absolute", inset: 0 }}
                  onPress={(e) => {
                    if (points.length >= 6) return;
                    const p = fitVideoPoint(
                      e.nativeEvent.locationX,
                      e.nativeEvent.locationY,
                      size.width,
                      size.height,
                      metadata.width,
                      metadata.height,
                    );
                    if (p) setPoints([...points, p]);
                  }}
                />
              )}
              {points.map((point, index) => {
                const scale = Math.min(
                    size.width / metadata.width,
                    size.height / metadata.height,
                  ),
                  w = metadata.width * scale,
                  h = metadata.height * scale;
                return (
                  <View
                    key={index}
                    pointerEvents="none"
                    style={{
                      position: "absolute",
                      left: (size.width - w) / 2 + point[0] * w - 10,
                      top: (size.height - h) / 2 + point[1] * h - 10,
                      width: 20,
                      height: 20,
                      borderRadius: 10,
                      backgroundColor: floodlit.accent,
                      borderWidth: 1,
                      borderColor: floodlit.onAccent,
                    }}
                  >
                    <Text {...wholeWords} allowFontScaling={false} style={{ textAlign: "center", color: floodlit.onAccent }}>
                      {index + 1}
                    </Text>
                  </View>
                );
              })}
            </View>
            <Body>
              {points.length}/6 ·{" "}
              {tapLabels[points.length] ?? "All taps collected"}
            </Body>
            {screenReader ? (
              <Button
                title="Skip calibration"
                accessibilityHint="Analyses without pitch points; length and speed won't be measured"
                disabled={busy}
                onPress={() => {
                  setCalibrating(false);
                  setPoints([]);
                }}
              />
            ) : (
              <Button
                title={
                  calibrating ? "Finish tapping" : "Pause and tap pitch points"
                }
                disabled={busy}
                onPress={() => {
                  player.pause();
                  setCalibrating(!calibrating);
                }}
              />
            )}
            <Button
              title="Undo last tap"
              disabled={busy || !points.length}
              onPress={() => setPoints(points.slice(0, -1))}
            />
            <Button
              title="Clear calibration"
              disabled={busy || !points.length}
              onPress={() => setPoints([])}
            />
          </>
        )}
      {busy ? (
        <>
          <StripProgress
            steps={pipelineSteps.length}
            current={stage}
            label={pipelineSteps[stage] ?? pipelineSteps[0]}
          />
          <Body tone="primary" size="headline">
            {pipelineSteps[stage]}
          </Body>
          <Body size="caption">
            Keep the app open: leaving it cancels the analysis. Your video stays saved.
          </Body>
          <Button
            variant="quiet"
            title="Cancel analysis"
            onPress={() => abort.current?.abort()}
          />
        </>
      ) : (
        <Button
          variant="primary"
          title="Analyse"
          disabled={
            !metadata ||
            !capture ||
            !capabilities?.available ||
            !quality?.canAnalyse ||
            (points.length > 0 && points.length !== 6)
          }
          onPress={() => void analyze()}
        />
      )}
    </Card>
  );
}
