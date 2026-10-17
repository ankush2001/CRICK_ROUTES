import { floodlit } from "../../design/palette";
import { File } from "expo-file-system";
import {
  prepareBallAnalysis,
  type BallPrepared,
  type BallRequest,
} from "@crick-routes/core/src/analysis/ballAnalysis";
import { measuredLiveBall, type LiveTrackEvent } from "./liveBall";
import { useCallback, useRef, useState } from "react";
import {
  Image,
  Platform,
  Pressable,
  Text,
  View,
  type ViewProps,
} from "react-native";
import { useFocusEffect } from "expo-router";
import { requireNativeView, requireOptionalNativeModule } from "expo";
import {
  Card,
  Body,
  Button,
  Choices,
  ErrorText,
  Toggle,
  useScreenReader,
  wholeWords,
} from "../../components/ui";
import { calibrationFromTaps, fitVideoPoint, tapLabels } from "./captureTiming";
import {
  speedEstimate,
  type LiveSpeedBall,
} from "@crick-routes/core/src/speedGun";
import type { AnalysisRequest } from "../../data/analysisEngine";
export interface LiveCaptureOutcome {
  videoUri: string;
  frames: number;
  dropped: number;
  fps: number;
  resultsJSON: string;
  segmentsJSON: string;
  tracksJSON?: string;
}
interface LiveHandle {
  configure(): Promise<string>;
  speak?(text: string): Promise<void>;
  snapshot(): Promise<string>;
  calibrate(json: string): Promise<string>;
  start(json: string): Promise<void>;
  stop(): Promise<string>;
  close(): Promise<void>;
}
type LiveProps = ViewProps & {
  ref: React.Ref<LiveHandle>;
  voiceEnabled: boolean;
  onTrack?: (event: {
    nativeEvent: {
      json: string;
      number: number;
      segment: number;
      publishedAt: number;
    };
  }) => void;
  onBall: (event: {
    nativeEvent: { json: string; source: string; isSimulated: boolean };
  }) => void;
  onNotice: (event: { nativeEvent: { kind: string; message: string } }) => void;
  onFinished: (event: { nativeEvent: { json: string } }) => void;
};
const NativeLive =
  (Platform.OS === "ios" || Platform.OS === "android") &&
  requireOptionalNativeModule("CrAnalysis")
    ? requireNativeView<LiveProps>("CrAnalysis")
    : null;
