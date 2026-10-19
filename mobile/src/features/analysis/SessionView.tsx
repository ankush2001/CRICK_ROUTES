import { useEffect, useState } from "react";
import { Alert, Pressable, ScrollView, Text, View } from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { useEvent } from "expo";
import { useVideoPlayer, VideoView } from "expo-video";
import {
  drills,
  evaluateAnalysis,
  reviewDelivery,
  type Delivery,
  type ReviewAction,
} from "@crick-routes/core/src/analysis";
import {
  Body,
  Button,
  Card,
  Choices,
  Disclosure,
  ErrorText,
  IconButton,
  ListRow,
  MicroLabel,
  Row,
  Segmented,
  Tag,
  EmptyState,
  wholeWords,
} from "../../components/ui";
import { Sheet } from "../../components/Sheet";
import { ConfidenceBadge } from "../../components/ConfidenceBadge";
import { aggregateLevel, type ConfidenceLevel } from "../../components/confidence";
import { ContactMarker, contactKind } from "../../components/ContactMarker";
import { announce } from "../../components/a11y";
import { useTheme, humanDateLong, sessionTitle } from "../../design";
import type { Session } from "../../data/sessionRepository";
import { saveVideoToPhotos, exportVideo } from "../../data/photoExport";
import { shareJSON, pickVideo, deleteOwnedVideo } from "../../data/portableFiles";
import { DeliveryCutPreview } from "../cameraLink/DeliveryCutPreview";
import { PitchMap } from "./PitchMap";
import { ReviewSheet } from "./ReviewSheet";
import { deliverySummary, movementSummary, statusWords, words } from "./analysisWords";

type Segment = "pitch" | "deliveries" | "skills";
type Reel = { title: string; ids: string[] } | null;

/**
 * One analysed session (docs/UI_DIRECTION.md §4 Analysis): header, sticky video with the ball
 * strip, insights with "Watch the N balls", then Pitch map · Deliveries · Skills. Export, delete
 * and the video tools live in the session's More sheet, not as buttons in the page.
 */
