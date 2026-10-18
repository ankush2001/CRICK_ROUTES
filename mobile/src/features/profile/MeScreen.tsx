import { humanDate, humanDateLong, humanDateTime, plural } from "../../design";
import { Directory, Paths } from "expo-file-system";
import { contacts } from "../../data/cloudContactsNative";
import { deleteOwnedVideo, shareJSON } from "../../data/portableFiles";
import { pickBackup } from "../../data/legacyBackup";
import { useCallback, useRef, useState } from "react";
import { Alert, View } from "react-native";
import { router, useFocusEffect } from "expo-router";
import { randomUUID } from "expo-crypto";
import { progressTrends } from "@crick-routes/core/src/analysis";
import {
  Screen,
  Card,
  Body,
  Button,
  Choices,
  ErrorText,
  Field,
  IconButton,
  ListRow,
  SectionHeader,
} from "../../components/ui";
import { ConfidenceBadge } from "../../components/ConfidenceBadge";
import { confidenceText, type ConfidenceLevel } from "../../components/confidence";
import { database } from "../../data/database";
import { auth } from "../../data/auth";
import type { AccountBook } from "../../data/authService";
import {
  cloudConfigured,
  beginPhoneSignIn,
  signOutCloud,
  signInGoogle,
  deleteCloudAccount,
} from "../../data/firebaseAuth";
import type { Session } from "../../data/sessionRepository";
export default function MeScreen() {
  // When the screen opened: a backup older than a week makes "Keep a backup" the primary.
  const [openedAt] = useState(() => Date.now());
  const [book, setBook] = useState<AccountBook | null>(null),
    [name, setName] = useState(""),
    [phone, setPhone] = useState(""),
    [code, setCode] = useState(""),
    [awaitingCode, setAwaitingCode] = useState(false),
    [error, setError] = useState(""),
    [notice, setNotice] = useState(""),
    [busy, setBusy] = useState(false),
    [sessions, setSessions] = useState<Session[]>([]),
    [matchCount, setMatchCount] = useState(0),
    [players, setPlayers] = useState<{ id: string; name: string }[]>([]),
    [backups, setBackups] = useState<
      { id: number; createdAt: string; reason: string }[]
    >([]);
  const lock = useRef(false),
    verify = useRef<((code: string) => Promise<void>) | null>(null);
  const refresh = useCallback(() => {
    let live = true;
    Promise.all([
      auth.get(),
      database().then(async (db) => ({
        s: await db.sessions.list(),
        p: (await db.roster.get()).players,
        b: await db.backups.list(),
        m: (await db.matches.list()).length,
      })),
    ])
      .then(([a, v]) => {
        if (live) {
          setBook(a);
          setSessions(v.s);
          setPlayers(v.p);
          setBackups(v.b);
          setMatchCount(v.m);
        }
      })
      .catch((e) => {
        if (live) setError(e.message);
      });
    return () => {
      live = false;
    };
  }, []);
  useFocusEffect(refresh);
  async function run(work: () => Promise<void>) {
    if (lock.current) return;
    lock.current = true;
    setBusy(true);
    setError("");
    setNotice("");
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
  const current = book?.accounts.find((a) => a.id === book.currentId),
    mySessions = current?.playerId
      ? sessions.filter((s) => s.batterId === current.playerId)
      : [],
    trends = progressTrends(mySessions.map((s) => s.result));
  async function restore(value: unknown) {
    const db = await database(),
      outcome = await db.backups.restore(value);
    setNotice(
      `Imported ${plural(outcome.importedMatches, "match")} and ${plural(outcome.importedSessions, "session")}. ${outcome.conflicts.length ? `${plural(outcome.conflicts.length, "existing record")} kept because they differ.` : ""}`,
    );
    setBackups(await db.backups.list());
    setSessions(await db.sessions.list());
    setPlayers((await db.roster.get()).players);
  }
  return (
    <Screen
      title="Me"
      eyebrow={current ? "Local profile" : undefined}
      trailing={
        <IconButton icon="settings" text="Settings" label="Settings & videos" onPress={() => router.push("/settings")} />
      }
    >
      <ErrorText message={error} />
      {!!notice && <Body>{notice}</Body>}
      {busy && <Body>Saving…</Body>}
      <Card title={current?.displayName ?? "Use this phone your way"}>
        <Body>Local profiles work offline. Cloud sign-in is separate.</Body>
        {current && cloudConfigured() && (
          <Button
            icon="shield"
            title="Sign in with Google"
            disabled={busy}
            onPress={() =>
              void run(async () => {
                await signInGoogle(current.id);
                setBook(await auth.get());
                setNotice("Google account connected.");
              })
            }
          />
        )}
        {book?.accounts.map((a) => (
          <Button
            key={a.id}
            title={a.displayName}
            selected={current?.id === a.id}
            disabled={busy}
            onPress={() =>
              void run(async () => {
                await signOutCloud();
                verify.current = null;
                setAwaitingCode(false);
                setBook(await auth.select(a.id));
              })
            }
          />
        ))}
        <Field
          label="Name for a new local profile"
          value={name}
          onChangeText={setName}
          maxLength={80}
        />
        <Button
          variant={book?.accounts.length ? "secondary" : "primary"}
          icon="plus"
          title="Create local profile"
          loading={busy}
            disabled={!name.trim()}
          onPress={() =>
            void run(async () => {
              await signOutCloud();
              setBook(
                await auth.create({
                  id: `acc_${randomUUID().replaceAll("-", "").slice(0, 16)}`,
                  displayName: name,
                  createdAt: new Date().toISOString(),
                }),
              );
              setName("");
              verify.current = null;
              setAwaitingCode(false);
            })
          }
        />
        {current && (
          <>
            <Choices
              label="My roster player"
              values={[{ id: "", name: "Not linked" }, ...players]}
              selected={current.playerId ?? ""}
              disabled={busy}
              onSelect={(id) =>
                void run(async () => {
                  setBook(
                    await auth.edit(current.id, {
                      displayName: current.displayName,
                      playerId: id || undefined,
                    }),
                  );
                })
              }
            />
            <Field
              label="Updated profile name"
              value={name}
              onChangeText={setName}
              maxLength={80}
            />
            <Button
              title="Save profile name"
              disabled={busy || !name.trim()}
              onPress={() =>
                void run(async () => {
                  setBook(
                    await auth.edit(current.id, {
                      displayName: name,
                      playerId: current.playerId,
                    }),
                  );
                  setName("");
                })
              }
            />
            <Button
              variant="destructive"
              title="Delete account and data"
              disabled={busy}
              onPress={() =>
                Alert.alert(
                  "Delete this account and its data?",
                  book!.accounts.length === 1
                    ? "This is the last profile. Its cloud account (if linked), all app matches, teams, sessions, backups and videos will be deleted. Export a backup first."
                    : "This profile, its cloud account (if linked), contacts and owned sessions will be deleted. Shared matches, teams and other profiles remain.",
                  [
                    { text: "Cancel", style: "cancel" },
                    {
                      text: "Delete",
                      style: "destructive",
                      onPress: () =>
                        void run(async () => {
                          const latest = await auth.get();
                          if (latest.currentId !== current.id)
                            throw new Error(
                              "The active account changed. Review before deleting.",
                            );
                          const db = await database();
                          if (current.firebaseUID) {
                            const state = await db.sync.accountStatus(
                              current.firebaseUID,
                            );
                            if (state !== "deleted")
                              await deleteCloudAccount(current.id);
                          } else await signOutCloud();
                          const last = latest.accounts.length === 1;
                          const videos = await db.removeAccountData(
                            current.id,
                            last,
                          );
                          if (last) {
                            const folder = new Directory(
                              Paths.document,
                              "Videos",
                            );
                            if (folder.exists) folder.delete();
                            for (const uri of videos)
                              await db.completeVideoDeletion(uri);
                            await contacts.clear();
                          } else {
                            for (const uri of videos) {
                              deleteOwnedVideo(uri);
                              await db.completeVideoDeletion(uri);
                            }
                            await contacts.removeFor(current.id);
                          }
                          setBook(await auth.remove(current.id));
                          setSessions(await db.sessions.list());
                          setPlayers((await db.roster.get()).players);
                          setBackups(await db.backups.list());
                          verify.current = null;
                          setAwaitingCode(false);
                          setNotice("Account deleted.");
                        }),
                    },
                  ],
                )
              }
            />
            <Button
              title="Continue as guest"
              disabled={busy}
              onPress={() =>
                void run(async () => {
                  await signOutCloud();
                  verify.current = null;
                  setAwaitingCode(false);
                  setBook(await auth.signOut());
                })
              }
            />
          </>
        )}
      </Card>
      <SectionHeader title="Sharing & cloud" />
      <ListRow
        icon="share"
        title="Cloud sync, collaboration & follow"
        caption="Optional. Your data stays on this phone without it."
        onPress={() => router.navigate("/cloud")}
      />
      <ListRow
        icon="teams"
        title="Contacts & invitations"
        onPress={() => router.push("/contacts")}
      />
      <Card title="Cloud sign-in">
        {!cloudConfigured() ? (
          <Body>
            This build has no Firebase platform configuration. Your data is
            stored locally.
          </Body>
        ) : !current ? (
          <Body>Select a local profile to link to your cloud account.</Body>
        ) : (
          <>
            <Body>
              {current.firebaseUID
                ? "This profile has a cloud identity link."
                : "Verify your phone number to link this profile."}
            </Body>
            <Field
              label="Phone number with country code"
              value={phone}
              onChangeText={setPhone}
              keyboardType="phone-pad"
              textContentType="telephoneNumber"
              autoComplete="tel"
            />
            <Button
              title="Send verification SMS"
              disabled={busy}
              onPress={() =>
                void run(async () => {
                  verify.current = await beginPhoneSignIn(current.id, phone);
                  setAwaitingCode(true);
                  setNotice("Verification code sent.");
                })
              }
            />
            {awaitingCode && (
              <>
                <Field
                  label="Verification code"
                  value={code}
                  onChangeText={setCode}
                  keyboardType="number-pad"
                  textContentType="oneTimeCode"
                  autoComplete="sms-otp"
                />
                <Button
                  title="Verify phone"
                  disabled={busy}
                  onPress={() =>
                    void run(async () => {
                      await verify.current!(code);
                      setBook(await auth.get());
                      verify.current = null;
                      setAwaitingCode(false);
                      setCode("");
                      setNotice("Phone verified.");
                    })
                  }
                />
              </>
            )}
          </>
        )}
      </Card>
      <Card title="My practice progress">
        {!current?.playerId ? (
          <Body>
            Link your roster player above, then link each analysis session to
            that player. Simulated examples are excluded.
          </Body>
        ) : (
          <>
            {trends.map((t) => (
              <Card key={t.id} title={t.title}>
                {t.points.length ? (
                  <>
                    {t.points.map((p, i) => (
                      <View
                        key={i}
                        accessible
                        accessibilityLabel={`${humanDateLong(p.date)}: ${p.score} out of 100, ${confidenceText(p.confidence.toLowerCase() as ConfidenceLevel, p.sampleSize).spoken}`}
                        style={{ flexDirection: "row", alignItems: "center", gap: 12, flexWrap: "wrap" }}
                      >
                        <Body size="callout" tone="primary" style={{ minWidth: 72 }}>
                          {humanDate(p.date)}
                        </Body>
                        <Body size="headline" tone="primary">{`${p.score}/100`}</Body>
                        <ConfidenceBadge
                          level={p.confidence.toLowerCase() as ConfidenceLevel}
                          sampleSize={p.sampleSize}
                        />
                      </View>
                    ))}
                    <Body>
                      {t.comparable
                        ? `${t.change === 0 ? "Level" : `${t.change! > 0 ? "Up" : "Down"} ${Math.abs(t.change!)} points`} from first to latest measured session.`
                        : t.points.length === 1
                          ? "One session is a starting point; another is needed for comparison."
                          : "Not enough confident deliveries to claim a change."}
                    </Body>
                    {t.unmeasuredSessions > 0 && (
                      <Body>
                        {t.unmeasuredSessions} unmeasured sessions excluded.
                      </Body>
                    )}
                  </>
                ) : (
                  <Body>Not measured yet.</Body>
                )}
              </Card>
            ))}
          </>
        )}
      </Card>
      <SectionHeader title="Your data" />
      <Card title="Backups & restore">
        <Body>
          Portable JSON backups include teams, players, matches and analysis.
          Videos and account credentials stay on this phone. Restoring keeps
          existing records when they differ.
        </Body>
        <Button
          icon="share"
          title="Export portable backup"
          loading={busy}
          onPress={() =>
            void run(async () => {
              await shareJSON(
                "CrickRoutes-backup",
                await (await database()).backups.exportData(),
              );
            })
          }
        />
        <Button
          variant={
            // Only urge a backup when there is something to lose (Maya should-fix 8).
            (sessions.length > 0 || matchCount > 0) &&
            (!backups.length ||
              openedAt - new Date(backups[0]!.createdAt).getTime() > 7 * 86400000)
              ? "primary"
              : "secondary"
          }
          icon="shield"
          title="Keep a backup on this phone"
          loading={busy}
          onPress={() =>
            void run(async () => {
              const db = await database();
              await db.backups.create();
              setBackups(await db.backups.list());
              setNotice("Backup saved.");
            })
          }
        />
        <Button
          title="Import backup (JSON or .crbackup)"
          disabled={busy}
          onPress={() =>
            void run(async () => {
              const value = await pickBackup();
              if (value) await restore(value);
            })
          }
        />
        {backups.map((b) => (
          <Button
            key={b.id}
            title={`Restore ${humanDateTime(b.createdAt)} · ${b.reason}`}
            disabled={busy}
            onPress={() =>
              Alert.alert(
                "Restore missing records?",
                "Existing different records will be preserved. A backup is made before importing.",
                [
                  { text: "Cancel", style: "cancel" },
                  {
                    text: "Restore",
                    onPress: () =>
                      void run(async () =>
                        restore(await (await database()).backups.read(b.id)),
                      ),
                  },
                ],
              )
            }
          />
        ))}
        <Body>
          Legacy .crbackup imports preserve the original file and validate its
          checksum.
        </Body>
      </Card>
    </Screen>
  );
}