export function LiveCapturePanel({
  onFinished,
  defaultHand = "RIGHT",
}: {
  onFinished: (outcome: LiveCaptureOutcome) => Promise<void>;
  defaultHand?: "RIGHT" | "LEFT";
}) {
  const camera = useRef<LiveHandle | null>(null),
    completed = useRef(new Set<string>()),
    pending = useRef<LiveCaptureOutcome | null>(null),
    lock = useRef(false),
    liveMetadata = useRef<{
      width: number;
      height: number;
      fps: number;
    } | null>(null),
    preparedBySegment = useRef(new Map<number, BallPrepared>()),
    currentPrepared = useRef<BallPrepared | null>(null),
    liveRequest = useRef<BallRequest | null>(null),
    measuredReadings = useRef(new Map<number, LiveSpeedBall>());
  const [viewEpoch, setViewEpoch] = useState(0);
  const screenReader = useScreenReader();
  const [ready, setReady] = useState(false),
    [busy, setBusy] = useState(false),
    [recording, setRecording] = useState(false),
    [calibrated, setCalibrated] = useState(false),
    [error, setError] = useState(""),
    [notice, setNotice] = useState(""),
    [format, setFormat] = useState(""),
    [voice, setVoice] = useState(true),
    [ballType, setBallType] = useState("UNKNOWN"),
    [bowlerType, setBowlerType] = useState("PACE"),
    [snapshot, setSnapshot] = useState<{
      uri: string;
      width: number;
      height: number;
    } | null>(null),
    [points, setPoints] = useState<[number, number][]>([]),
    [viewSize, setSize] = useState({ width: 1, height: 300 }),
    [latest, setLatest] = useState<LiveSpeedBall | null>(null),
    [hasPending, setHasPending] = useState(false);
  useFocusEffect(
    useCallback(() => {
      setViewEpoch((v) => v + 1);
      setReady(false);
      setCalibrated(false);
      return () => {
        void camera.current?.close().catch(() => {});
      };
    }, []),
  );
  async function act(work: () => Promise<void>) {
    if (lock.current) return;
    lock.current = true;
    setBusy(true);
    setError("");
    try {
      await work();
    } catch (e) {
      setError(e instanceof Error ? e.message : "Live camera failed.");
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }
  async function deliver(outcome: LiveCaptureOutcome) {
    if (completed.current.has(outcome.videoUri)) return;
    completed.current.add(outcome.videoUri);
    pending.current = outcome;
    setRecording(false);
    try {
      if (Platform.OS === "android") {
        if (outcome.tracksJSON) {
          const events = JSON.parse(outcome.tracksJSON) as LiveTrackEvent[];
          for (const event of events) {
            const prepared = preparedBySegment.current.get(event.segment);
            if (prepared && liveRequest.current)
              measuredReadings.current.set(
                event.number,
                measuredLiveBall(event, prepared, liveRequest.current),
              );
          }
        }
        outcome = {
          ...outcome,
          resultsJSON: JSON.stringify(
            [...measuredReadings.current.values()].sort(
              (a, b) => a.number - b.number,
            ),
          ),
        };
        new File(outcome.videoUri + ".live.json").write(
          JSON.stringify({
            calibrationSegments: JSON.parse(outcome.segmentsJSON),
            results: JSON.parse(outcome.resultsJSON),
            frames: outcome.frames,
            dropped: outcome.dropped,
            fps: outcome.fps,
          }),
        );
      }
      await onFinished(outcome);
      pending.current = null;
      setHasPending(false);
    } catch (e) {
      completed.current.delete(outcome.videoUri);
      setHasPending(true);
      setError(
        e instanceof Error
          ? e.message
          : "The saved video could not be added. Retry below.",
      );
    }
  }
  if (!NativeLive)
    return (
      <Card title="Live speed">
        <Body>
          Live capture needs the native development build on a supported phone.
          Record or import a video for offline analysis when live camera support
          is unavailable.
        </Body>
      </Card>
    );
  const speed = latest
    ? speedEstimate(latest.speedKph, latest.speedLowKph, latest.speedHighKph)
    : null;
  return (
    <Card title="Live speed · Beta">
      <Body>
        Use a tripod behind the bowler with the whole pitch visible. Speeds are
        estimates with ranges. This records the original video while processing
        real camera frames.
      </Body>
      <ErrorText message={error} />
      <NativeLive
        key={viewEpoch}
        ref={camera}
        voiceEnabled={voice}
        style={{ height: 300, width: "100%" }}
        onTrack={(e) => {
          try {
            const event: LiveTrackEvent = {
                track: JSON.parse(e.nativeEvent.json),
                number: e.nativeEvent.number,
                segment: e.nativeEvent.segment,
                publishedAt: e.nativeEvent.publishedAt,
              },
              prepared = preparedBySegment.current.get(event.segment);
            if (!prepared || !liveRequest.current)
              throw Error("A track arrived without its calibration.");
            const measured = measuredLiveBall(
              event,
              prepared,
              liveRequest.current,
            );
            measuredReadings.current.set(event.number, measured);
            setLatest(measured);
            const reading = speedEstimate(
              measured.speedKph,
              measured.speedLowKph,
              measured.speedHighKph,
            );
            void camera.current
              ?.speak?.(
                reading
                  ? `Ball ${measured.number}. About ${Math.round(reading.kph)} kilometres per hour. Range ${Math.round(reading.lowKph)} to ${Math.round(reading.highKph)}. Beta.`
                  : `Ball ${measured.number}. Speed not measurable.`,
              )
              .catch(() => {});
          } catch (e) {
            setNotice(
              e instanceof Error
                ? e.message
                : "Invalid live track was discarded.",
            );
          }
        }}
        onBall={(e) => {
          if (
            e.nativeEvent.source === "native-live" &&
            !e.nativeEvent.isSimulated
          )
            setLatest(JSON.parse(e.nativeEvent.json));
        }}
        onNotice={(e) => {
          setNotice(e.nativeEvent.message);
          if (e.nativeEvent.kind === "moved") setCalibrated(false);
        }}
        onFinished={(e) => {
          void deliver(JSON.parse(e.nativeEvent.json));
        }}
      />
      <Body size="caption">{format}</Body>
      {notice && <Body>{notice}</Body>}
      {latest && (
        <Body>
          Ball {latest.number} ·{" "}
          {speed
            ? `≈ ${Math.round(speed.kph)} km/h · ${Math.round(speed.lowKph)}–${Math.round(speed.highKph)} · Beta`
            : `Speed not measurable · ${latest.speedGap ?? "No reliable measurement"}`}
        </Body>
      )}
      {!ready && (
        <Button
          variant="primary"
          icon="camera"
          title="Set up the live camera"
          disabled={busy}
          onPress={() =>
            void act(async () => {
              const value = JSON.parse(await camera.current!.configure());
              liveMetadata.current = {
                width: value.width,
                height: value.height,
                fps: value.fps,
              };
              setFormat(value.format);
              setReady(true);
            })
          }
        />
      )}
      {ready && (
        <>
          <Toggle
            label="Voice callouts"
            caption="Says each ball's speed out loud"
            value={voice}
            disabled={busy}
            onValueChange={setVoice}
          />
          <Choices
            label="Ball type"
            selected={ballType}
            values={[
              { id: "UNKNOWN", name: "Not sure" },
              { id: "LEATHER", name: "Leather" },
              { id: "TENNIS", name: "Tennis" },
            ]}
            disabled={busy || recording}
            onSelect={setBallType}
          />
          <Choices
            label="Bowler type"
            selected={bowlerType}
            values={[
              { id: "PACE", name: "Pace" },
              { id: "SPIN", name: "Spin" },
              { id: "MACHINE", name: "Machine" },
            ]}
            disabled={busy || recording}
            onSelect={setBowlerType}
          />
          <Button
            title="Take a picture to calibrate"
            disabled={busy}
            onPress={() =>
              void act(async () => {
                setSnapshot(JSON.parse(await camera.current!.snapshot()));
                setPoints([]);
              })
            }
          />
        </>
      )}
      {snapshot && (
        <>
          <View
            style={{ height: 300 }}
            onLayout={(e) => setSize(e.nativeEvent.layout)}
          >
            <Image
              source={{ uri: snapshot.uri }}
              resizeMode="contain"
              style={{ width: "100%", height: 300 }}
            />
            {!screenReader && (
            <Pressable
              accessibilityRole="button"
              accessibilityLabel={
                tapLabels[points.length] ?? "All six points collected"
              }
              style={{ position: "absolute", inset: 0 }}
              onPress={(e) => {
                if (points.length >= 6 || busy) return;
                const p = fitVideoPoint(
                  e.nativeEvent.locationX,
                  e.nativeEvent.locationY,
                  viewSize.width,
                  viewSize.height,
                  snapshot.width,
                  snapshot.height,
                );
                if (p) setPoints([...points, p]);
              }}
            />
            )}
            {points.map((p, i) => {
              const scale = Math.min(
                  viewSize.width / snapshot.width,
                  viewSize.height / snapshot.height,
                ),
                w = snapshot.width * scale,
                h = snapshot.height * scale;
              return (
                <View
                  key={i}
                  pointerEvents="none"
                  style={{
                    position: "absolute",
                    left: (viewSize.width - w) / 2 + p[0] * w - 10,
                    top: (viewSize.height - h) / 2 + p[1] * h - 10,
                    width: 20,
                    height: 20,
                    borderRadius: 10,
                    backgroundColor: floodlit.accent,
                  }}
                >
                  <Text {...wholeWords} allowFontScaling={false} style={{ textAlign: "center", color: floodlit.onAccent }}>
                    {i + 1}
                  </Text>
                </View>
              );
            })}
          </View>
          {screenReader ? (
            <Body>
              Calibration needs sight: someone has to tap six points on the
              stumps and creases. Ask someone to tap them, or record without
              calibration; live speed then says it needs calibrating instead
              of guessing.
            </Body>
          ) : (
            <Body>
              {points.length}/6 ·{" "}
              {tapLabels[points.length] ?? "All taps collected"}
            </Body>
          )}
          <Button
            variant="quiet"
            title="Undo last tap"
            disabled={busy || !points.length}
            onPress={() => setPoints(points.slice(0, -1))}
          />
          <Button
            variant="primary"
            title="Use these six points"
            disabled={busy || points.length !== 6}
            onPress={() =>
              void act(async () => {
                const calibration = calibrationFromTaps(points, defaultHand);
                let geometry: unknown;
                let prepared: BallPrepared | undefined;
                if (Platform.OS === "android") {
                  const metadata = liveMetadata.current;
                  if (!metadata || !snapshot)
                    throw Error("Take a camera snapshot first.");
                  const request: BallRequest = {
                    sessionId: "native-live",
                    mode: "NETS",
                    battingHand: defaultHand,
                    captureProfile: "HIGH_FPS",
                    cameraPosition: "BEHIND_BOWLER",
                    bowlers: [
                      {
                        id: "bwl_1",
                        type: bowlerType as "PACE" | "SPIN" | "MACHINE",
                      },
                    ],
                    slowMotionFactor: 1,
                    calibration,
                    ballType:
                      ballType === "UNKNOWN"
                        ? undefined
                        : (ballType as "LEATHER" | "TENNIS"),
                  };
                  prepared = prepareBallAnalysis(request, {
                    width: snapshot.width,
                    height: snapshot.height,
                    fps: metadata.fps,
                    durationSeconds: 1,
                  });
                  if ("skipped" in prepared)
                    throw Error(
                      "Live calibration unavailable: " + prepared.skipped,
                    );
                  liveRequest.current = request;
                  geometry = {
                    width: snapshot.width,
                    height: snapshot.height,
                    region: prepared.region,
                    target: prepared.target,
                  };
                }
                const segment = JSON.parse(
                  await camera.current!.calibrate(
                    JSON.stringify({
                      points,
                      battingHand: defaultHand,
                      calibration,
                      nativeGeometry: geometry,
                    }),
                  ),
                );
                if (prepared) {
                  currentPrepared.current = prepared;
                  preparedBySegment.current.set(
                    segment.segment ??
                      (recording ? preparedBySegment.current.size : 0),
                    prepared,
                  );
                }
                setCalibrated(true);
                setSnapshot(null);
                setNotice("Calibrated. Keep the phone still.");
              })
            }
          />
        </>
      )}
      {recording ? (
        <Button
          variant="destructive"
          title="Stop and save recording"
          disabled={busy}
          onPress={() =>
            void act(async () => {
              await deliver(JSON.parse(await camera.current!.stop()));
            })
          }
        />
      ) : (
        <Button
          variant="primary"
          title="Start live recording"
          disabled={busy || !ready || !calibrated || hasPending}
          onPress={() =>
            void act(async () => {
              if (
                Platform.OS === "android" &&
                currentPrepared.current &&
                liveRequest.current
              ) {
                preparedBySegment.current = new Map([
                  [0, currentPrepared.current],
                ]);
                measuredReadings.current.clear();
                liveRequest.current = {
                  ...liveRequest.current,
                  ballType:
                    ballType === "UNKNOWN"
                      ? undefined
                      : (ballType as "LEATHER" | "TENNIS"),
                  bowlers: [
                    {
                      id: "bwl_1",
                      type: bowlerType as "PACE" | "SPIN" | "MACHINE",
                    },
                  ],
                };
              }
              await camera.current!.start(
                JSON.stringify({
                  ballType: ballType === "UNKNOWN" ? null : ballType,
                  bowlerType,
                }),
              );
              setLatest(null);
              setRecording(true);
            })
          }
        />
      )}
      {hasPending && (
        <Button
          title="Retry adding saved recording"
          disabled={busy}
          onPress={() =>
            void act(async () => {
              if (pending.current) await deliver(pending.current);
            })
          }
        />
      )}
      <Body>
        Phone movement pauses pitch measurements until recalibration. Heat or
        processing delays can skip live readings; the saved recording remains
        available for a full analysis.
      </Body>
    </Card>
  );
}
export function parseLiveCalibration(
  outcome: LiveCaptureOutcome,
): NonNullable<AnalysisRequest["calibrationSegments"]> {
  return JSON.parse(outcome.segmentsJSON);
}
