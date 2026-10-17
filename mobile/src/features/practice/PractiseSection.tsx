import { useCallback, useMemo, useState } from "react";
import { router, useFocusEffect } from "expo-router";
import type { Match } from "@crick-routes/core/src/scoring/types";
import type { DismissalLinkRecord } from "@crick-routes/core/src/scoring/dismissals";
import { database } from "../../data/database";
import { auth } from "../../data/auth";
import { announce } from "../../components/a11y";
import { ErrorText } from "../../components/ui";
import type { Session } from "../../data/sessionRepository";
import { WhatToPractiseCard } from "./WhatToPractiseCard";
import { practiseCandidates, whatToPractise } from "./whatToPractise";

/**
 * Loads what the card needs and shows it.
 * - On a **profile** (`playerId` given) it's that player's card, for a coach or the player.
 * - On **Home** it's the phone's own player when the profile is linked to one; otherwise the
 *   batter with the newest activity, with one-tap chips to switch. With no linked player at all,
 *   unlinked sessions still count, and a chip row links the latest one in one tap
 *   (no "link your profile first" step, panel #1).
 */
export function PractiseSection({ playerId: fixed, owner }: { playerId?: string; owner?: string }) {
  const [sessions, setSessions] = useState<Session[]>([]),
    [matches, setMatches] = useState<Match[]>([]),
    [players, setPlayers] = useState<{ id: string; name: string }[]>([]),
    [mine, setMine] = useState<string | undefined>(),
    [picked, setPicked] = useState<string | undefined>(),
    [links, setLinks] = useState<DismissalLinkRecord[]>([]),
    [error, setError] = useState(""),
    [busy, setBusy] = useState(false),
    [loaded, setLoaded] = useState(false);
  useFocusEffect(
    useCallback(() => {
      let live = true;
      void (async () => {
        const db = await database();
        const [s, m, r, book] = await Promise.all([
          db.sessions.list(),
          db.matches.list(),
          Promise.resolve(db.roster?.get()).catch(() => null),
          Promise.resolve(auth.get()).catch(() => null),
        ]);
        if (!live) return;
        setSessions(s);
        setMatches(m.map((x) => x.match));
        const known = new Map<string, string>();
        for (const x of m) for (const p of x.match.players) known.set(p.id, p.name);
        for (const p of r?.players ?? []) known.set(p.id, p.name);
        setPlayers([...known].map(([id, name]) => ({ id, name })));
        setMine(book?.accounts.find((a) => a.id === book.currentId)?.playerId);
        setLoaded(true);
      })().catch((e) => {
        if (live) setError(e instanceof Error ? e.message : String(e));
      });
      return () => {
        live = false;
      };
    }, []),
  );
  const candidates = useMemo(() => practiseCandidates(sessions, matches), [sessions, matches]);
  const playerId = fixed ?? picked ?? mine ?? candidates[0];
  useFocusEffect(
    useCallback(() => {
      let live = true;
      if (!playerId) {
        setLinks([]);
        return;
      }
      void database()
        .then((db) => (db.dismissals ? db.dismissals.list(playerId) : []))
        .then((l) => {
          if (live) setLinks(l);
        })
        .catch(() => {
          if (live) setLinks([]);
        });
      return () => {
        live = false;
      };
    }, [playerId]),
  );
  const practise = useMemo(
    () =>
      whatToPractise({
        playerId,
        sessions,
        matches,
        links,
        owner: fixed ? (owner ?? "this player") : playerId && playerId !== mine ? nameOf(players, playerId) : "you",
      }),
    [playerId, sessions, matches, links, fixed, owner, mine, players],
  );
  if (!loaded && !error) return null;
  const unlinked = sessions
    .filter((s) => !s.batterId && !s.result.engine.isSimulated)
    .sort((a, b) => b.result.createdAt.localeCompare(a.result.createdAt));
  const ownerLabel = fixed
    ? (owner ?? nameOf(players, fixed))
    : playerId && playerId !== mine
      ? nameOf(players, playerId)
      : "you";
  return (
    <>
      <ErrorText message={error} />
      <WhatToPractiseCard
        practise={practise}
        playerId={playerId}
        owner={ownerLabel}
        emptyAction={{
          title: "Record a net session",
          // Home already has its own primary (the tiles or the first match), so this stays secondary there.
          primary: !!fixed,
          onPress: () => router.navigate("/analysis"),
        }}
        chooser={
          fixed || candidates.length < 2
            ? undefined
            : {
                players: candidates.map((id) => ({ id, name: nameOf(players, id) })),
                selected: playerId,
                onSelect: setPicked,
              }
        }
        linker={
          !fixed && !playerId && unlinked.length && players.length
            ? {
                players: players.slice(0, 8),
                busy,
                onLink: (id) =>
                  void (async () => {
                    setBusy(true);
                    try {
                      const latest = unlinked[0]!;
                      const saved = await (await database()).sessions.save({ ...latest, batterId: id });
                      setSessions((rows) => rows.map((r) => (r.id === saved.id ? saved : r)));
                      setPicked(id);
                      announce(`Latest session linked to ${nameOf(players, id)}.`);
                    } catch (e) {
                      setError(e instanceof Error ? e.message : String(e));
                    } finally {
                      setBusy(false);
                    }
                  })(),
              }
            : undefined
        }
      />
    </>
  );
}

const nameOf = (players: { id: string; name: string }[], id: string) =>
  players.find((p) => p.id === id)?.name ?? "This player";
