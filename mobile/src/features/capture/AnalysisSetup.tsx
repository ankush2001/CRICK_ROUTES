import { hydrateAnalysisSetup } from "./analysisResources";
import { useFocusEffect } from "expo-router";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { AppState, View } from "react-native";
import { useVideoPlayer } from "expo-video";
import {
  Card,
  Body,
  Button,
  Choices,
  Disclosure,
  ErrorText,
  Field,
  useScreenReader,
} from "../../components/ui";
import { StripProgress } from "../../components/Strip";
import { useTheme } from "../../design";
import { analysisEngine } from "../../data/nativeAnalysisEngine";
import type {
  AnalysisRequest,
  Capabilities,
  VideoMetadata,
} from "../../data/analysisEngine";
import { checkVideo } from "@crick-routes/core/src/videoQuality";
import type { AnalysisResult } from "@crick-routes/core/src/analysis";
import { CameraImportReview } from "../cameraLink/CameraImportReview";
import {
  contractCapture,
  fpsHint,
  allowsGeometry,
  captureSummary,
  lensNote,
  type CapturedClipInfo,
  type ClipFacts,
} from "@crick-routes/core/src/camera";
import {
  readVideoSourceInfo,
  readLiveVideoInfo,
  type VideoSourceInfo,
} from "../../data/videoRepository";
import { database } from "../../data/database";
import {
  analyseHint,
  asksHand,
  battingHandFor,
  cameraPositionFor,
  detailsSummary,
  fitPitch,
  modeFor,
  restoreSetup,
  someoneElse,
  type Player,
  type SetupAnswers,
} from "./analysisSetupModel";
import { PhoneSpotPicker } from "./PhoneSpotPicker";
import { CameraAdvice } from "./CameraAdvice";
import { PitchMarker } from "./PitchMarker";
import { readSetupMemory, writeSetupMemory } from "./setupMemory";

/** The analysis pipeline as the strip shows it. Each stage is real, never a timer. */
export const pipelineSteps = [
  "Checking the video",
  "Saving the video on this phone",
  "Finding and measuring deliveries",
  "Done",
] as const;
/** At most this many players as chips; the chosen one is always shown. */
const playerChips = 6;
type Props = {
  sessionId: string;
  videoUri: string;
  onResult: (result: AnalysisResult, choice: { batterId?: string }) => Promise<void>;
  onBusyChange?: (busy: boolean) => void;
  defaultHand?: "RIGHT" | "LEFT";
  /** Saved players for "Who's batting?". Their saved hand answers "Which hand?". */
  players?: readonly Player[];
  /** The batter this video was opened for (from their profile). */
  batterId?: string;
};
export function AnalysisSetup(props: Props) {
  return <AnalysisSetupSession key={props.videoUri} {...props} />;
}
/**
 * "Analyse this video" (analysis rescue B): three questions with pictures, everything else
 * under "More details" with remembered answers, optional pitch marking only when length and
 * speed can be measured, and one big Analyse button.
 */
