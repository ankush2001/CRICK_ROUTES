import { plural } from "../../design";
import { auth } from "../../data/auth";
import { canScore } from "@crick-routes/core/src/scoring/access";
import { receiveSharedMatch } from "../../data/shareAccess";
import { useCallback, useRef, useState } from "react";
import { Share, View } from "react-native";
import { router, useFocusEffect, useLocalSearchParams } from "expo-router";
import { CameraView, useCameraPermissions } from "expo-camera";
import QRCode from "react-native-qrcode-svg";
import { randomUUID } from "expo-crypto";
import {
  encodeShare,
  decodeShare,
  planTeamImport,
  QR_CAPACITY,
  type SharePayload,
} from "@crick-routes/core/src/scoring/transfer";
import { decodeMatch } from "@crick-routes/core/src/scoring/match";
import {
  Screen,
  Card,
  Body,
  Button,
  Field,
  Choices,
  ErrorText,
} from "../../components/ui";
import { announce } from "../../components/a11y";
import { day } from "../../design/palette";
import { database } from "../../data/database";
import { pickJSON, shareJSON } from "../../data/portableFiles";
import type { Roster } from "../../data/rosterRepository";
import { matchCSV } from "@crick-routes/core/src/scoring/csv";
// Exports show each player's current roster name; the stored match is never rewritten.
import { withRosterNames } from "../../data/playerNames";
import { scorecardFileName } from "../matches/shareFiles";
import { shareScorecard, shareCSV } from "./shareScorecard";
// Juniors are shown by initials in everything this screen sends (4e, panel #10).
import { privatisePayload } from "../../data/privacy";
import { juniorIds, shareableMatch } from "../../data/privacyStore";
export default function ShareScreen() {
  const { matchId, teamId } = useLocalSearchParams<{
    matchId?: string;
    teamId?: string;
  }>();
  const [payload, setPayload] = useState<SharePayload | null>(null),
    [incoming, setIncoming] = useState<SharePayload | null>(null),
    [roster, setRoster] = useState<Roster | null>(null),
    [target, setTarget] = useState(""),
    [text, setText] = useState(""),
    [scanning, setScanning] = useState(false),
    [error, setError] = useState(""),
    [notice, setNotice] = useState(""),
    [busy, setBusy] = useState(false),
    [preparing, setPreparing] = useState<"pdf" | "csv" | null>(null),
    [juniors, setJuniors] = useState<ReadonlySet<string> | null>(null);
  const lock = useRef(false),
    scanLock = useRef(false);
  const [permission, requestPermission] = useCameraPermissions();
  useFocusEffect(
    useCallback(() => {
      let live = true;
      void (async () => {
        const db = await database(),
          r = await db.roster.get(),
          j = await juniorIds();
        let p: SharePayload | null = null;
        if (matchId) {
          const m = await db.matches.get(matchId);
          if (!m) throw new Error("Saved match was not found.");
          p = { kind: "match", match: m.match };
        } else if (teamId) {
          const t = r.teams.find((t) => t.id === teamId);
          if (!t) throw new Error("Saved team was not found.");
          p = {
            kind: "team",
            team: t,
            players: t.playerIDs.map((id) =>
              r.players.find((p) => p.id === id)!,
            ),
          };
        }
        if (live) {
          setRoster(r);
          setJuniors(j);
          setPayload(p);
        }
      })().catch((e) => {
        if (live) setError(e.message);
      });
      return () => {
        live = false;
        setScanning(false);
      };
    }, [matchId, teamId]),
  );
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
        e instanceof Error ? e.message : "Could not complete this action.",
      );
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }
  function inspect(code: string) {
    try {
      setIncoming(decodeShare(code));
      setError("");
      setScanning(false);
      announce("Code read. Review the import below.");
    } catch (e) {
      setError(
        e instanceof Error
          ? `Invalid share code: ${e.message}`
          : "Invalid share code.",
      );
      setScanning(false);
    }
  }
  // What leaves the phone: the payload with juniors by initials. Until the junior list has
  // loaded (or if it can't be read) there is nothing to send.
  const outgoing = payload && juniors ? privatisePayload(payload, juniors) : null;
  let code = "";
  try {
    if (outgoing) code = encodeShare(outgoing, null);
  } catch {
    /* show validation through export actions */
  }
  return (
    <Screen title="Share & import">
      <Button variant="quiet" icon="chevronLeft" title="Back" onPress={() => router.back()} />
      <ErrorText message={error} />
      {!!notice && (
        <Body tone="primary" size="callout">
          {notice}
        </Body>
      )}
      {payload && (
        <Card
          micro={payload.kind === "team" ? "Team" : "Match"}
          title={
            payload.kind === "team"
              ? payload.team.name
              : payload.match.teams.map((t) => t.name).join(" v ")
          }
        >
          <Body size="callout">
            Shares names and match details only: no contact details, videos or
            sign-in details.
          </Body>
          {!!juniors &&
            (payload.kind === "team" ? payload.players : payload.match.players).some((p) =>
              juniors.has(p.id),
            ) && <Body size="callout">Juniors appear by initials only.</Body>}
          {code && code.length <= QR_CAPACITY ? (
            <View
              accessible
              accessibilityRole="image"
              accessibilityLabel={`QR code for ${payload.kind === "team" ? `the team ${payload.team.name}` : payload.match.teams.map((t) => t.name).join(" versus ")}. Another phone can scan it from Share & import.`}
              style={{
                alignSelf: "center",
                // QR codes need a white quiet zone in every mode.
                backgroundColor: day.surface,
                padding: 16,
                borderRadius: 16,
              }}
            >
              <QRCode value={code} size={240} ecl="L" />
            </View>
          ) : (
            <Body>
              This record is too large for a QR code. Share the file instead.
            </Body>
          )}
          <Button
            variant={payload.kind === "team" ? "primary" : "secondary"}
            icon="share"
            title="Share code"
            disabled={busy || !outgoing}
            onPress={() =>
              void run(async () => {
                if (!outgoing) return;
                await Share.share({ message: encodeShare(outgoing, null) });
              })
            }
          />
          <Button
            title="Export as a file"
            disabled={busy || !outgoing}
            onPress={() =>
              void run(async () => {
                if (!outgoing) return;
                await shareJSON(
                  outgoing.kind === "team"
                    ? outgoing.team.id
                    : outgoing.match.config.id,
                  outgoing.kind === "team" ? outgoing : outgoing.match,
                );
              })
            }
          />
          {payload.kind !== "team" && (
            <>
              {/* Named files and a visible "Preparing…" state (panel #5, Theo's 4d-share). */}
              <Button
                title={preparing === "csv" ? "Preparing CSV…" : "Share scorecard (CSV)"}
                disabled={busy}
                onPress={() =>
                  void run(async () => {
                    setPreparing("csv");
                    try {
                      const m = await shareableMatch(withRosterNames(payload.match, roster?.players ?? []));
                      await shareCSV(scorecardFileName(payload.match, "csv"), matchCSV(m));
                    } finally {
                      setPreparing(null);
                    }
                  })
                }
              />
              <Button
                variant="primary"
                icon="share"
                title={preparing === "pdf" ? "Preparing PDF…" : "Share scorecard (PDF)"}
                disabled={busy}
                onPress={() =>
                  void run(async () => {
                    setPreparing("pdf");
                    try {
                      await shareScorecard(
                        withRosterNames(payload.match, roster?.players ?? []),
                        scorecardFileName(payload.match, "pdf"),
                      );
                    } finally {
                      setPreparing(null);
                    }
                  })
                }
              />
              <Button
                icon="swap"
                title="Hand over scoring"
                disabled={busy}
                onPress={() =>
                  void run(async () => {
                    const book = await auth.get(),
                      account = book.accounts.find(
                        (a) => a.id === book.currentId,
                      ),
                      stored = await (
                        await database()
                      ).matches.get(payload.match.config.id);
                    if (
                      stored?.access === "snapshot" ||
                      !canScore(payload.match, account)
                    )
                      throw Error(
                        "Only the owner or an assigned scorer can hand over scoring.",
                      );
                    setPayload({
                      kind: "handover",
                      match: payload.match,
                      info: {
                        issuedAt: new Date().toISOString(),
                        fromAccountID: account?.id,
                      },
                    });
                  })
                }
              />
              {payload.kind === "handover" && (
                <>
                  <Button
                    variant="destructive"
                    title="Handed over: stop scoring on this phone"
                    disabled={busy}
                    onPress={() =>
                      void run(async () => {
                        const db = await database(),
                          current = await db.matches.get(
                            payload.match.config.id,
                          );
                        if (!current) throw Error("Match not found.");
                        await db.matches.completeHandover(
                          payload.match,
                          current.revision,
                        );
                        setPayload({ kind: "match", match: payload.match });
                        setNotice(
                          "Scoring stopped on this phone. Your saved scorecard remains available to view.",
                        );
                      })
                    }
                  />
                  <Body size="caption">
                    The other phone scans this code and carries on scoring. Cloud
                    scorer access is managed in Cloud & following.
                  </Body>
                </>
              )}
            </>
          )}
        </Card>
      )}
      <Card title="Import a team or match">
        <Field
          label="Paste share code"
          value={text}
          onChangeText={setText}
          multiline
        />
        <Button
          title="Check the code"
          disabled={busy || !text.trim()}
          onPress={() => inspect(text)}
        />
        <Button
          title="Import a file"
          disabled={busy}
          onPress={() =>
            void run(async () => {
              const value = await pickJSON();
              if (!value) return;
              if (typeof value === "object" && "kind" in value) {
                setIncoming(
                  decodeShare(encodeShare(value as SharePayload, null)),
                );
              } else setIncoming({ kind: "match", match: decodeMatch(value) });
            })
          }
        />
        <Button
          variant={payload ? "secondary" : "primary"}
          icon="camera"
          title="Scan a QR code"
          disabled={busy}
          onPress={() =>
            void run(async () => {
              const p = permission?.granted
                ? permission
                : await requestPermission();
              if (!p.granted)
                throw new Error(
                  "Camera access is required to scan. You can paste a code instead.",
                );
              scanLock.current = false;
              setScanning(true);
            })
          }
        />
        {scanning && (
          <>
            <CameraView
              style={{ height: 280 }}
              facing="back"
              barcodeScannerSettings={{ barcodeTypes: ["qr"] }}
              onBarcodeScanned={({ data }) => {
                if (scanLock.current) return;
                scanLock.current = true;
                inspect(data);
              }}
            />
            <Button variant="quiet" title="Stop scanning" onPress={() => setScanning(false)} />
          </>
        )}
      </Card>
      {incoming && roster && (
        <Card title="Review import" focusOnMount>
          <Body>
            {incoming.kind === "team"
              ? `${incoming.team.name} · ${plural(incoming.players.length, "player")}`
              : `${incoming.match.teams.map((t) => t.name).join(" v ")} · ${incoming.match.events.length} scoring events`}
          </Body>
          {incoming.kind === "team" ? (
            <Choices
              label="Import into"
              selected={target}
              onSelect={setTarget}
              values={[
                { id: "", name: "Create a separate team" },
                ...roster.teams,
              ]}
            />
          ) : (
            <Body>
              Existing matches with different scores are preserved. A handover
              code does not grant cloud access.
            </Body>
          )}
          <Button
            variant="primary"
            title="Import"
            disabled={busy}
            onPress={() =>
              void run(async () => {
                const db = await database();
                if (incoming.kind === "team") {
                  const current = await db.roster.get(),
                    plan = planTeamImport(
                      incoming,
                      current.players,
                      current.teams,
                      target || null,
                      () => randomUUID(),
                    );
                  await db.roster.save({
                    ...current,
                    players: [...current.players, ...plan.newPlayers],
                    teams: [
                      ...current.teams.filter((t) => t.id !== plan.team.id),
                      plan.team,
                    ],
                  });
                  setRoster(await db.roster.get());
                  setNotice("Team and players imported.");
                } else {
                  const book = await auth.get();
                  const received = receiveSharedMatch(incoming, book.currentId);
                  const result =
                    incoming.kind === "handover"
                      ? await db.matches.receiveHandover(
                          received.match,
                          incoming.match,
                        )
                      : await db.matches.importMatch(
                          received.match,
                          received.access,
                        );
                  if (result === "conflict")
                    throw new Error(
                      "This match already exists with different scoring. The saved match was preserved. Use Cloud & following to resolve a cloud conflict.",
                    );
                  setNotice(
                    result === "skipped"
                      ? "This exact match is already saved."
                      : incoming.kind === "handover"
                        ? "Scoring handover imported. Open Matches to continue."
                        : "Read-only scorecard imported. Open Matches to view it.",
                  );
                }
                setIncoming(null);
              })
            }
          />
          <Button
            variant="quiet"
            title="Cancel"
            disabled={busy}
            onPress={() => setIncoming(null)}
          />
        </Card>
      )}
    </Screen>
  );
}
