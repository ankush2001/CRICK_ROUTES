import { useCallback, useRef, useState } from "react";
import { router, useFocusEffect, useLocalSearchParams } from "expo-router";
import { canScore } from "@crick-routes/core/src/scoring/access";
import {
  linkID,
  type NetClipRef,
  type PlayerDismissal,
} from "@crick-routes/core/src/scoring/dismissals";
import type { FormatFilter } from "@crick-routes/core/src/scoring/stats";
import type { Match } from "@crick-routes/core/src/scoring/types";
import { database } from "../../data/database";
import { auth } from "../../data/auth";
import type { Account } from "../../data/authService";
import type { Session } from "../../data/sessionRepository";
import type { SavedDismissalLink } from "./repository";
import { dismissalModel, dismissalName } from "./model";
import {
  Screen,
  Card,
  Body,
  Button,
  Choices,
  ErrorText,
} from "../../components/ui";
const clipID = (ref: NetClipRef) => `${ref.sessionID}/${ref.deliveryID ?? ""}`;
export default function DismissalsScreen() {
  const params = useLocalSearchParams<{
      playerId?: string;
      format?: string;
      matchId?: string;
      eventIndex?: string;
    }>(),
    playerId = params.playerId ?? "";
  const [matches, setMatches] = useState<Match[]>([]),
    [sessions, setSessions] = useState<Session[]>([]),
    [links, setLinks] = useState<SavedDismissalLink[]>([]),
    [actor, setActor] = useState<Account | null>(null),
    [name, setName] = useState("Player"),
    [filter, setFilter] = useState<FormatFilter>(
      params.format === "houseRules" || params.format === "all"
        ? params.format
        : "standard",
    ),
    [target, setTarget] = useState<PlayerDismissal | null>(null),
    [selection, setSelection] = useState<string[]>([]),
    [error, setError] = useState(""),
    [busy, setBusy] = useState(false),
    [loaded, setLoaded] = useState(false);
  const lock = useRef(false);
  const refresh = useCallback(
    async (active: () => boolean = () => true) => {
      const db = await database(),
        book = await auth.get(),
        [stored, all, records, roster] = await Promise.all([
          db.matches.list(),
          db.sessions.list(),
          db.dismissals.list(playerId),
          db.roster.get(),
        ]);
      if (!active()) return;
      setMatches(stored.map((m) => m.match));
      setSessions(all);
      setLinks(records);
      setActor(book.accounts.find((a) => a.id === book.currentId) ?? null);
      setName(
        roster.players.find((p) => p.id === playerId)?.name ??
          stored.flatMap((m) => m.match.players).find((p) => p.id === playerId)
            ?.name ??
          playerId,
      );
      setLoaded(true);
    },
    [playerId],
  );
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
  const model = dismissalModel(playerId, matches, links, filter);
  const matchFor = (id: string) => matches.find((m) => m.config.id === id);
  const permitted = (d: PlayerDismissal) => {
    const match = matchFor(d.key.matchID);
    return !!match && (canScore(match, actor) || actor?.playerId === playerId);
  };
  const recordFor = (d: PlayerDismissal) =>
    links.find((l) => linkID(l) === linkID({ key: d.key, batterID: playerId }));
  const shownSessions = sessions.filter(
      (s) => s.batterId === playerId && s.result.context.mode !== "MATCH",
    ),
    shown = shownSessions.flatMap((s) => [
      { sessionID: s.id },
      ...s.result.deliveries
        .filter((d) => d.reviewState !== "REJECTED")
        .map((d) => ({ sessionID: s.id, deliveryID: d.id })),
    ]);
  async function run(action: (account: Account | null) => Promise<void>) {
    if (lock.current) return;
    lock.current = true;
    setBusy(true);
    setError("");
    try {
      const book = await auth.get(),
        current = book.accounts.find((a) => a.id === book.currentId) ?? null;
      if (current?.id !== actor?.id)
        throw Error("Profile changed. Reload before editing links.");
      await action(current);
      setTarget(null);
      await refresh();
    } catch (e) {
      setError(e instanceof Error ? e.message : "Could not update links.");
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }
  function clips(record: SavedDismissalLink) {
    return record.clips.map((ref) => {
      const session = sessions.find((s) => s.id === ref.sessionID),
        delivery = ref.deliveryID
          ? session?.result.deliveries.find((d) => d.id === ref.deliveryID)
          : null,
        available = !!session && (!ref.deliveryID || !!delivery);
      return (
        <Button
          key={clipID(ref)}
          title={
            available
              ? `${session!.title}${delivery ? ` · Ball ${delivery.index}` : " · Whole session"}${session!.result.engine.isSimulated ? " · Simulated" : ""}`
              : `Unavailable clip · ${ref.sessionID}${ref.deliveryID ? ` / ${ref.deliveryID}` : ""}`
          }
          disabled={!available || busy}
          onPress={() =>
            router.push({
              pathname: "/analysis",
              params: {
                sessionId: ref.sessionID,
                ...(ref.deliveryID ? { deliveryId: ref.deliveryID } : {}),
              },
            })
          }
        />
      );
    });
  }
  return (
    <Screen title={`${name} · Dismissals`}>
      <ErrorText message={error} />
      <Body>
        Manually chosen practice clips beside scored dismissals. Links stay on
        this phone and are excluded from backups and cloud sync.
      </Body>
      <Choices
        label="Match format"
        values={[
          { id: "standard", name: "Standard" },
          { id: "houseRules", name: "House rules" },
          { id: "all", name: "All" },
        ]}
        selected={filter}
        onSelect={(v) => {
          setFilter(v as FormatFilter);
          setTarget(null);
        }}
      />
      <Button
        title="Reload"
        disabled={busy}
        onPress={() => void refresh().catch((e) => setError(String(e)))}
      />
      {!loaded ? (
        <Body>Loading dismissals…</Body>
      ) : (
        <>
          <Card
            title={`${model.total} dismissals · ${filter === "houseRules" ? "House rules" : filter === "all" ? "All formats" : "Standard cricket"}`}
          >
            {model.counts.map(([kind, n]) => (
              <Body key={kind}>
                {dismissalName(kind)} · {n} of {model.total}
              </Body>
            ))}
            <Body>
              {model.linkedCount} of {model.total} dismissals have linked clips.
            </Body>
            <Body>
              Retirements are excluded. Caught behind means caught by the player
              listed as wicket-keeper. These counts do not establish what caused
              a dismissal.
            </Body>
            {!model.total && (
              <Body>No dismissals in the selected format yet.</Body>
            )}
          </Card>
          {model.rows.map((d) => {
            const record = recordFor(d),
              match = matchFor(d.key.matchID);
            return (
              <Card
                key={`${d.key.matchID}_${d.key.eventIndex}`}
                title={`${dismissalName(d.howOut)} · ${d.score}`}
              >
                <Body>
                  {d.matchTitle} · {d.date} · Ball {d.label}
                  {d.isEdited ? " · Edited" : ""}
                </Body>
                <Body>
                  Bowler:{" "}
                  {match?.players.find((p) => p.id === d.bowler)?.name ??
                    "Not recorded"}
                </Body>
                {record && record.kindWhenLinked !== d.wicket.kind && (
                  <Body>
                    Clips were linked when this was{" "}
                    {dismissalName(record.kindWhenLinked).toLowerCase()};
                    scoring has changed since.
                  </Body>
                )}
                {record && clips(record)}
                {permitted(d) ? (
                  <Button
                    title={record ? "Change linked clips" : "Link net clips"}
                    disabled={busy}
                    onPress={() => {
                      setTarget(d);
                      setSelection(record?.clips.map(clipID) ?? []);
                    }}
                  />
                ) : (
                  <Body>
                    Only the batter, owner or scorer can change these links.
                  </Body>
                )}
                <Button
                  title="Open scorecard"
                  onPress={() =>
                    router.push({
                      pathname: "/matches",
                      params: { matchId: d.key.matchID },
                    })
                  }
                />
              </Card>
            );
          })}
          {model.removed.map((r) => {
            const record = links.find((l) => linkID(l) === linkID(r.record))!,
              match = matchFor(record.key.matchID),
              canRemove =
                actor?.playerId === playerId ||
                (match
                  ? canScore(match, actor)
                  : record.createdBy === (actor?.id ?? null));
            return (
              <Card key={linkID(record)} title="Links to a removed dismissal">
                <Body>
                  {r.status === "matchRemoved"
                    ? "Match was deleted"
                    : r.status === "batterChanged"
                      ? "A correction says a different batter was out"
                      : "Dismissal was removed by a correction"}
                  . Was {dismissalName(record.kindWhenLinked).toLowerCase()}.
                </Body>
                {clips(record)}
                {canRemove && (
                  <Button
                    title="Unlink these clips"
                    disabled={busy}
                    onPress={() =>
                      void run(async (current) => {
                        await (
                          await database()
                        ).dismissals.remove(record, current);
                      })
                    }
                  />
                )}
              </Card>
            );
          })}
        </>
      )}
      {target && (
        <Card
          title={`Link clips · ${dismissalName(target.howOut)} · Ball ${target.label}`}
        >
          <Body>
            Choose net sessions or individual balls recorded for {name}.
            Unavailable links remain until explicitly removed.
          </Body>
          {shownSessions.map((s) => (
            <Card
              key={s.id}
              title={`${s.title}${s.result.engine.isSimulated ? " · Simulated" : ""}`}
            >
              {[
                { sessionID: s.id },
                ...s.result.deliveries
                  .filter((d) => d.reviewState !== "REJECTED")
                  .map((d) => ({ sessionID: s.id, deliveryID: d.id })),
              ].map((ref: NetClipRef) => {
                const id = clipID(ref);
                return (
                  <Button
                    key={id}
                    title={
                      ref.deliveryID
                        ? `Ball ${s.result.deliveries.find((d) => d.id === ref.deliveryID)?.index}`
                        : "Whole session"
                    }
                    selected={selection.includes(id)}
                    disabled={busy}
                    onPress={() =>
                      setSelection(
                        selection.includes(id)
                          ? selection.filter((v) => v !== id)
                          : [...selection, id],
                      )
                    }
                  />
                );
              })}
            </Card>
          ))}
          {!shownSessions.length && (
            <>
              <Body>
                No net sessions linked to this batter yet. Select the batter
                when analysing a practice video.
              </Body>
              <Button
                title={`Analyse a video of ${name}`}
                onPress={() =>
                  router.push({
                    pathname: "/analysis",
                    params: { batterId: playerId },
                  })
                }
              />
            </>
          )}
          <Button
            title="Save linked clips"
            disabled={busy}
            onPress={() =>
              void run(async (current) => {
                await (
                  await database()
                ).dismissals.save(
                  {
                    key: target.key,
                    batterID: playerId,
                    shown,
                    selected: shown.filter((ref) =>
                      selection.includes(clipID(ref)),
                    ),
                    expectedRevision: recordFor(target)?.revision ?? 0,
                  },
                  current,
                );
              })
            }
          />
          {recordFor(target) && (
            <Button
              title="Unlink all clips for this dismissal"
              disabled={busy}
              onPress={() =>
                void run(async (current) => {
                  await (
                    await database()
                  ).dismissals.remove(recordFor(target)!, current);
                })
              }
            />
          )}
          <Button
            title="Cancel"
            disabled={busy}
            onPress={() => setTarget(null)}
          />
        </Card>
      )}
    </Screen>
  );
}
