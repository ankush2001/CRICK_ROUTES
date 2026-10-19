import { humanDate, humanDateTime, plural, sessionTitle } from "../../design";
import { CameraLinkPanel } from "../cameraLink/CameraLinkPanel";
import { auth } from "../../data/auth";
import { saveVideoToPhotos } from "../../data/photoExport";
import { randomUUID } from "expo-crypto";
import { CapturePanel } from "../capture/CapturePanel";
import { AnalysisSetup } from "../capture/AnalysisSetup";
import type { VideoDraft } from "../../data/videoDraftRepository";
import { useCallback, useRef, useState } from "react";
import { Alert, View } from "react-native";
import { router, useFocusEffect, useLocalSearchParams } from "expo-router";
import { decodeAnalysis } from "@crick-routes/core/src/analysis";
import {
  Screen,
  Body,
  Button,
  Card,
  ErrorText,
  ListRow,
  SectionHeader,
  StepGuide,
  Tag,
  EmptyState,
} from "../../components/ui";
import { Sheet } from "../../components/Sheet";
import { database } from "../../data/database";
import type { Session } from "../../data/sessionRepository";
import { pickJSON, pickVideo, deleteOwnedVideo } from "../../data/portableFiles";
import sample from "../../../../contract/fixtures/session-nets-pace-rhb.json";
import { SessionView } from "./SessionView";
import { statusWords } from "./analysisWords";
import { mayOpenClip } from "./juniorClip";

