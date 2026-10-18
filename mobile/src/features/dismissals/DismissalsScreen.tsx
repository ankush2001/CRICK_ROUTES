import { humanDate, plural, sessionTitle } from "../../design";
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
  Chip,
  ErrorText,
  EmptyState,
  IconButton,
  Row,
  Tag,
} from "../../components/ui";
import { Sheet } from "../../components/Sheet";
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
    <Screen
      title="Dismissals"
      eyebrow={name}
      trailing={
        <IconButton
          icon="reload"
          text="Reload"
          label="Reload"
          hint="Reloads dismissals and practice clips from this phone"
          disabled={busy}
          onPress={() => void refresh().catch((e) => setError(String(e)))}
        />
      }
    >
      <Button variant="quiet" icon="chevronLeft" title="Back" onPress={() => router.back()} />
      <ErrorText message={error} />
      <Body size="callout">
        How {name} got out in scored matches, next to net clips you choose. Links
        stay on this phone; they&apos;re not in backups or cloud sync.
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
      {!loaded ? (
        <Body>Loading dismissals…</Body>
      ) : (
        <>
          <Card
            title={`${plural(model.total, "dismissal")} · ${filter === "houseRules" ? "House rules" : filter === "all" ? "All formats" : "Standard cricket"}`}
          >
            {model.counts.map(([kind, n]) => (
              <Body key={kind} tone="primary">
                {`${dismissalName(kind)}: ${n} of ${model.total}`}
              </Body>
            ))}
            {!!model.total && (
              <Body size="caption">
                {`${model.linkedCount} of ${model.total} have net clips linked. Retirements aren't counted. Caught behind means caught by the listed wicket-keeper. Counts show what happened, not why.`}
              </Body>
            )}
            {!model.total && (
              <EmptyState
                art="stumps"
                title="No dismissals yet"
                message="When this player is out in a scored match, it shows here."
              />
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
                  {`${d.matchTitle} · ${humanDate(d.date)} · Ball ${d.label}`}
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
                    icon="analysis"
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
                  variant="quiet"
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
      <Sheet
        visible={!!target}
        title={target ? `Link clips · ${dismissalName(target.howOut)}` : "Link clips"}
        onClose={() => setTarget(null)}
      >
      {target && (
        <>
          <Body size="callout">
            {`Ball ${target.label}. Choose whole net sessions or single balls recorded for ${name}. Links to clips that are gone stay until you remove them.`}
          </Body>
          {shownSessions.map((s) => (
            <Card
              key={s.id}
              title={sessionTitle(s.title, s.result.context.mode, s.result.createdAt)}
            >
              {s.result.engine.isSimulated && <Tag kind="simulated" />}
              <Row>
              {[
                { sessionID: s.id },
                ...s.result.deliveries
                  .filter((d) => d.reviewState !== "REJECTED")
                  .map((d) => ({ sessionID: s.id, deliveryID: d.id })),
              ].map((ref: NetClipRef) => {
                const id = clipID(ref);
                return (
                  <Chip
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
              </Row>
            </Card>
          ))}
          {!shownSessions.length && (
            <>
              <EmptyState
                art="camera"
                title={`No net sessions for ${name} yet`}
                message="When you analyse a practice video, pick this player in Session options."
              />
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
            variant="primary"
            title="Save linked clips"
            loading={busy}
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
              variant="destructive"
              title="Unlink all clips"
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
            variant="quiet"
            title="Cancel"
            disabled={busy}
            onPress={() => setTarget(null)}
          />
        </>
      )}
      </Sheet>
    </Screen>
  );
}
