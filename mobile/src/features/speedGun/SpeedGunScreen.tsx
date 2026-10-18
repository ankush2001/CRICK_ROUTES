import { useCallback, useMemo, useRef, useState } from "react";
import { Alert, Text } from "react-native";
import { router, useFocusEffect } from "expo-router";
import {
  Body,
  Button,
  Card,
  Choices,
  ErrorText,
  Screen,
  EmptyState,
  ListRow,
  Tag,
  wholeWords,
} from "../../components/ui";
import { ConfidenceBadge } from "../../components/ConfidenceBadge";
import type { ConfidenceLevel } from "../../components/confidence";
import { database } from "../../data/database";
import type { Session } from "../../data/sessionRepository";
import { shareJSON } from "../../data/portableFiles";
import { analysisEngine } from "../../data/nativeAnalysisEngine";
import { juniorIds } from "../../data/privacyStore";
import {
  reconcileSpell,
  spellStats,
  speedText,
  speedSpoken,
  speedGapText,
  speedGapFix,
  type SpeedSpell,
  type SpeedGap,
} from "@crick-routes/core/src/speedGun";
import type { ScoringPlayer } from "@crick-routes/core/src/scoring/types";
import type { SavedSpell } from "./repository";
import { useTheme, humanDate, humanDateTime, sessionTitle } from "../../design";
export default function SpeedGunScreen() {
  const [sessions, setSessions] = useState<Session[]>([]),
    [saved, setSaved] = useState<SavedSpell[]>([]),
    [roster, setRoster] = useState<ScoringPlayer[]>([]),
    [sessionId, setSessionId] = useState(""),
    [bowlerId, setBowlerId] = useState(""),
    [playerId, setPlayerId] = useState(""),
    [ballType, setBallType] = useState("UNKNOWN"),
    [selected, setSelected] = useState<SavedSpell | null>(null),
    [capability, setCapability] = useState(
      "Checking this build’s measurement capabilities…",
    ),
    // Juniors on this phone; null until read (or if it can't be), which hides sharing.
    [juniors, setJuniors] = useState<ReadonlySet<string> | null>(null),
    [error, setError] = useState(""),
    [busy, setBusy] = useState(false);
  const lock = useRef(false);
  const refresh = useCallback(async (active: () => boolean = () => true) => {
    const d = await database();
    const [s, sp, r, c] = await Promise.all([
      d.sessions.list(),
      d.spells.list(),
      d.roster.get(),
      analysisEngine.capabilities(),
    ]);
    const j = await juniorIds().catch(() => null);
    if (!active()) return;
    setJuniors(j);
    setSessions(s);
    setSaved(sp);
    setRoster(r.players);
    setCapability(
      c.live
        ? "Native live capture is available in this build."
        : `Real-time speed capture is not connected in this Expo build. ${c.reason}`,
    );
  }, []);
  useFocusEffect(
    useCallback(() => {
      let active = true;
      refresh(() => active).catch((e) => {
        if (active) setError(String(e));
      });
      return () => {
        active = false;
      };
    }, [refresh]),
  );
  async function run(action: () => Promise<void>) {
    if (lock.current) return;
    lock.current = true;
    setBusy(true);
    setError("");
    try {
      await action();
      await refresh();
    } catch (e) {
      setError(e instanceof Error ? e.message : "Could not save this spell.");
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }
  const candidates = useMemo(
    () =>
      sessions.filter(
        (s) =>
          !s.result.engine.isSimulated &&
          [
            "COMPLETED",
            "PARTIALLY_ANALYZED",
            "LOW_CONFIDENCE",
            "INSUFFICIENT_DATA",
          ].includes(s.result.status) &&
          (s.result.input.cameraPosition === "BEHIND_BOWLER" ||
            s.result.deliveries.some(
              (d) => !!d.ball?.speedRangeKph && !!d.ball.speedKph,
            )),
      ),
    [sessions],
  );
  const source = sessions.find((s) => s.id === sessionId),
    chosen = selected
      ? sessions.find((s) => s.id === selected.sessionId)
      : null;
  const spell =
    selected && chosen
      ? reconcileSpell(selected.live, chosen.result, {
          ...selected,
          bowlerName: roster.find((p) => p.id === selected.bowlerPlayerId)
            ?.name,
        })
      : null;
  return (
    <Screen title="Speed history" eyebrow="Bowling practice">
      <Button variant="quiet" icon="chevronLeft" title="Back" onPress={() => router.back()} />
      <ErrorText message={error} />
      <Card title="Ball speed" micro="Beta">
        <Tag kind="beta" />
        <Body size="callout">{capability}</Body>
        <Body size="callout">
          Spells come from your analysed videos. Every speed is a likely range,
          and none are checked against a radar gun yet. The ball count can&apos;t
          tell wides or no-balls apart.
        </Body>
        <Button
          icon="analysis"
          title="Record or analyse a video"
          onPress={() => router.push("/analysis")}
        />
      </Card>
      <Card title="Save a measured spell">
        {!candidates.length && (
          <EmptyState
            art="gauge"
            title="No measured sessions yet"
            message="Analyse a calibrated video from behind the bowler first. Example sessions and typed-in speeds never count."
          />
        )}
        <Choices
          label="Analysed session"
          values={candidates.map((s) => ({
            id: s.id,
            name: `${sessionTitle(s.title, s.result.context.mode, s.result.createdAt)} · ${humanDate(s.result.createdAt)}`,
          }))}
          selected={sessionId}
          onSelect={(id) => {
            setSessionId(id);
            const s = candidates.find((s) => s.id === id);
            setBowlerId(
              s?.result.context.bowlers.length === 1
                ? s.result.context.bowlers[0].id
                : "",
            );
          }}
        />
        {source && (
          <>
            <Choices
              label="Bowler in this session"
              values={source.result.context.bowlers.map((b) => ({
                id: b.id,
                name: b.name ?? b.id,
              }))}
              selected={bowlerId}
              onSelect={setBowlerId}
            />
            <Choices
              label="Link roster player (optional)"
              values={[
                { id: "", name: "Unlinked" },
                ...roster.map((p) => ({ id: p.id, name: p.name })),
              ]}
              selected={playerId}
              onSelect={setPlayerId}
            />
            <Choices
              label="Ball used (label only)"
              values={[
                { id: "UNKNOWN", name: "Not recorded" },
                { id: "LEATHER", name: "Leather" },
                { id: "TENNIS", name: "Tennis" },
              ]}
              selected={ballType}
              onSelect={setBallType}
            />
            <Body size="caption">
              This is a label only; it doesn&apos;t change the measured speeds.
            </Body>
            <Button
              variant="primary"
              title="Save spell"
              loading={busy}
            disabled={!bowlerId}
              onPress={() =>
                run(async () => {
                  const id = `speed_${source.id}_${bowlerId}`,
                    existing = saved.find((s) => s.id === id),
                    entry: SavedSpell = {
                      id,
                      revision: existing?.revision ?? 0,
                      sessionId: source.id,
                      bowlerId,
                      bowlerPlayerId: playerId || undefined,
                      ballType:
                        ballType === "UNKNOWN"
                          ? undefined
                          : (ballType as "LEATHER" | "TENNIS"),
                      recordedAt: source.result.createdAt,
                      live: existing?.live ?? [],
                      skippedLive: existing?.skippedLive ?? 0,
                    };
                  setSelected(
                    await (await database()).spells.save(entry, source.result),
                  );
                })
              }
            />
          </>
        )}
      </Card>
      <Card title="Spell history">
        {!saved.length && (
          <Body size="callout">
            Saved spells show here. Their numbers follow your latest review of
            the analysis.
          </Body>
        )}
        {saved.map((s) => (
          <ListRow
            key={s.id}
            icon="speed"
            title={
              roster.find((p) => p.id === s.bowlerPlayerId)?.name ??
              sessions
                .find((x) => x.id === s.sessionId)
                ?.result.context.bowlers.find((b) => b.id === s.bowlerId)?.name ??
              "Bowler"
            }
            caption={`${humanDateTime(s.recordedAt)}${selected?.id === s.id ? " · Showing below" : ""}`}
            onPress={() => setSelected(s)}
          />
        ))}
      </Card>
      {selected && (
        <>
          <Card title="This spell" focusOnMount>
            <Body size="caption">
              {selected.ballType
                ? `${selected.ballType === "LEATHER" ? "Leather" : "Tennis"} ball`
                : "Ball type not recorded"}
            </Body>
            {!chosen && (
              <Body>
                The source analysis was removed. No stale speed statistics are
                shown.
              </Body>
            )}
            {chosen && !spell && (
              <Body>
                The latest source analysis cannot confirm this spell. Review it
                in Analysis.
              </Body>
            )}
            <Button
              variant="destructive"
              title="Remove from history"
              disabled={busy}
              onPress={() =>
                Alert.alert(
                  "Remove this spell from history?",
                  "The source analysis and video stay saved.",
                  [
                    { text: "Cancel", style: "cancel" },
                    {
                      text: "Remove",
                      style: "destructive",
                      onPress: () =>
                        run(async () => {
                          await (await database()).spells.remove(selected);
                          setSelected(null);
                        }),
                    },
                  ],
                )
              }
            />
            {/* No shareable junior speeds before #9 (DECISIONS 2026-10-06, Maya on 4e): a junior's
                spell, or any spell while the junior list can't be read, isn't offered for sharing. */}
            {spell && (!juniors || (selected.bowlerPlayerId && juniors.has(selected.bowlerPlayerId))) && (
              <Body size="caption">
                {juniors
                  ? "Sharing is off for juniors' speeds."
                  : "Sharing is off: couldn't check which players are juniors."}
              </Body>
            )}
            {spell && !!juniors && !(selected.bowlerPlayerId && juniors.has(selected.bowlerPlayerId)) && (
              <Button
                icon="share"
                title="Share spell summary"
                onPress={() =>
                  run(async () => {
                    await shareJSON("crick-routes-speed-spell", {
                      version: 1,
                      beta: true,
                      spell,
                      statistics: spellStats(spell),
                    });
                  })
                }
              />
            )}
          </Card>
          {spell && <SpellSummary spell={spell} />}
        </>
      )}
    </Screen>
  );
}
export function SpellSummary({ spell }: { spell: SpeedSpell }) {
  const t = useTheme();
  const stats = spellStats(spell),
    last = spell.balls.filter((b) => b.check !== "notConfirmed").at(-1);
  return (
    <>
      <Card title={spell.bowlerName ?? "Spell summary"}>
        <Text
        {...wholeWords}
          accessibilityLabel={
            last?.speed
              ? `${speedSpoken(last.speed)}. Beta estimate.`
              : "Not measured"
          }
          style={[t.type.display, { fontSize: 34, lineHeight: 40, color: t.color.textPrimary }]}
        >
          {last?.speed ? speedText(last.speed) : "Not measured"}
        </Text>
        <Body>
          {stats.ballCount} detected balls · {stats.measuredCount} measured
        </Body>
        <Body>
          {spell.isReconciled
            ? "Checked against the full analysis."
            : "Live values have not yet been checked by the full analysis."}
        </Body>
        {stats.notConfirmed > 0 && (
          <Body>
            {stats.notConfirmed} live balls were not confirmed and are excluded
            from statistics.
          </Body>
        )}
        {stats.median && (
          <>
            <Body tone="primary">{`Median ${speedText(stats.median.speed)}`}</Body>
            <ConfidenceBadge
              level={stats.median.level.toLowerCase() as ConfidenceLevel}
              sampleSize={stats.median.sampleSize}
            />
          </>
        )}
        {stats.fastest && (
          <Body>
            Fastest in this spell {speedText(stats.fastest.speed)} · ball{" "}
            {stats.fastest.ball}
          </Body>
        )}
      </Card>
      {Object.entries(stats.gaps).map(([reason, numbers]) => (
        <Card
          key={reason}
          title={`Not measured · ${speedGapText[reason as SpeedGap]}`}
        >
          <Body>Balls {numbers!.join(", ")}</Body>
          <Body>{speedGapFix[reason as SpeedGap]}</Body>
        </Card>
      ))}
      <Card title="Every ball">
        {spell.balls.map((b) => (
          <Body key={b.id}>
            Ball {b.number}: {b.speed ? speedText(b.speed) : "Not measured"} ·{" "}
            {b.check === "afterRecording"
              ? "measured after recording"
              : b.check === "notConfirmed"
                ? "not confirmed — excluded"
                : b.check}
            {b.liveSpeed ? ` · live ${speedText(b.liveSpeed)}` : ""}
          </Body>
        ))}
      </Card>
    </>
  );
}