export function SessionView({
  session: active,
  players,
  busy,
  initialDelivery,
  run,
  save,
  onBack,
  onDeleted,
}: {
  session: Session;
  players: { id: string; name: string }[];
  busy: boolean;
  initialDelivery?: string | null;
  run: (work: () => Promise<void>) => Promise<void>;
  save: (next: Session) => Promise<void>;
  onBack: () => void;
  onDeleted: () => Promise<void>;
}) {
  const t = useTheme(),
    c = t.color;
  const result = evaluateAnalysis(active.result),
    simulated = active.result.engine.isSimulated,
    all = active.result.deliveries;
  const [selected, setSelected] = useState<string | null>(initialDelivery ?? null),
    [reviewing, setReviewing] = useState<string | null>(null),
    [reel, setReel] = useState<Reel>(null),
    [segment, setSegment] = useState<Segment>("pitch"),
    [drill, setDrill] = useState<string | null>(null),
    [more, setMore] = useState(false),
    [play, setPlay] = useState<{ id: string; at: number } | null>(null);
  const order = reel ? reel.ids : all.map((d) => d.id),
    at = reviewing ? order.indexOf(reviewing) : -1,
    reviewed = all.find((d) => d.id === reviewing) ?? null,
    current = all.find((d) => d.id === selected) ?? null,
    chosenDrill = drills.find((d) => d.id === drill);
  const choose = (id: string, andPlay = true) => {
    setSelected(id);
    const d = all.find((x) => x.id === id);
    if (d && andPlay && active.videoUri) setPlay({ id, at: d.timing.start });
  };
  const openReview = (id: string) => {
    choose(id, false);
    setReviewing(id);
  };
  const watch = (title: string, ids: string[]) => {
    if (!ids.length) return;
    setReel({ title, ids });
    choose(ids[0]!);
    announce(`${title}: ${ids.length} ${ids.length === 1 ? "ball" : "balls"}. Ball 1.`);
  };
  function review(action: ReviewAction) {
    if (!reviewed) return;
    void run(() => save({ ...active, result: reviewDelivery(active.result, reviewed.id, action) }));
    // Move on to the next ball, as a reviewer at the nets would.
    const next = order[at + 1];
    if (next) openReview(next);
    else setReviewing(null);
  }
  const insights = result.patterns.filter((p) => p.status === "detected");
  const movement = movementSummary(all);
  const level = aggregateLevel(result.usableDeliveries, active.result.overallConfidence);
  return (
    <SafeAreaView edges={["top", "left", "right"]} style={{ flex: 1, backgroundColor: c.background }}>
      <ScrollView
        stickyHeaderIndices={[1]}
        contentContainerStyle={{ paddingBottom: t.space.xxl }}
        keyboardShouldPersistTaps="handled"
      >
        <View style={{ flexDirection: "row", alignItems: "center", gap: t.space.xs, padding: t.space.m, paddingBottom: t.space.xs }}>
          <IconButton icon="chevronLeft" label="All sessions" disabled={busy} onPress={onBack} />
          <Text
        {...wholeWords}
            accessibilityRole="header"
            numberOfLines={2}
            style={[t.type.headline, { color: c.textPrimary, flex: 1, textAlign: "center" }]}
          >
            {sessionTitle(active.title, active.result.context.mode, active.result.createdAt)}
          </Text>
          <IconButton icon="more" text="More" label="More session options" hint="Choose the batter, attach or export the video, or delete this session" onPress={() => setMore(true)} />
        </View>
        {/* Sticky: the video and the ball strip stay in view while you scroll the analysis. */}
        <View style={{ backgroundColor: c.background, paddingHorizontal: t.space.m, paddingBottom: t.space.xs, gap: t.space.xs }}>
          {active.videoUri ? (
            <Playback key={active.videoUri} uri={active.videoUri} request={play} />
          ) : (
            <View
              style={{
                height: 72,
                borderRadius: t.radius.control,
                backgroundColor: c.surface,
                borderWidth: 1,
                borderColor: c.stroke,
                alignItems: "center",
                justifyContent: "center",
                paddingHorizontal: t.space.m,
              }}
            >
              <Body size="callout">No video on this phone for this session. Attach one from Session options.</Body>
            </View>
          )}
          <BallStrip
            deliveries={all}
            selected={selected}
            inReel={reel ? (id) => reel.ids.includes(id) : undefined}
            onSelect={choose}
          />
          {reel ? (
            <Row stackWhenLarge style={{ justifyContent: "space-between" }}>
              <Text {...wholeWords} style={[t.type.caption, { color: c.textPrimary, fontWeight: "600", flexShrink: 1 }]}>
                {`${reel.title} · ball ${Math.max(1, reel.ids.indexOf(selected ?? "") + 1)} of ${reel.ids.length}`}
              </Text>
              <Row stackWhenLarge>
                <Button
                  title="Next ball"
                  disabled={reel.ids.indexOf(selected ?? "") >= reel.ids.length - 1}
                  onPress={() => choose(reel.ids[reel.ids.indexOf(selected ?? "") + 1]!)}
                />
                <Button variant="quiet" title="Done" onPress={() => setReel(null)} />
              </Row>
            </Row>
          ) : current ? (
            <Row stackWhenLarge style={{ justifyContent: "space-between", flexWrap: "nowrap" }}>
              <Text {...wholeWords} numberOfLines={2} style={[t.type.caption, { color: c.textPrimary, flex: 1 }]}>
                {deliverySummary(current)}
              </Text>
              <Button title="Review" onPress={() => openReview(current.id)} />
            </Row>
          ) : null}
        </View>
        <View style={{ paddingHorizontal: t.space.m, gap: t.space.m }}>
          <Card micro={statusWords[active.result.status] ?? "Session"} title={`${result.usableDeliveries} ${result.usableDeliveries === 1 ? "ball" : "balls"} analysed`}>
            <Row>
              {simulated && <Tag kind="simulated" />}
              <ConfidenceBadge level={level} sampleSize={result.usableDeliveries} simulated={simulated} />
            </Row>
            <Body size="callout">
              {simulated
                ? "Example data from the simulated engine, not your batting."
                : `Analysed on this phone · ${humanDateLong(active.result.createdAt)}`}
            </Body>
            {/* The per-ball reasons and this count say what BATTER_NOT_VISIBLE says, ball by ball. */}
            {active.result.warnings
              .filter((w) => !(movement && w.code === "BATTER_NOT_VISIBLE"))
              .map((w, i) => (
                <Body key={i} tone="warning" size="callout">
                  {w.message}
                </Body>
              ))}
            {movement && (
              <>
                <Body tone="primary" size="callout">{movement.text}</Body>
                <Button
                  variant="secondary"
                  icon="play"
                  title={`Watch the ${movement.gapIds.length} ${movement.gapIds.length === 1 ? "ball" : "balls"} without body movement`}
                  onPress={() => watch("No body movement", movement.gapIds)}
                />
              </>
            )}
          </Card>
          <InsightCards insights={insights} simulated={simulated} onWatch={watch} onDrill={setDrill} />
          <Segmented
            label="Analysis view"
            values={[
              { id: "pitch", name: "Pitch map" },
              { id: "deliveries", name: "Deliveries" },
              { id: "skills", name: "Skills" },
            ]}
            selected={segment}
            onSelect={setSegment}
          />
          {segment === "pitch" && (
            <View style={{ gap: t.space.xs }}>
              <PitchMap
                deliveries={all}
                selected={selected ?? undefined}
                select={(id) => choose(id, false)}
                open={openReview}
                dimmed={reel ? (id) => !reel.ids.includes(id) : undefined}
              />
              <Body size="caption">
                Batter’s stumps at the top, off side on the right. Shape shows contact; hollow means low confidence. Tap a ball, tap again to review.
              </Body>
            </View>
          )}
          {segment === "deliveries" && (
            <View style={{ gap: t.space.xs }}>
              {all.map((d) => (
                <ListRow
                  key={d.id}
                  leading={
                    <View style={{ width: 40, alignItems: "center" }}>
                      <ContactMarker kind={contactKind(d.contact?.quality?.value)} low={d.overallConfidence < 0.6} size={20} />
                    </View>
                  }
                  title={`Ball ${d.index} · ${words(d.shot?.type?.value) || "Shot not measured"}`}
                  caption={deliverySummary(d).split(" · ").slice(2).join(" · ")}
                  accessibilityLabel={deliverySummary(d)}
                  onPress={() => openReview(d.id)}
                />
              ))}
            </View>
          )}
          {segment === "skills" && (
            <Skills metrics={result.metrics} simulated={simulated} onWatch={watch} onDrill={setDrill} />
          )}
        </View>
      </ScrollView>
      <ReviewSheet
        delivery={reviewed}
        position={reel ? `${reel.title} ${at + 1} of ${order.length}` : `${at + 1} of ${order.length}`}
        busy={busy}
        simulated={simulated}
        review={review}
        onClose={() => setReviewing(null)}
        onPrevious={at > 0 ? () => openReview(order[at - 1]!) : undefined}
        onNext={at >= 0 && at < order.length - 1 ? () => openReview(order[at + 1]!) : undefined}
        onPlay={
          active.videoUri && reviewed
            ? () => {
                setReviewing(null);
                choose(reviewed.id);
              }
            : undefined
        }
      />
      <Sheet visible={!!chosenDrill} title={chosenDrill?.title ?? "Drill"} onClose={() => setDrill(null)}>
        {chosenDrill && (
          <>
            <Body>{chosenDrill.why}</Body>
            <MicroLabel>Set up</MicroLabel>
            <Body>{chosenDrill.setup}</Body>
            <MicroLabel>Steps</MicroLabel>
            {chosenDrill.steps.map((step, i) => (
              <Body key={i} tone="primary">{`${i + 1}. ${step}`}</Body>
            ))}
            <MicroLabel>Target</MicroLabel>
            <Body>{chosenDrill.target}</Body>
            <Body size="caption">{`Track: ${chosenDrill.track.join(" · ")}`}</Body>
          </>
        )}
      </Sheet>
      <Sheet visible={more} title="Session options" onClose={() => setMore(false)}>
        <Choices
          label="Whose batting is this?"
          values={[{ id: "", name: "Not linked" }, ...players]}
          selected={active.batterId ?? ""}
          disabled={busy}
          onSelect={(id) => void run(() => save({ ...active, batterId: id || undefined }))}
        />
        <Body size="caption">
          Linking a player puts this session in their practice progress and next to their match record on Home.
        </Body>
        <Button
          icon="camera"
          title={active.videoUri ? "Replace the video" : "Attach the video"}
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
        <Body size="caption">The video stays on this phone. Attaching one keeps the existing measurements.</Body>
        {active.videoUri && (
          <>
            <Button icon="camera" title="Save video to Photos" disabled={busy} onPress={() => void run(() => saveVideoToPhotos(active.videoUri!))} />
            <Button icon="share" title="Export video" disabled={busy} onPress={() => void run(() => exportVideo(active.videoUri!))} />
            <DeliveryCutPreview
              result={active.result}
              durationSeconds={active.result.input.durationSeconds}
              videoUri={active.videoUri}
            />
          </>
        )}
        <Button icon="share" title="Export analysis file" disabled={busy} onPress={() => void run(() => shareJSON(active.id, active.result))} />
        <Button
          variant="destructive"
          title="Delete session"
          disabled={busy}
          onPress={() =>
            Alert.alert(
              "Delete this session?",
              "The analysis and its video will be removed from this phone.",
              [
                { text: "Cancel", style: "cancel" },
                {
                  text: "Delete",
                  style: "destructive",
                  onPress: () => {
                    setMore(false);
                    void onDeleted();
                  },
                },
              ],
            )
          }
        />
      </Sheet>
    </SafeAreaView>
  );
}