const recordSteps = [
  {
    icon: "camera",
    title: "Set up the phone",
    caption: "On a tripod: side-on for your batting, or high behind the bowler for the pitch map.",
  },
  {
    icon: "ball",
    title: "Record a few balls",
    caption: "Good light, the whole batter in view, both sets of stumps if you can.",
  },
  {
    icon: "check",
    title: "Analyse on this phone",
    caption: "Nothing is uploaded. Review each ball and fix anything that's wrong.",
  },
] as const;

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
    [guide, setGuide] = useState(false),
    [opening, setOpening] = useState(false),
    [exampleError, setExampleError] = useState(""),
    [startAt, setStartAt] = useState<string | null>(null),
    [players, setPlayers] = useState<{ id: string; name: string; battingHand?: string }[]>([]);
  const lock = useRef(false),
    // Sessions already let through the junior check on this visit, so a refocus doesn't ask again.
    allowed = useRef(new Set<string>());
  /** Opens a session, asking first if it's a junior's and this profile isn't theirs (panel #10). */
  const openSession = useCallback(
    async (s: Session, at: string | null, names: readonly { id: string; name: string }[]) => {
      if (!allowed.current.has(s.id)) {
        const name = names.find((p) => p.id === s.batterId)?.name;
        if (!(await mayOpenClip(s.batterId, name))) return;
        allowed.current.add(s.id);
      }
      setActive(s);
      setStartAt(at);
    },
    [],
  );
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
            if (selected)
              void openSession(selected, deliveryId ?? null, v.players).catch((e) => setError(String(e)));
            else setError("This practice session is no longer on this phone.");
          }
          setDefaultHand(v.preferences.defaultHand);
          setDrafts(v.drafts.filter((d) => !v.sessions.some((s) => s.id === d.id)));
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
  }, [sessionId, deliveryId, openSession]);
  useFocusEffect(refresh);
  async function run(work: () => Promise<void>) {
    if (lock.current) return;
    lock.current = true;
    setBusy(true);
    setError("");
    try {
      await work();
    } catch (e) {
      setError(e instanceof Error ? e.message : "That didn't work. Please try again.");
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
    const wrapped = value && typeof value === "object" && "result" in value ? value.result : value;
    const result = decodeAnalysis(wrapped);
    const saved = await (await database()).sessions.importResult(
      result,
      (await auth.get()).currentId ?? undefined,
    );
    const linked = batterId ? await (await database()).sessions.save({ ...saved, batterId }) : saved;
    setSessions((rows) => [linked, ...rows]);
    setActive(linked);
  }
  /**
   * Opens the example session with visible feedback (panel #8: three people tapped it and saw
   * nothing). It shows progress on the button, reuses the example if it's already saved, and
   * reports a failure next to the button instead of at the top of the screen.
   */
  async function openExample() {
    if (opening) return;
    setOpening(true);
    setExampleError("");
    try {
      const saved = (await (await database()).sessions.list()).find((s) => s.id === sample.sessionId);
      if (saved) setActive(saved);
      else await importData(sample);
    } catch (e) {
      setExampleError(
        `The example couldn't open. ${e instanceof Error ? e.message : "Please try again."}`,
      );
    } finally {
      setOpening(false);
    }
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

  if (active)
    return (
      <View style={{ flex: 1 }}>
        <ErrorText message={error} />
        <SessionView
          key={active.id}
          session={active}
          players={players}
          busy={busy}
          initialDelivery={startAt}
          run={run}
          save={save}
          onBack={() => {
            setActive(null);
            setStartAt(null);
          }}
          onDeleted={() =>
            run(async () => {
              await (await database()).sessions.remove(active.id, active.revision);
              setSessions((rows) => rows.filter((s) => s.id !== active.id));
              setActive(null);
              if (active.videoUri) deleteOwnedVideo(active.videoUri);
            })
          }
        />
      </View>
    );

  return (
    <Screen title="Analysis" eyebrow="Your batting, ball by ball">
      <ErrorText message={error} />
      {busy && <Body size="caption">Saving…</Body>}
      <Card micro="New session" title="Record your nets">
        <StepGuide steps={recordSteps} />
        <Button variant="quiet" icon="list" title="How to record" onPress={() => setGuide(true)} />
      </Card>
      <CapturePanel
        onVideo={async (uri) => {
          await keepVideo(uri);
          try {
            if ((await (await database()).preferences.get()).autoSavePhotos) await saveVideoToPhotos(uri);
          } catch (e) {
            setError(`Video kept in the app. ${e instanceof Error ? e.message : "Saving to Photos failed."}`);
          }
        }}
      />
      <Button
        icon="plus"
        title="Import a video"
        disabled={busy || analyzing}
        onPress={() =>
          void run(async () => {
            const uri = await pickVideo();
            if (uri) await keepVideo(uri);
          })
        }
      />
      {drafts.length > 0 && <SectionHeader title="Waiting to analyse" />}
      {drafts.map((d) => (
        <ListRow
          key={d.id}
          icon="camera"
          title={d.id === pending?.id ? "This video" : "Recorded video"}
          caption={humanDateTime(d.createdAt)}
          disabled={analyzing}
          onPress={() => setPending(d)}
        />
      ))}
      {pending && (
        <>
          <AnalysisSetup
            key={pending.id}
            defaultHand={defaultHand}
            players={players}
            batterId={batterId}
            sessionId={pending.id}
            videoUri={pending.videoUri}
            onBusyChange={setAnalyzing}
            onResult={async (result, choice) => {
              const db = await database();
              const saved = await db.sessions.save({
                id: pending.id,
                revision: 0,
                ownerAccountId: pending.ownerAccountId,
                batterId: choice.batterId ?? batterId,
                title: sessionTitle(`${result.context.mode} · `, result.context.mode, result.createdAt),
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
            title="Delete this video"
            disabled={busy || analyzing}
            onPress={() =>
              Alert.alert("Delete this recording?", "This removes the saved video from this app.", [
                { text: "Cancel", style: "cancel" },
                {
                  text: "Delete",
                  style: "destructive",
                  onPress: () =>
                    void run(async () => {
                      await (await database()).videoDrafts.remove(pending.id);
                      deleteOwnedVideo(pending.videoUri);
                      setDrafts((rows) => rows.filter((d) => d.id !== pending.id));
                      setPending(null);
                    }),
                },
              ])
            }
          />
        </>
      )}
      {!analyzing && <CameraLinkPanel onVideo={keepVideo} />}
      <SectionHeader title="Sessions" trailing={sessions.length ? `${sessions.length} on this phone` : undefined} />
      {loading ? (
        <Body>Loading sessions…</Body>
      ) : sessions.length ? (
        sessions.map((s) => (
          <ListRow
            key={s.id}
            icon="ball"
            title={sessionTitle(s.title, s.result.context.mode, s.result.createdAt)}
            caption={`${humanDate(s.result.createdAt)} · ${plural(s.result.deliveries.length, "ball")} · ${statusWords[s.result.status] ?? ""}`}
            trailing={s.result.engine.isSimulated ? <Tag kind="simulated" /> : undefined}
            onPress={() => void openSession(s, null, players).catch((e) => setError(String(e)))}
          />
        ))
      ) : (
        <EmptyState
          art="camera"
          title="No net sessions yet"
          message="Record or import a video above and your sessions will show here."
        >
          <Button
            icon="play"
            title={opening ? "Opening the example…" : "Try the example session"}
            accessibilityHint="Opens a made-up session so you can see what an analysis looks like"
            disabled={opening}
            onPress={() => void openExample()}
          />
          <ErrorText message={exampleError} />
        </EmptyState>
      )}
      <SectionHeader title="Tools" />
      <ListRow
        icon="speed"
        title="Live bowling speed"
        caption="Beta · calibrate first, then each ball shows a speed range"
        onPress={() => router.push("/live-capture")}
      />
      <ListRow
        icon="list"
        title="Speed history"
        caption="Spells from your analysed sessions"
        onPress={() => router.push("/speed-gun")}
      />
      <ListRow
        icon="share"
        title="Import an analysis file"
        caption="From another phone or the original Crick Routes app"
        disabled={busy}
        onPress={() =>
          void run(async () => {
            const value = await pickJSON();
            if (value) await importData(value);
          })
        }
      />
      {sessions.length > 0 && !sessions.some((s) => s.id === sample.sessionId) && (
        <Button
          variant="quiet"
          icon="play"
          title={opening ? "Opening the example…" : "Open the example session"}
          disabled={opening}
          onPress={() => void openExample()}
        />
      )}
      <Sheet visible={guide} title="How to record" onClose={() => setGuide(false)}>
        <StepGuide steps={recordSteps} />
        <Card micro="Technique (side-on)">
          <Body size="callout">
            Stand level with the middle of the pitch, about 16–18 m back, phone landscape at chest
            height with both sets of stumps in view. Can’t get that far back? Film the batter
            side-on from closer: batting analysis still works.
          </Body>
        </Card>
        <Card micro="Pitch map (behind the bowler) · Beta">
          <Body size="callout">
            Tripod 3–4 m behind the bowler’s stumps, in line with middle stump, 2–2.5 m high if you
            can (at least 1.3 m). Both sets of stumps and creases in view. After recording you tap
            six points on the pitch so lengths can be measured.
          </Body>
        </Card>
        <Card micro="Good to know">
          <Body size="callout">
            Weigh the tripod down, record in good light and keep a few GB free. Import the original
            file, not a copy sent through WhatsApp. Balls the camera can’t see clearly are marked
            “not measurable” rather than guessed.
          </Body>
        </Card>
      </Sheet>
    </Screen>
  );
}
