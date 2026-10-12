import { useFocusEffect } from "expo-router";
import { useCallback, useEffect, useRef, useState } from "react";
import { AppState, Pressable, View, Text } from "react-native";
import { useVideoPlayer, VideoView } from "expo-video";
import {
  Card,
  Body,
  Button,
  Choices,
  ErrorText,
  Field,
} from "../../components/ui";
import { analysisEngine } from "../../data/nativeAnalysisEngine";
import type {
  AnalysisRequest,
  Capabilities,
  VideoMetadata,
} from "../../data/analysisEngine";
import { checkVideo } from "@crick-routes/core/src/videoQuality";
import type { AnalysisResult } from "@crick-routes/core/src/analysis";
import { calibrationFromTaps, fitVideoPoint, tapLabels } from "./captureTiming";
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
    [factor, setFactor] = useState("1"),
    [bowler, setBowler] = useState("Bowler 1"),
    [bowlerType, setBowlerType] = useState("PACE"),
    [ballType, setBallType] = useState("UNKNOWN"),
    [points, setPoints] = useState<[number, number][]>([]),
    [calibrating, setCalibrating] = useState(false),
    [size, setSize] = useState({ width: 1, height: 250 });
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
    ? checkVideo({ ...metadata, fps: metadata.fps * Number(factor) })
    : null;
  useEffect(() => {
    let live = true;
    Promise.all([
      analysisEngine.metadata(videoUri),
      analysisEngine.capabilities(),
    ])
      .then(([m, c]) => {
        if (live) {
          setMetadata(m);
          setCapabilities(c);
        }
      })
      .catch((e) => {
        if (live) setError(e.message);
      });
    return () => {
      live = false;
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
    if (lock.current || !metadata || !quality?.canAnalyse) return;
    lock.current = true;
    setBusy(true);
    onBusyChange?.(true);
    setError("");
    const controller = new AbortController();
    abort.current = controller;
    try {
      const request: AnalysisRequest = {
        sessionId,
        videoUri,
        mode,
        battingHand: hand,
        captureProfile: profile,
        cameraPosition: position,
        slowMotionFactor: Number(factor),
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
        ...(points.length
          ? { calibration: calibrationFromTaps(points, hand) }
          : {}),
      };
      const result = await analysisEngine.analyze(request, controller.signal);
      if (!controller.signal.aborted) await onResult(result);
    } catch (e) {
      setError(e instanceof Error ? e.message : "Analysis failed.");
    } finally {
      lock.current = false;
      setBusy(false);
      onBusyChange?.(false);
      abort.current = null;
    }
  }
  return (
    <Card title="Analyse this video">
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
      <Choices
        label="Playback speed (check the camera recording mode)"
        values={[
          { id: "1", name: "Normal / not sure" },
          { id: "4", name: "4× slow motion" },
          { id: "8", name: "8× slow motion" },
        ]}
        selected={factor}
        onSelect={setFactor}
        disabled={busy}
      />
      <Body>
        Choose slow motion only when confirmed by the recording mode. An
        incorrect factor changes measured speed.
      </Body>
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
      {position === "BEHIND_BOWLER" && metadata && (
        <>
          <Body>
            Pause on a clear frame. Tap six pitch points for length and speed;
            skip this for body movement only. Native analysis checks whether the
            points fit a real pitch.
          </Body>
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
            {calibrating && (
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
                    backgroundColor: "#C3F953",
                    borderWidth: 1,
                    borderColor: "#101820",
                  }}
                >
                  <Text style={{ textAlign: "center", color: "#101820" }}>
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
          <Body>Analysing on this phone…</Body>
          <Button
            title="Cancel analysis"
            onPress={() => abort.current?.abort()}
          />
        </>
      ) : (
        <Button
          title="Run on-device analysis"
          disabled={
            !metadata ||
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