function Playback({ uri, request }: { uri: string; request: { id: string; at: number } | null }) {
  const player = useVideoPlayer(uri);
  const { error } = useEvent(player, "statusChange", { status: player.status });
  useEffect(() => {
    if (!request) return;
    player.seekBy(request.at - player.currentTime);
    player.play();
  }, [request, player]);
  return (
    <View style={{ gap: 4 }}>
      <VideoView
        player={player}
        style={{ width: "100%", height: 210, borderRadius: 14 }}
        nativeControls
        fullscreenOptions={{ enable: true }}
      />
      <ErrorText message={error?.message ?? ""} />
    </View>
  );
}

/** One tick per delivery: contact shape, number, the selected ball in volt. Tap to jump. */
function BallStrip({
  deliveries,
  selected,
  inReel,
  onSelect,
}: {
  deliveries: Delivery[];
  selected: string | null;
  inReel?: (id: string) => boolean;
  onSelect: (id: string) => void;
}) {
  const t = useTheme(),
    c = t.color;
  if (!deliveries.length) return null;
  return (
    <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 6 }}>
      {deliveries.map((d) => {
        const on = d.id === selected,
          out = inReel ? !inReel(d.id) : false;
        return (
          <Pressable
            key={d.id}
            accessibilityRole="button"
            accessibilityLabel={deliverySummary(d)}
            accessibilityState={{ selected: on }}
            onPress={() => onSelect(d.id)}
            style={{
              width: 44,
              height: 52,
              borderRadius: 12,
              alignItems: "center",
              justifyContent: "center",
              gap: 2,
              backgroundColor: on ? c.surfaceHigh : c.surface,
              borderWidth: on ? 2 : 1,
              borderColor: on ? c.accent : c.stroke,
              opacity: out ? 0.35 : d.reviewState === "REJECTED" ? 0.5 : 1,
            }}
          >
            <ContactMarker kind={contactKind(d.contact?.quality?.value)} low={d.overallConfidence < 0.6} size={14} />
            <Text {...wholeWords} style={[t.type.caption, { color: c.textPrimary, fontWeight: "700" }]}>{d.index}</Text>
          </Pressable>
        );
      })}
    </ScrollView>
  );
}

