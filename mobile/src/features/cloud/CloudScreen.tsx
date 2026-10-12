import { useCallback, useEffect, useRef, useState } from "react";
import { Alert, Share, View } from "react-native";
import { useFocusEffect } from "expo-router";
import {
  Body,
  Button,
  Card,
  ErrorText,
  Field,
  Screen,
} from "../../components/ui";
import { database } from "../../data/database";
import { publicScore } from "../../data/cloudScore";
import { shareJSON } from "../../data/portableFiles";
import { cloudConfigured } from "../../data/firebaseAuth";
import {
  cloudConnection,
  cloudIdentity,
  downloadCloudMatch,
  firestoreRemote,
  listenFollow,
} from "../../data/cloudFirestore";
import { drainSync } from "../../data/syncEngine";
import { parseFollowID, type Fields } from "../../data/syncProtocol";
import type { SyncRecord } from "../../data/syncRepository";
import type { StoredMatch } from "../../data/matchRepository";
export default function CloudScreen() {
  const [matches, setMatches] = useState<StoredMatch[]>([]),
    [records, setRecords] = useState<SyncRecord[]>([]),
    [following, setFollowing] = useState<{ id: string; title: string }[]>([]),
    [error, setError] = useState(""),
    [busy, setBusy] = useState(false),
    [id, setId] = useState(""),
    [watch, setWatch] = useState<string | null>(null),
    [live, setLive] = useState<Fields | null>(null),
    [uids, setUids] = useState(""),
    [remoteMatches, setRemoteMatches] = useState<
      { id: string; fields: Fields }[]
    >([]),
    [identityLabel, setIdentityLabel] = useState("");
  const locked = useRef(false);
  const refresh = useCallback(async () => {
    const d = await database();
    setMatches(await d.matches.list());
    setFollowing(await d.sync.following());
    if (cloudConfigured()) {
      try {
        const identity = await cloudIdentity();
        setIdentityLabel(`${identity.account.displayName} · ${identity.uid}`);
        setRecords(await d.sync.list(identity.uid));
      } catch {
        setRecords([]);
        setIdentityLabel("Sign in from Me to sync.");
      }
    }
  }, []);
  useFocusEffect(
    useCallback(() => {
      let active = true;
      refresh().catch((e) => {
        if (active) setError(String(e));
      });
      return () => {
        active = false;
        setWatch(null);
        setLive(null);
      };
    }, [refresh]),
  );
  async function run(fn: () => Promise<void>) {
    if (locked.current) return;
    locked.current = true;
    setBusy(true);
    setError("");
    try {
      await fn();
      await refresh();
    } catch (e) {
      setError(
        e instanceof Error
          ? e.message
          : "Cloud request failed. Your local data is saved.",
      );
    } finally {
      locked.current = false;
      setBusy(false);
    }
  }
  useEffect(() => {
    if (!watch) return;
    let stopped = false,
      stop: (() => void) | undefined;
    listenFollow(
      watch,
      (data) => {
        if (!stopped) setLive(data);
      },
      (e) => {
        if (!stopped) {
          setLive(null);
          setError(e.message);
        }
      },
    )
      .then((s) => {
        if (stopped) s();
        else stop = s;
      })
      .catch((e) => {
        if (!stopped) setError(String(e));
      });
    const timer = setInterval(
      () =>
        setLive((data) => {
          if (data && Number(data.expiresAt) <= Date.now()) {
            setError("The follow link expired.");
            return null;
          }
          return data;
        }),
      1000,
    );
    return () => {
      stopped = true;
      stop?.();
      clearInterval(timer);
    };
  }, [watch]);
  async function syncMatch(stored: StoredMatch) {
    if(stored.access==="snapshot")throw Error("Shared scorecard snapshots are read only and cannot be published as your match.");
    const identity = await cloudIdentity(),
      d = await database(),
      remote = await firestoreRemote(identity);
    const existing = await d.sync.get(identity.uid, stored.match.config.id);
    if (stored.match.config.ownerAccountID?.startsWith("cloud:") && !existing)
      throw new Error(
        "Import this match from your cloud list before scoring it.",
      );
    const connection = await cloudConnection();
    const cloudId =
      existing?.cloudId ??
      connection.sdk.doc(connection.sdk.collection(connection.db, "matches"))
        .id;
    await d.sync.enqueue(
      identity.uid,
      stored.match,
      cloudId,
      existing?.role ?? "owner",
    );
    await drainSync(
      d.sync,
      identity.uid,
      stored.match.config.id,
      remote,
      identity.active,
    );
  }
  async function resolve(r: SyncRecord, choice: "phone" | "cloud") {
    const identity = await cloudIdentity();
    if (identity.uid !== r.uid) throw new Error("The account changed.");
    const d = await database(),
      cloud = await downloadCloudMatch(r.cloudId);
    if (!(await identity.active())) throw new Error("The account changed.");
    const resolved = await d.sync.resolve(
      r.uid,
      r.localId,
      cloud.match,
      cloud.seq,
      choice,
    );
    if (choice === "cloud") {
      const guarded = await d.sync.write({
        ...resolved,
        status: "conflict",
        error: "Finish applying the saved cloud copy before syncing.",
      });
      const local = await d.matches.get(r.localId);
      await d.matches.save(resolved.desired, local?.revision ?? 0);
      await d.sync.write({ ...guarded, status: "synced", error: null });
    } else
      await drainSync(
        d.sync,
        r.uid,
        r.localId,
        await firestoreRemote(identity),
        identity.active,
      );
  }
  return (
    <Screen title="Cloud & following">
      <ErrorText message={error} />
      <Card title="Your data, on your phone">
        <Body>
          {cloudConfigured()
            ? identityLabel
            : "This build is local-only. Cloud sign-in and live following become available after Firebase is configured in a development build."}
        </Body>
        <Body>
          Upload is optional. Player names in live links use initials; videos
          stay on this phone. A connection is needed to send pending changes.
        </Body>
      </Card>
      {cloudConfigured() && (
        <>
          <Card title="Sync & collaboration">
            <Button
              title="Refresh cloud matches"
              disabled={busy}
              onPress={() =>
                run(async () => {
                  const identity = await cloudIdentity();
                  setRemoteMatches(
                    await (await firestoreRemote(identity)).listMatches(),
                  );
                })
              }
            />
            <Button
              title="Back up roster & profile"
              disabled={busy}
              onPress={() =>
                run(async () => {
                  const identity = await cloudIdentity(),
                    d = await database(),
                    roster = await d.roster.get();
                  await (
                    await firestoreRemote(identity)
                  ).syncRoster(roster.teams, roster.players);
                })
              }
            />
            <Button
              title="Restore missing cloud players & teams"
              disabled={busy}
              onPress={() =>
                run(async () => {
                  const identity = await cloudIdentity(),
                    d = await database(),
                    remote = await (
                      await firestoreRemote(identity)
                    ).restoreRoster();
                  if (!(await identity.active()))
                    throw new Error("The account changed.");
                  const local = await d.roster.get();
                  await d.roster.save({
                    ...local,
                    players: [
                      ...local.players,
                      ...remote.players.filter(
                        (p) => !local.players.some((x) => x.id === p.id),
                      ),
                    ],
                    teams: [
                      ...local.teams,
                      ...remote.teams.filter(
                        (t) => !local.teams.some((x) => x.id === t.id),
                      ),
                    ],
                  });
                })
              }
            />
            {remoteMatches.map((m) => (
              <Button
                key={m.id}
                title={`Import ${String(m.fields.title ?? m.id)}`}
                disabled={busy}
                onPress={() =>
                  run(async () => {
                    const identity = await cloudIdentity(),
                      d = await database(),
                      cloud = await downloadCloudMatch(m.id);
                    if (!(await identity.active()))
                      throw new Error("The account changed.");
                    const outcome = await d.matches.importMatch(cloud.match);
                    if (outcome === "conflict")
                      throw new Error(
                        "A different local copy already exists. Use its conflict tools; it was not overwritten.",
                      );
                    await d.sync.adopt(
                      identity.uid,
                      cloud.match,
                      m.id,
                      cloud.seq,
                      cloud.owner === identity.uid ? "owner" : "scorer",
                    );
                  })
                }
              />
            ))}
            <Field
              label="Scorer Firebase account IDs, comma separated"
              value={uids}
              onChangeText={setUids}
            />
            <Body>
              A scorer finds their cloud account ID above. Only an owner can
              change who may score.
            </Body>
          </Card>
          {matches.map((m) => {
            const r = records.find((r) => r.localId === m.match.config.id);
            return (
              <Card
                key={m.match.config.id}
                title={m.match.teams.map((t) => t.name).join(" v ")}
              >
                <Body>
                  {r
                    ? `${r.status} · ${r.seq} confirmed cloud operations`
                    : "Saved locally · cloud upload is off"}
                </Body>
                {r?.error && <ErrorText message={r.error} />}
                {!!r?.archives.length && (
                  <Button
                    title={`Export ${r.archives.length} conflict backups`}
                    disabled={busy}
                    onPress={() =>
                      run(async () => {
                        await shareJSON("crick-routes-conflict-backups", {
                          version: 1,
                          matchId: r.localId,
                          backups: r.archives,
                        });
                      })
                    }
                  />
                )}
                <Button
                  title={
                    r
                      ? "Sync latest saved score"
                      : "Enable cloud backup for this match"
                  }
                  disabled={busy || r?.status === "conflict"}
                  onPress={() => run(() => syncMatch(m))}
                />
                {r?.status === "conflict" && (
                  <>
                    <Body>
                      Both copies will be backed up locally before you choose.
                    </Body>
                    <Button
                      title="Keep cloud copy"
                      disabled={busy}
                      onPress={() =>
                        Alert.alert(
                          "Use cloud score?",
                          "Both versions will be archived locally.",
                          [
                            { text: "Cancel", style: "cancel" },
                            {
                              text: "Use cloud",
                              onPress: () => run(() => resolve(r, "cloud")),
                            },
                          ],
                        )
                      }
                    />
                    <Button
                      title="Keep phone copy"
                      disabled={busy}
                      onPress={() =>
                        Alert.alert(
                          "Use this phone’s score?",
                          "This appends a change to cloud history. Both versions will be archived locally.",
                          [
                            { text: "Cancel", style: "cancel" },
                            {
                              text: "Use phone",
                              onPress: () => run(() => resolve(r, "phone")),
                            },
                          ],
                        )
                      }
                    />
                  </>
                )}
                {r && r.status === "synced" && (
                  <>
                    <Button
                      title="Share 6-day live link"
                      disabled={busy}
                      onPress={() =>
                        run(async () => {
                          const identity = await cloudIdentity();
                          const url = await (
                            await firestoreRemote(identity)
                          ).setFollow(r.cloudId, true);
                          await Share.share({ message: url });
                        })
                      }
                    />
                    <Button
                      title="Turn off live link"
                      disabled={busy}
                      onPress={() =>
                        run(async () => {
                          const identity = await cloudIdentity();
                          await (
                            await firestoreRemote(identity)
                          ).setFollow(r.cloudId, false);
                        })
                      }
                    />
                    {r.role === "owner" && (
                      <Button
                        title="Update permitted scorers"
                        disabled={busy}
                        onPress={() =>
                          run(async () => {
                            const identity = await cloudIdentity();
                            await (
                              await firestoreRemote(identity)
                            ).setScorers(r.cloudId, uids.split(","));
                          })
                        }
                      />
                    )}
                  </>
                )}
              </Card>
            );
          })}
          <Card title="Follow a live match">
            <Field
              label="Follow link or cloud match ID"
              value={id}
              onChangeText={setId}
            />
            <Button
              title="Follow"
              disabled={busy}
              onPress={() =>
                run(async () => {
                  const clean = parseFollowID(id),
                    d = await database();
                  await d.sync.follow(clean, "Live match");
                  setLive(null);
                  setWatch(clean);
                })
              }
            />
            {following.map((f) => (
              <View key={f.id}>
                <Button
                  title={f.title}
                  onPress={() => {
                    setLive(null);
                    setWatch(f.id);
                  }}
                />
                <Button
                  title="Remove from following"
                  onPress={() =>
                    run(async () => {
                      await (await database()).sync.unfollow(f.id);
                      if (watch === f.id) setWatch(null);
                    })
                  }
                />
              </View>
            ))}
          </Card>
          {live && <LiveScore data={live} />}
        </>
      )}
    </Screen>
  );
}
function LiveScore({ data }: { data: Fields }) {
  const score = publicScore(data);
  return (
    <Card title={score.title}>
      <Body>
        {score.ready ? score.result : "Waiting for the latest confirmed score…"}
      </Body>
      {score.ready && (
        <>
          <Body>
            Batting: {score.striker} / {score.nonStriker} · Bowling:{" "}
            {score.bowler}
          </Body>
          <Body>This over: {score.thisOver || "—"}</Body>
          {score.innings.map((i, n) => (
            <Card
              key={n}
              title={`${i.team}: ${i.runs}/${i.wickets} (${i.overs})`}
            >
              <Body>Batting</Body>
              {i.batters.map((b, n) => (
                <Body key={n}>
                  {b.name}: {b.runs} ({b.balls}) · {b.dismissal}
                </Body>
              ))}
              <Body>Bowling · overs / maidens / runs / wickets</Body>
              {i.bowlers.map((b, n) => (
                <Body key={n}>
                  {b.name}: {b.overs} / {b.maidens} / {b.runs} / {b.wickets}
                </Body>
              ))}
            </Card>
          ))}
        </>
      )}
      <Body>
        Link expires {new Date(Number(data.expiresAt)).toLocaleString()}
      </Body>
    </Card>
  );
}
