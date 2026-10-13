import { DeliveryCutPreview } from "../cameraLink/DeliveryCutPreview";
import { CameraLinkPanel } from "../cameraLink/CameraLinkPanel";
import { auth } from "../../data/auth";
import { saveVideoToPhotos, exportVideo } from "../../data/photoExport";
import { randomUUID } from "expo-crypto";
import { CapturePanel } from "../capture/CapturePanel";
import { AnalysisSetup } from "../capture/AnalysisSetup";
import type { VideoDraft } from "../../data/videoDraftRepository";
import { useCallback, useRef, useState } from "react";
import { Alert, Pressable, View } from "react-native";
import { router, useFocusEffect, useLocalSearchParams } from "expo-router";
import { useEvent } from "expo";
import { useVideoPlayer, VideoView } from "expo-video";
import {
  evaluateAnalysis,
  reviewDelivery,
  decodeAnalysis,
  drills,
  type Delivery,
  type ReviewAction,
} from "@crick-routes/core/src/analysis";
import {
  Screen,
  Card,
  Body,
  Button,
  Field,
  Choices,
  ErrorText,
  ListRow,
  Row,
  SectionHeader,
  Tag,
  EmptyState,
} from "../../components/ui";
import { ConfidenceBadge } from "../../components/ConfidenceBadge";
import { aggregateLevel } from "../../components/confidence";
import { useTheme, withAlpha } from "../../design";
import { database } from "../../data/database";
import type { Session } from "../../data/sessionRepository";
import {
  pickJSON,
  shareJSON,
  pickVideo,
  deleteOwnedVideo,
} from "../../data/portableFiles";
import sample from "../../../../contract/fixtures/session-nets-pace-rhb.json";
const statusWords: Record<string, string> = {
  UPLOADED: "Saving didn't finish",
  QUEUED: "Analysis didn't finish",
  PROCESSING: "Analysis didn't finish",
  PARTIALLY_ANALYZED: "Partly analysed",
  COMPLETED: "Analysed",
  FAILED: "Analysis failed",
  LOW_CONFIDENCE: "Low confidence",
  INSUFFICIENT_DATA: "Too few balls to analyse",
};
export default function AnalysisScreen() {
  const { sessionId, deliveryId, batterId } = useLocalSearchParams<{
    sessionId?: string;
    deliveryId?: string;
    batterId?: string;
  }>();
  const [defaultHand, setDefaultHand] = useState<"RIGHT" | "LEFT">("RIGHT");
  const [analyzing, setAnalyzing] = useState(false);
  const [drafts, setDrafts] = useState<VideoDraft[]>([]),
    [pending, setPending] = useState<VideoDraft | null>(null);
  const [sessions, setSessions] = useState<Session[]>([]),
    [active, setActive] = useState<Session | null>(null),
    [error, setError] = useState(""),
    [busy, setBusy] = useState(false),
    [loading, setLoading] = useState(true),
    [delivery, setDelivery] = useState<string | null>(null),
    [drill, setDrill] = useState<string | null>(null),
    [players, setPlayers] = useState<{ id: string; name: string }[]>([]);
  const lock = useRef(false);
  const refresh = useCallback(() => {
    let live = true;
    database()
      .then(async (db) => ({
        sessions: await db.sessions.list(),
        preferences: await db.preferences.get(),
        drafts: await db.videoDrafts.list(),
        players: (await db.roster.get()).players,
      }))
      .then((v) => {
        if (live) {
          setSessions(v.sessions);
          if (sessionId) {
            const selected = v.sessions.find((s) => s.id === sessionId);
            if (selected) {
              setActive(selected);
              setDelivery(deliveryId ?? null);
            } else
              setError(
                "This linked practice session is no longer available on this phone.",
              );
          }
          setDefaultHand(v.preferences.defaultHand);
          setDrafts(
            v.drafts.filter((d) => !v.sessions.some((s) => s.id === d.id)),
          );
          setPlayers(v.players);
        }
      })
      .catch((e) => {
        if (live) setError(e.message);
      })
      .finally(() => {
        if (live) setLoading(false);
      });
    return () => {
      live = false;
    };
  }, [sessionId, deliveryId]);
  useFocusEffect(refresh);
  async function run(work: () => Promise<void>) {
    if (lock.current) return;
    lock.current = true;
    setBusy(true);
    setError("");
    try {
      await work();
    } catch (e) {
      setError(
        e instanceof Error ? e.message : "Unable to complete this action.",
      );
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }
  async function save(next: Session) {
    const saved = await (await database()).sessions.save(next);
    setActive(saved);
    setSessions((rows) => [saved, ...rows.filter((s) => s.id !== saved.id)]);
  }
  async function importData(value: unknown) {
    const wrapped =
      value && typeof value === "object" && "result" in value
        ? value.result
        : value;
    const result = decodeAnalysis(wrapped);
    const saved = await (
      await database()
    ).sessions.importResult(result, (await auth.get()).currentId ?? undefined);
    const linked = batterId
      ? await (await database()).sessions.save({ ...saved, batterId })
      : saved;
    setSessions((rows) => [linked, ...rows]);
    setActive(linked);
  }
  async function keepVideo(videoUri: string) {
    const draft = {
      id: randomUUID(),
      videoUri,
      createdAt: new Date().toISOString(),
      ownerAccountId: (await auth.get()).currentId ?? undefined,
    };
    await (await database()).videoDrafts.add(draft);
    setDrafts((rows) => [draft, ...rows]);
    setPending(draft);
  }
  const result = active ? evaluateAnalysis(active.result) : null,
    chosen = active?.result.deliveries.find((d) => d.id === delivery),
    chosenDrill = drills.find((d) => d.id === drill);
  function review(action: ReviewAction) {
    if (active && chosen)
      void run(() =>
        save({
          ...active,
          result: reviewDelivery(active.result, chosen.id, action),
        }),
      );
  }
  return (
    <Screen title="Analysis">
      <ErrorText message={error} />
      {busy && <Body>Saving…</Body>}
      {active && result ? (
        <>
          <Button
            variant="quiet"
            icon="chevronLeft"
            title="All sessions"
            disabled={busy}
            onPress={() => {
              setActive(null);
              setDelivery(null);
              setDrill(null);
            }}
          />
          <Card title={active.title} micro={statusWords[active.result.status] ?? "Session"}>
            <Row>
              {active.result.engine.isSimulated && <Tag kind="simulated" />}
              <ConfidenceBadge
                level={aggregateLevel(result.usableDeliveries, active.result.overallConfidence)}
                sampleSize={result.usableDeliveries}
                simulated={active.result.engine.isSimulated}
              />
            </Row>
            <Body size="callout">
              {active.result.engine.isSimulated
                ? "Example data from the simulated engine, not your batting."
                : "Analysed on this phone (" + active.result.engine.id + ")."}
            </Body>
            <Body size="caption">
              {new Date(active.result.createdAt).toLocaleString()} ·{" "}
              {result.usableDeliveries} usable deliveries ·{" "}
              {active.result.input.fps} fps
            </Body>
            {active.result.warnings.map((w, i) => (
              <Body key={i} tone="warning" size="callout">
                {w.message}
              </Body>
            ))}
            <Choices
              label="Link to player"
              values={[{ id: "", name: "Unlinked" }, ...players]}
              selected={active.batterId ?? ""}
              disabled={busy}
              onSelect={(id) =>
                void run(() => save({ ...active, batterId: id || undefined }))
              }
            />
            <Button
              icon="share"
              title="Export analysis JSON"
              disabled={busy}
              onPress={() =>
                void run(() => shareJSON(active.id, active.result))
              }
            />
            <Button
              title={
                active.videoUri
                  ? "Replace local video"
                  : "Attach matching video"
              }
              disabled={busy}
              onPress={() =>
                void run(async () => {
                  const uri = await pickVideo();
                  if (!uri) return;
                  try {
                    await save({ ...active, videoUri: uri });
                  } catch (e) {
                    deleteOwnedVideo(uri);
                    throw e;
                  }
                  if (active.videoUri) deleteOwnedVideo(active.videoUri);
                })
              }
            />
            <Body>
              Attached videos stay on this phone. Use a new video session to run
              analysis; attaching a video here preserves the existing
              measurements.
            </Body>
          </Card>
          {active.videoUri && (
            <>
              <Button
                icon="camera"
                title="Save video to Photos"
                disabled={busy}
                onPress={() =>
                  void run(() => saveVideoToPhotos(active.videoUri!))
                }
              />
              <DeliveryCutPreview
                result={active.result}
                durationSeconds={active.result.input.durationSeconds}
                videoUri={active.videoUri}
              />
              <Button
                icon="share"
                title="Export video"
                disabled={busy}
                onPress={() => void run(() => exportVideo(active.videoUri!))}
              />
            </>
          )}
          {active.videoUri && (
            <Playback
              key={active.videoUri}
              uri={active.videoUri}
              delivery={chosen}
            />
          )}
          {chosen ? (
            <ReviewCard
              key={chosen.id}
              delivery={chosen}
              busy={busy}
              review={review}
              close={() => setDelivery(null)}
            />
          ) : null}
          <Card title="Pitch map">
            <Body size="callout">
              Off side is shown on the right for both batting hands. Tap a point
              to review the delivery. Hollow points are low confidence.
            </Body>
            <PitchMap
              deliveries={active.result.deliveries}
              selected={chosen?.id}
              select={setDelivery}
            />
          </Card>
          <Card title="Skills">
            {result.metrics.map((m) => (
              <Card key={m.id} title={m.title}>
                {m.status === "measured" ? (
                  <>
                    <Body>
                      {m.score === null
                        ? m.distribution
                            ?.map((d) => `${d.direction} ${d.percent}%`)
                            .join(" · ")
                        : `${m.score}/100`}{" "}
                      · {m.sampleSize} balls · {m.confidence?.toLowerCase()}{" "}
                      confidence
                    </Body>
                    <Body>{m.observation}</Body>
                    <Body>{m.howCalculated}</Body>
                    {m.evidenceIds?.length ? (
                      <Button
                        title={`Review evidence (${m.evidenceIds.length} balls)`}
                        onPress={() => setDelivery(m.evidenceIds![0])}
                      />
                    ) : null}
                  </>
                ) : (
                  <Body>
                    {m.status === "notMeasurable"
                      ? `Not measurable: ${m.missing.join(", ")}.`
                      : `Need ${m.need} clear deliveries; have ${m.sampleSize}.`}
                  </Body>
                )}
                {m.drillIds.map((id) => (
                  <Button
                    key={id}
                    title={drills.find((d) => d.id === id)?.title ?? id}
                    onPress={() => setDrill(id)}
                  />
                ))}
              </Card>
            ))}
          </Card>
          <Card title="Patterns">
            {result.patterns
              .filter((p) => p.status === "detected")
              .map((p) => (
                <Card key={p.id} title={p.title}>
                  <Body>{p.observation}</Body>
                  <Body>{p.interpretation}</Body>
                  <Body>{p.impact}</Body>
                  <Body>{p.recommendation}</Body>
                  <Body>
                    {p.sampleSize} balls · {p.confidence.toLowerCase()}{" "}
                    confidence
                  </Body>
                  {p.evidenceIds[0] && (
                    <Button
                      title="Review pattern evidence"
                      onPress={() => setDelivery(p.evidenceIds[0])}
                    />
                  )}
                  <Button
                    title={p.drill?.title ?? "Drill"}
                    onPress={() => setDrill(p.drill?.id ?? null)}
                  />
                </Card>
              ))}
            {!result.patterns.some((p) => p.status === "detected") && (
              <Body>
                No supported pattern detected. Missing measurements are not
                treated as successful deliveries.
              </Body>
            )}
          </Card>
          {chosenDrill && (
            <Card title={chosenDrill.title}>
              <Body>{chosenDrill.why}</Body>
              <Body>{chosenDrill.setup}</Body>
              {chosenDrill.steps.map((step, i) => (
                <Body key={i}>
                  {i + 1}. {step}
                </Body>
              ))}
              <Body>Target: {chosenDrill.target}</Body>
              <Body>Track: {chosenDrill.track.join(" · ")}</Body>
              <Button variant="quiet" title="Close drill" onPress={() => setDrill(null)} />
            </Card>
          )}
          <Card title="Review deck">
            {active.result.deliveries.map((d) => (
              <ListRow
                key={d.id}
                icon="ball"
                title={`Ball ${d.index} · ${words(d.shot?.type?.value) || "Unknown shot"}`}
                caption={words(d.reviewState)}
                onPress={() => setDelivery(d.id)}
              />
            ))}
          </Card>
          <Button
            variant="destructive"
            title="Delete session"
            disabled={busy}
            onPress={() =>
              Alert.alert(
                "Delete this session?",
                "The saved analysis and attached video will be removed from this app.",
                [
                  { text: "Cancel", style: "cancel" },
                  {
                    text: "Delete",
                    style: "destructive",
                    onPress: () =>
                      void run(async () => {
                        await (
                          await database()
                        ).sessions.remove(active.id, active.revision);
                        setSessions((rows) =>
                          rows.filter((s) => s.id !== active.id),
                        );
                        setActive(null);
                        if (active.videoUri) deleteOwnedVideo(active.videoUri);
                      }),
                  },
                ],
              )
            }
          />
        </>
      ) : (
        <>
          <SectionHeader title="New session" />
          <CapturePanel
            onVideo={async (uri) => {
              await keepVideo(uri);
              try {
                if ((await (await database()).preferences.get()).autoSavePhotos)
                  await saveVideoToPhotos(uri);
              } catch (e) {
                setError(
                  `Video kept in the app. ${e instanceof Error ? e.message : "Saving to Photos failed."}`,
                );
              }
            }}
          />
          <Button
            variant={drafts.length ? "secondary" : "primary"}
            icon="plus"
            title="Import video for analysis"
            disabled={busy || analyzing}
            onPress={() =>
              void run(async () => {
                const uri = await pickVideo();
                if (uri) await keepVideo(uri);
              })
            }
          />
          {drafts.map((d) => (
            <Button
              key={d.id}
              title={`Continue video · ${new Date(d.createdAt).toLocaleString()}`}
              selected={d.id === pending?.id}
              disabled={analyzing}
              onPress={() => setPending(d)}
            />
          ))}
          {pending && (
            <>
              <AnalysisSetup
                key={pending.id}
                defaultHand={defaultHand}
                sessionId={pending.id}
                videoUri={pending.videoUri}
                onBusyChange={setAnalyzing}
                onResult={async (result) => {
                  const db = await database();
                  const saved = await db.sessions.save({
                    id: pending.id,
                    revision: 0,
                    ownerAccountId: pending.ownerAccountId,
                    batterId,
                    title: `${result.context.mode} · ${new Date(result.createdAt).toLocaleDateString()}`,
                    result,
                    videoUri: pending.videoUri,
                  });
                  setSessions((rows) => [saved, ...rows]);
                  setActive(saved);
                  setDrafts((rows) => rows.filter((d) => d.id !== pending.id));
                  setPending(null);
                  await db.videoDrafts.remove(pending.id);
                }}
              />
              <Button
                variant="destructive"
                title="Delete pending video"
                disabled={busy || analyzing}
                onPress={() =>
                  Alert.alert(
                    "Delete this recording?",
                    "This removes the saved video from this app.",
                    [
                      { text: "Cancel", style: "cancel" },
                      {
                        text: "Delete",
                        style: "destructive",
                        onPress: () =>
                          void run(async () => {
                            await (
                              await database()
                            ).videoDrafts.remove(pending.id);
                            deleteOwnedVideo(pending.videoUri);
                            setDrafts((rows) =>
                              rows.filter((d) => d.id !== pending.id),
                            );
                            setPending(null);
                          }),
                      },
                    ],
                  )
                }
              />
            </>
          )}
          {!analyzing && <CameraLinkPanel onVideo={keepVideo} />}
          <Card title="Your sessions">
            <Body>
              Import analysis JSON exported by the existing app. Review labels,
              metrics and evidence remain connected.
            </Body>
            <Button
              title="Import saved analysis"
              disabled={busy}
              onPress={() =>
                void run(async () => {
                  const value = await pickJSON();
                  if (value) await importData(value);
                })
              }
            />
            <Button
              title="Open simulated example"
              disabled={busy}
              onPress={() =>
                void run(async () => {
                  const existing = sessions.find(
                    (s) => s.id === sample.sessionId,
                  );
                  if (existing) setActive(existing);
                  else await importData(sample);
                })
              }
            />
          </Card>
          <SectionHeader
            title="Sessions"
            trailing={sessions.length ? `${sessions.length} on this phone` : undefined}
          />
          {loading ? (
            <Body>Loading sessions…</Body>
          ) : sessions.length ? (
            sessions.map((s) => (
              <ListRow
                key={s.id}
                icon="ball"
                title={s.title}
                caption={`${new Date(s.result.createdAt).toLocaleDateString(undefined, { day: "numeric", month: "short" })} · ${s.result.deliveries.length} balls · ${statusWords[s.result.status] ?? ""}`}
                trailing={s.result.engine.isSimulated ? <Tag kind="simulated" /> : undefined}
                onPress={() => setActive(s)}
              />
            ))
          ) : (
            <EmptyState
              title="No net sessions yet"
              message="Record or import a video above. Set the phone up side-on for technique or behind the bowler for the pitch map."
            />
          )}
          <SectionHeader title="Tools" />
          <ListRow
            icon="speed"
            title="Live bowling speed camera"
            caption="Beta · needs calibration"
            onPress={() => router.push("/live-capture")}
          />
          <Card title="Capture and live analysis">
            <Body>
              The native camera and processing adapters are still being
              migrated. Existing analysis files can be reviewed here; automatic
              analysis of new footage is not yet available.
            </Body>
          </Card>
        </>
      )}
    </Screen>
  );
}
function Playback({ uri, delivery }: { uri: string; delivery?: Delivery }) {
  const player = useVideoPlayer(uri);
  const { error } = useEvent(player, "statusChange", { status: player.status });
  return (
    <Card title="Local video">
      <VideoView
        player={player}
        style={{ width: "100%", height: 230 }}
        nativeControls
        fullscreenOptions={{ enable: true }}
      />
      <ErrorText message={error?.message ?? ""} />
      {delivery && (
        <Button
          title={`Play ball ${delivery.index} from ${delivery.timing.start.toFixed(1)}s`}
          onPress={() => {
            player.seekBy(delivery.timing.start - player.currentTime);
            player.play();
          }}
        />
      )}
    </Card>
  );
}
function PitchMap({
  deliveries,
  selected,
  select,
}: {
  deliveries: Delivery[];
  selected?: string;
  select: (id: string) => void;
}) {
  const t = useTheme(),
    c = t.color;
  const points = deliveries.filter(
    (d) => d.reviewState !== "REJECTED" && d.ball?.pitch,
  );
  const low = points.filter((d) => d.ball!.pitch!.confidence < 0.6).length;
  return (
    <View
      accessible={false}
      accessibilityLabel={`Pitch map, ${points.length} deliveries${low ? `, ${low} low confidence` : ""}`}
      style={{
        height: 300,
        backgroundColor: c.turf,
        borderRadius: t.radius.control,
        overflow: "hidden",
        alignItems: "center",
      }}
    >
      {/* The strip, batter's stumps at the top, as on TV. */}
      <View
        style={{
          position: "absolute",
          top: 8,
          bottom: 8,
          width: "34%",
          backgroundColor: c.pitch,
          borderRadius: 4,
        }}
      >
        {[0.08, 0.92].map((y) => (
          <View
            key={y}
            style={{
              position: "absolute",
              top: `${y * 100}%`,
              left: 0,
              right: 0,
              height: 2,
              backgroundColor: c.chalk,
              opacity: 0.8,
            }}
          />
        ))}
      </View>
      {points.map((d) => {
        const p = d.ball!.pitch!,
          lowConfidence = p.confidence < 0.6,
          isSelected = d.id === selected;
        return (
          <Pressable
            key={d.id}
            accessibilityRole="button"
            accessibilityLabel={`Ball ${d.index}${lowConfidence ? ", low confidence" : ""}. Review this delivery`}
            accessibilityState={{ selected: isSelected }}
            hitSlop={6}
            onPress={() => select(d.id)}
            style={{
              position: "absolute",
              left: `${Math.max(0, Math.min(88, ((p.value.x + 1.5) / 3) * 88))}%`,
              top: `${Math.max(0, Math.min(84, (1 - p.value.y / 20.12) * 84))}%`,
              width: 36,
              height: 36,
              alignItems: "center",
              justifyContent: "center",
            }}
          >
            <View
              style={{
                width: isSelected ? 16 : 12,
                height: isSelected ? 16 : 12,
                borderRadius: 8,
                backgroundColor: lowConfidence
                  ? "transparent"
                  : isSelected
                    ? c.accent
                    : c.chalk,
                borderWidth: 2,
                borderColor: isSelected ? (t.dark ? c.accent : c.textPrimary) : c.chalk,
                opacity: lowConfidence ? 0.6 : 1,
              }}
            />
            {isSelected && (
              <View
                style={{
                  position: "absolute",
                  width: 26,
                  height: 26,
                  borderRadius: 13,
                  borderWidth: 2,
                  borderColor: withAlpha(c.accent, 0.5),
                }}
              />
            )}
          </Pressable>
        );
      })}
    </View>
  );
}

/** COVER_DRIVE / NEEDS_REVIEW read as words. */
function words(id?: string | null) {
  if (!id) return "";
  const w = id.replace(/_/g, " ").toLowerCase();
  return w.charAt(0).toUpperCase() + w.slice(1);
}
function ReviewCard({
  delivery: d,
  busy,
  review,
  close,
}: {
  delivery: Delivery;
  busy: boolean;
  review: (a: ReviewAction) => void;
  close: () => void;
}) {
  const [shot, setShot] = useState(""),
    [quality, setQuality] = useState(""),
    [runs, setRuns] = useState("");
  return (
    <Card title={`Review ball ${d.index}`}>
      <Body>
        {d.shot?.type?.value ?? "Unknown shot"} ·{" "}
        {d.contact?.quality?.value ?? "Unknown contact"} ·{" "}
        {Math.round(d.overallConfidence * 100)}% confidence
      </Body>
      <Choices
        label="Correct shot"
        values={[
          "LEAVE",
          "FORWARD_DEFENCE",
          "BACK_DEFENCE",
          "COVER_DRIVE",
          "STRAIGHT_DRIVE",
          "ON_DRIVE",
          "SQUARE_DRIVE",
          "BACK_FOOT_PUNCH",
          "CUT",
          "LATE_CUT",
          "PULL",
          "HOOK",
          "FLICK",
          "GLANCE",
          "SWEEP",
          "REVERSE_SWEEP",
          "LOFTED_DRIVE",
          "OTHER",
        ].map((id) => ({ id, name: id.replaceAll("_", " ").toLowerCase() }))}
        selected={shot}
        onSelect={setShot}
      />
      <Choices
        label="Correct contact"
        values={[
          "MIDDLED",
          "THICK_EDGE",
          "THIN_EDGE",
          "BEATEN",
          "PADS",
          "NO_CONTACT",
        ].map((id) => ({ id, name: id.replaceAll("_", " ").toLowerCase() }))}
        selected={quality}
        onSelect={setQuality}
      />
      <Field
        label="Label runs (optional)"
        value={runs}
        onChangeText={setRuns}
        maxLength={2}
      />
      <Button
        title="Save corrections"
        disabled={busy}
        onPress={() =>
          review({
            type: "correct",
            shotType: shot
              ? (shot as NonNullable<
                  NonNullable<Delivery["shot"]>["type"]
                >["value"])
              : undefined,
            contactQuality: quality
              ? (quality as NonNullable<
                  NonNullable<Delivery["contact"]>["quality"]
                >["value"])
              : undefined,
            runs: runs === "" ? undefined : Number(runs),
          })
        }
      />
      <Button
        variant="primary"
        icon="check"
        title="Looks right"
        disabled={busy}
        onPress={() => review({ type: "confirm" })}
      />
      <Button
        title="Not a delivery"
        disabled={busy}
        onPress={() => review({ type: "reject" })}
      />
      <Button variant="quiet" title="Close review" onPress={close} />
    </Card>
  );
}