type Insight = ReturnType<typeof evaluateAnalysis>["patterns"][number];

function InsightCards({
  insights,
  simulated,
  onWatch,
  onDrill,
}: {
  insights: Insight[];
  simulated: boolean;
  onWatch: (title: string, ids: string[]) => void;
  onDrill: (id: string | null) => void;
}) {
  const t = useTheme();
  if (!insights.length)
    return (
      <Card micro="Insights">
        <Body size="callout">
          Nothing stood out in this session. Balls the camera couldn’t measure aren’t counted as good ones.
        </Body>
      </Card>
    );
  return (
    <View style={{ gap: t.space.s }}>
      {insights.map((p, i) => {
        const focus = p.kind === "FOCUS_AREA";
        return (
          <Card
            key={p.id}
            micro={focus ? "Focus area" : "Strength"}
            microColor={focus ? t.color.warning : t.color.boundary}
            title={p.title}
          >
            <ConfidenceBadge level={p.confidence.toLowerCase() as ConfidenceLevel} sampleSize={p.sampleSize} simulated={simulated} />
            <Body size="callout">{p.observation}</Body>
            {!!p.recommendation && <Body size="callout" tone="primary">{p.recommendation}</Body>}
            {p.evidenceIds.length > 0 && (
              <Button
                variant={i === 0 ? "primary" : "secondary"}
                icon="play"
                title={`Watch the ${p.evidenceIds.length} ${p.evidenceIds.length === 1 ? "ball" : "balls"}`}
                onPress={() => onWatch(p.title, p.evidenceIds)}
              />
            )}
            {!!p.drill && (
              <Button variant="quiet" title={`Drill: ${p.drill.title}`} onPress={() => onDrill(p.drill?.id ?? null)} />
            )}
          </Card>
        );
      })}
    </View>
  );
}

