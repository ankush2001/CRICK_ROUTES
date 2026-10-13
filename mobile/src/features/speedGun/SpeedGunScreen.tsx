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
} from "../../components/ui";
import { database } from "../../data/database";
import type { Session } from "../../data/sessionRepository";
import { shareJSON } from "../../data/portableFiles";
import { analysisEngine } from "../../data/nativeAnalysisEngine";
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
import { useTheme } from "../../design";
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
    if (!active()) return;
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
    <Screen title="Bowler practice">
      <ErrorText message={error} />
      <Card title="Speed gun · Beta">
        <Body>{capability}</Body>
        <Body>
          Use measured video analysis to save and review a spell. Every speed
          includes its likely range. Results are estimates and are not yet
          validated against a radar gun.
        </Body>
        <Body>
          The practice count includes detected deliveries; it cannot determine
          wides or no-balls.
        </Body>
        <Button
          title="Record or analyze a video"
          onPress={() => router.push("/analysis")}
        />
      </Card>
      <Card title="Save a measured spell">
        {!candidates.length && (
          <Body>
            No measured sessions yet. Analyze a calibrated recording first.
            Simulated examples and manually entered speeds are never used as
            measured practice results.
          </Body>
        )}
        <Choices
          label="Analyzed session"
          values={candidates.map((s) => ({
            id: s.id,
            name: `${s.title} · ${new Date(s.result.createdAt).toLocaleDateString()}`,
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
            <Body>
              Changing this label does not recalculate the source analysis.
            </Body>
            <Button
              title="Save spell"
              disabled={busy || !bowlerId}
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
          <Body>
            Saved spells appear here. Their numbers follow the latest reviewed
            analysis.
          </Body>
        )}
        {saved.map((s) => (
          <Button
            key={s.id}
            title={`${roster.find((p) => p.id === s.bowlerPlayerId)?.name ?? sessions.find((x) => x.id === s.sessionId)?.result.context.bowlers.find((b) => b.id === s.bowlerId)?.name ?? "Bowler"} · ${new Date(s.recordedAt).toLocaleString()}`}
            selected={selected?.id === s.id}
            onPress={() => setSelected(s)}
          />
        ))}
      </Card>
      {selected && (
        <>
          <Card title="Selected spell">
            <Body>{selected.ballType ?? "Ball type not recorded"}</Body>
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
              title="Remove saved spell"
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
            {spell && (
              <Button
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
          <Body>
            Median {speedText(stats.median.speed)} · {stats.median.sampleSize}{" "}
            measured balls · {stats.median.level.toLowerCase()} confidence
          </Body>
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