function AnalysisSetupSession({
  sessionId,
  videoUri,
  onResult,
  onBusyChange,
  defaultHand,
  players = [],
  batterId,
}: Props) {
  const t = useTheme();
  const [metadata, setMetadata] = useState<VideoMetadata | null>(null),
    [capabilities, setCapabilities] = useState<Capabilities | null>(null),
    [error, setError] = useState(""),
    [busy, setBusy] = useState(false),
    [answers, setAnswers] = useState<SetupAnswers>(() =>
      restoreSetup(readSetupMemory(), defaultHand ?? "RIGHT", batterId),
    ),
    [capture, setCapture] = useState<CapturedClipInfo | null>(null),
    [sourceInfo, setSourceInfo] = useState<VideoSourceInfo | null>(null),
    [liveSegments, setLiveSegments] =
      useState<AnalysisRequest["calibrationSegments"]>(undefined),
    [bowler, setBowler] = useState("Bowler 1"),
    [points, setPoints] = useState<[number, number][]>([]),
    [marking, setMarking] = useState(false),
    [details, setDetails] = useState(false),
    [cameraOpen, setCameraOpen] = useState(false),
    [stage, setStage] = useState(0);
  // Marking the pitch needs sight; with VoiceOver on we never ask for points (A11Y_AUDIT M11).
  const screenReader = useScreenReader();
  const abort = useRef<AbortController | null>(null),
    lock = useRef(false);
  const player = useVideoPlayer(videoUri);
  const set = (patch: Partial<SetupAnswers>) => setAnswers((a) => ({ ...a, ...patch }));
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
        // Recorded live behind the bowler with the pitch already marked.
        if (resources.liveInfo?.calibrationSegments.length)
          setAnswers((a) => ({ ...a, spot: "BEHIND_BOWLER" }));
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
  const hand = battingHandFor(answers, players);
  const geometry =
    answers.spot === "BEHIND_BOWLER" &&
    !!metadata &&
    !!capture &&
    allowsGeometry(capture.camera, capture.lensMode);
  const pitch =
    geometry && metadata && points.length === 6
      ? fitPitch(points, hand, metadata.width, metadata.height)
      : null;
  async function analyze() {
    if (lock.current || !metadata || !capture || !quality?.canAnalyse || analyseHint(answers)) return;
    lock.current = true;
    setBusy(true);
    onBusyChange?.(true);
    setError("");
    writeSetupMemory(answers);
    const controller = new AbortController();
    abort.current = controller;
    try {
      setStage(1);
      await (await database()).cameraLink.saveClip(sessionId, capture);
      setStage(2);
      const request: AnalysisRequest = {
        capture: contractCapture(capture),
        calibrationSegments: pitch?.ok ? undefined : liveSegments,
        sessionId,
        videoUri,
        mode: modeFor(answers),
        battingHand: hand,
        captureProfile: answers.profile,
        cameraPosition: cameraPositionFor(answers),
        slowMotionFactor: capture.captureRate.factor ?? 1,
        bowlers: [
          {
            id: "bwl_1",
            name: bowler.trim() || "Bowler 1",
            type: answers.bowlerType,
          },
        ],
        ...(answers.ballType === "UNKNOWN" ? {} : { ballType: answers.ballType }),
        ...(pitch?.ok ? { calibration: pitch.calibration } : {}),
      };
      const result = await analysisEngine.analyze(request, controller.signal);
      if (!controller.signal.aborted) {
        setStage(3);
        await onResult(result, {
          batterId: answers.batterId === someoneElse ? undefined : answers.batterId,
        });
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
  // The camera check opens by itself only when there's something to fix.
  const cameraNeedsYou =
    !!facts && (!capture || !!lensNote(capture.camera, capture.lensMode));
  const showCamera = cameraNeedsYou || cameraOpen;
  const shownPlayers = useMemo(() => {
    const chosen = players.find((p) => p.id === answers.batterId);
    const rest = players.filter((p) => p.id !== answers.batterId).slice(0, chosen ? playerChips - 1 : playerChips);
    return [...(chosen ? [chosen] : []), ...rest];
  }, [players, answers.batterId]);
  const hint = analyseHint(answers);
  const ready =
    !!metadata && !!capture && !!capabilities?.available && !!quality?.canAnalyse && !hint;
  return (
    <Card title="Analyse this video" focusOnMount>
      <ErrorText message={error} />
      {quality && !quality.canAnalyse &&
        quality.issues.map((issue) => (
          <Body key={issue.code} tone="warning">
            {issue.message}
          </Body>
        ))}
      <PhoneSpotPicker
        label="Where was the phone?"
        value={answers.spot}
        disabled={busy}
        onChange={(spot) => set({ spot })}
      />
      <Choices
        label="Who's batting?"
        values={[
          ...shownPlayers.map((p) => ({ id: p.id, name: p.name })),
          { id: someoneElse, name: players.length ? "Not in the list" : "Me or a guest" },
        ]}
        selected={answers.batterId}
        onSelect={(batterId) => set({ batterId })}
        disabled={busy}
      />
      {asksHand(answers, players) && (
        <Choices
          label="Which hand do they bat with?"
          values={[
            { id: "RIGHT", name: "Right-handed" },
            { id: "LEFT", name: "Left-handed" },
          ]}
          selected={answers.hand}
          onSelect={(v) => set({ hand: v as "RIGHT" | "LEFT" })}
          disabled={busy}
        />
      )}
      <Choices
        label="Nets or match?"
        values={[
          { id: "NETS", name: "Nets" },
          { id: "MATCH", name: "Match" },
        ]}
        selected={answers.kind ?? undefined}
        onSelect={(v) => set({ kind: v as "NETS" | "MATCH" })}
        disabled={busy}
      />
      {answers.spot === "BEHIND_BOWLER" && <CameraAdvice />}
      {geometry && (
        <View style={{ gap: t.space.xs }}>
          <Body tone="primary" size="headline">
            Length and speed
          </Body>
          {screenReader ? (
            <Body>
              Measuring length and speed needs someone who can see the picture to mark the
              pitch. We'll still analyse batting movement; length and speed will show as not
              measured instead of a guess.
            </Body>
          ) : pitch?.ok ? (
            <>
              <Body>Pitch marked. Length and speed will be measured where the ball can be seen.</Body>
              <Button title="Check the pitch again" disabled={busy} onPress={() => { player.pause(); setMarking(true); }} />
              <Button variant="quiet" title="Remove the pitch marks" disabled={busy} onPress={() => setPoints([])} />
            </>
          ) : (
            <>
              <Body>
                {liveSegments?.length
                  ? "The pitch you marked while recording will be used. Mark it again only if the phone moved."
                  : "Mark the stumps and creases on one clear frame so we can measure where each ball pitched and how fast it was."}
              </Body>
              <Button
                title="Mark the pitch"
                accessibilityHint="Opens a full-screen frame to tap the stumps and creases"
                disabled={busy}
                onPress={() => {
                  player.pause();
                  setMarking(true);
                }}
              />
              <Body size="caption">Skip: we'll still analyse batting movement.</Body>
            </>
          )}
        </View>
      )}
      {showCamera && facts && (
        <Body tone="primary" size="headline">
          Check the camera
        </Body>
      )}
      {/* Always mounted: it works out the recording speed even while hidden. */}
      {facts && (
        <View style={showCamera ? { gap: t.space.s } : { display: "none" }}>
          <CameraImportReview
            facts={facts}
            sessionId={sessionId}
            source={sourceInfo?.source ?? "imported-file"}
            disabled={busy}
            onResolved={setCapture}
          />
        </View>
      )}
      <Disclosure title="More details" expanded={details} disabled={busy} onToggle={() => setDetails(!details)} />
      {!details && <Body size="caption">{detailsSummary(answers, bowler)}</Body>}
      {details && (
        <View style={{ gap: t.space.s }}>
          {answers.spot === "SIDE_ON" && (
            <Choices
              label="Which side of the pitch?"
              values={[
                { id: "OFF", name: "Off side" },
                { id: "LEG", name: "Leg side" },
              ]}
              selected={answers.side}
              onSelect={(v) => set({ side: v as "OFF" | "LEG" })}
              disabled={busy}
            />
          )}
          <Field label="Bowler name" value={bowler} onChangeText={setBowler} />
          <Choices
            label="Bowler"
            values={[
              { id: "PACE", name: "Pace" },
              { id: "SPIN", name: "Spin" },
              { id: "MACHINE", name: "Bowling machine" },
            ]}
            selected={answers.bowlerType}
            onSelect={(v) => set({ bowlerType: v as SetupAnswers["bowlerType"] })}
            disabled={busy}
          />
          <Choices
            label="Ball"
            values={[
              { id: "UNKNOWN", name: "Not sure" },
              { id: "LEATHER", name: "Leather" },
              { id: "TENNIS", name: "Tennis" },
            ]}
            selected={answers.ballType}
            onSelect={(v) => set({ ballType: v as SetupAnswers["ballType"] })}
            disabled={busy}
          />
          <Choices
            label="How was it filmed?"
            values={[
              { id: "TRIPOD_NETS", name: "Phone on a stand" },
              { id: "HIGH_FPS", name: "High frame rate" },
              { id: "HANDHELD", name: "Handheld" },
              { id: "BROADCAST", name: "TV or streamed clip" },
            ]}
            selected={answers.profile}
            onSelect={(v) => set({ profile: v as SetupAnswers["profile"] })}
            disabled={busy}
          />
          {!cameraNeedsYou && capture && (
            <>
              <Body size="callout">{captureSummary(capture)}</Body>
              <Button
                title={cameraOpen ? "Hide camera details" : "Change camera details"}
                disabled={busy}
                onPress={() => setCameraOpen(!cameraOpen)}
              />
            </>
          )}
          {metadata && (
            <Body size="caption">
              {metadata.width} × {metadata.height} · {metadata.fps.toFixed(2)} fps ·{" "}
              {metadata.durationSeconds.toFixed(1)} seconds. Times come from the video itself, so
              speeds don't rely on the frame rate alone.
            </Body>
          )}
          {quality?.canAnalyse &&
            quality.issues.map((issue) => (
              <Body key={issue.code} size="caption">
                {issue.message}
              </Body>
            ))}
          {capabilities && <Body size="caption">{capabilities.reason}</Body>}
        </View>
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
        <>
          <Button
            variant="primary"
            title="Analyse"
            disabled={!ready}
            onPress={() => void analyze()}
          />
          {!ready && (
            <Body size="caption">
              {hint ??
                (!metadata || !capabilities
                  ? "Checking the video…"
                  : !capabilities.available
                    ? capabilities.reason
                    : !capture
                      ? cameraNeedsYou
                        ? "Check the camera details above to analyse."
                        : "Checking the video…"
                      : "This video can't be analysed. See the note at the top.")}
            </Body>
          )}
        </>
      )}
      {marking && metadata && (
        <PitchMarker
          player={player}
          videoWidth={metadata.width}
          videoHeight={metadata.height}
          hand={hand}
          initial={points}
          onCancel={() => setMarking(false)}
          onSkip={() => {
            setPoints([]);
            setMarking(false);
          }}
          onDone={(p) => {
            setPoints(p);
            setMarking(false);
          }}
        />
      )}
    </Card>
  );
}