type Metric = ReturnType<typeof evaluateAnalysis>["metrics"][number];

function Skills({
  metrics,
  simulated,
  onWatch,
  onDrill,
}: {
  metrics: Metric[];
  simulated: boolean;
  onWatch: (title: string, ids: string[]) => void;
  onDrill: (id: string | null) => void;
}) {
  const t = useTheme();
  if (!metrics.length) return <EmptyState art="gauge" title="No skills measured" message="This session has no measurements to show." />;
  return (
    <View style={{ gap: t.space.s }}>
      {metrics.map((m) => (
        <SkillCard key={m.id} m={m} simulated={simulated} onWatch={onWatch} onDrill={onDrill} />
      ))}
    </View>
  );
}

function SkillCard({
  m,
  simulated,
  onWatch,
  onDrill,
}: {
  m: Metric;
  simulated: boolean;
  onWatch: (title: string, ids: string[]) => void;
  onDrill: (id: string | null) => void;
}) {
  const t = useTheme();
  const [how, setHow] = useState(false);
  const measured = m.status === "measured";
  return (
    <Card title={m.title}>
      {measured ? (
        <>
          <Row style={{ alignItems: "baseline" }}>
            <Text {...wholeWords} maxFontSizeMultiplier={1.3} style={[t.type.display, { color: t.color.textPrimary }]}>
              {m.score === null
                ? m.distribution?.[0]
                  ? `${m.distribution[0].percent}%`
                  : "—"
                : `${m.score}`}
            </Text>
            <Text {...wholeWords} style={[t.type.callout, { color: t.color.textSecondary }]}>
              {m.score === null ? words(m.distribution?.[0]?.direction) : "out of 100"}
            </Text>
          </Row>
          {m.score === null && m.distribution && m.distribution.length > 1 && (
            <Body size="caption">
              {m.distribution.map((d) => `${words(d.direction)} ${d.percent}%`).join(" · ")}
            </Body>
          )}
          <ConfidenceBadge
            level={(m.confidence?.toLowerCase() ?? "notMeasurable") as ConfidenceLevel}
            sampleSize={m.sampleSize}
            simulated={simulated}
          />
          {!!m.observation && <Body size="callout">{m.observation}</Body>}
          {!!m.howCalculated && (
            <>
              <Disclosure title="How it's measured" expanded={how} onToggle={() => setHow(!how)} />
              {how && <Body size="callout">{m.howCalculated}</Body>}
            </>
          )}
          {!!m.evidenceIds?.length && (
            <Button
              icon="play"
              title={`Watch the ${m.evidenceIds.length} ${m.evidenceIds.length === 1 ? "ball" : "balls"}`}
              onPress={() => onWatch(m.title, m.evidenceIds!)}
            />
          )}
        </>
      ) : (
        <>
          <ConfidenceBadge level="notMeasurable" />
          <Body size="callout">
            {m.status === "notMeasurable"
              ? `Couldn't be measured: ${m.missing.map((x) => words(x).toLowerCase()).join(", ")}.`
              : `Needs ${m.need} clear balls; this session has ${m.sampleSize}.`}
          </Body>
        </>
      )}
      {m.drillIds.map((id) => (
        <Button key={id} variant="quiet" title={`Drill: ${drills.find((d) => d.id === id)?.title ?? id}`} onPress={() => onDrill(id)} />
      ))}
    </Card>
  );
}
