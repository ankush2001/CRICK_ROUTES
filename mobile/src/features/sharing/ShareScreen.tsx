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
import { database } from "../../data/database";
import { pickJSON, shareJSON } from "../../data/portableFiles";
import type { Roster } from "../../data/rosterRepository";
import { shareScorecard } from "./shareScorecard";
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
    [busy, setBusy] = useState(false);
  const lock = useRef(false),
    scanLock = useRef(false);
  const [permission, requestPermission] = useCameraPermissions();
  useFocusEffect(
    useCallback(() => {
      let live = true;
      void (async () => {
        const db = await database(),
          r = await db.roster.get();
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
    } catch (e) {
      setError(
        e instanceof Error
          ? `Invalid share code: ${e.message}`
          : "Invalid share code.",
      );
      setScanning(false);
    }
  }
  let code = "";
  try {
    if (payload) code = encodeShare(payload, null);
  } catch {
    /* show validation through export actions */
  }
  return (
    <Screen title="Share & import">
      <Button title="Back" onPress={() => router.back()} />
      <ErrorText message={error} />
      {!!notice && <Body>{notice}</Body>}
      {payload && (
        <Card title="Share a saved copy">
          <Body>
            Includes player names and match details. Player contact details,
            videos and account credentials are excluded.
          </Body>
          {code && code.length <= QR_CAPACITY ? (
            <View
              style={{
                alignSelf: "center",
                backgroundColor: "white",
                padding: 16,
              }}
              accessibilityLabel="QR code for this saved copy"
            >
              <QRCode value={code} size={240} ecl="L" />
            </View>
          ) : (
            <Body>
              This record is too large for a QR code. Share the file instead.
            </Body>
          )}
          <Button
            title="Share code"
            disabled={busy}
            onPress={() =>
              void run(async () => {
                await Share.share({ message: encodeShare(payload, null) });
              })
            }
          />
          <Button
            title="Export JSON file"
            disabled={busy}
            onPress={() =>
              void run(() =>
                shareJSON(
                  payload.kind === "team"
                    ? payload.team.id
                    : payload.match.config.id,
                  payload.kind === "team" ? payload : payload.match,
                ),
              )
            }
          />
          {payload.kind !== "team" && (
            <>
              <Button
                title="Share PDF scorecard"
                disabled={busy}
                onPress={() => void run(() => shareScorecard(payload.match))}
              />
              <Button
                title="Prepare scorer handover copy"
                disabled={busy}
                onPress={() =>
                  setPayload({
                    kind: "handover",
                    match: payload.match,
                    info: { issuedAt: new Date().toISOString() },
                  })
                }
              />
              {payload.kind === "handover" && (
                <Body>
                  This transfers a local scoring copy. Manage cloud scorer
                  access separately in Cloud & following.
                </Body>
              )}
            </>
          )}
        </Card>
      )}
      <Card title="Import a shared team or match">
        <Field
          label="Paste share code"
          value={text}
          onChangeText={setText}
          multiline
        />
        <Button
          title="Review pasted code"
          disabled={busy || !text.trim()}
          onPress={() => inspect(text)}
        />
        <Button
          title="Import JSON file"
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
          title="Scan QR code"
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
            <Button title="Stop scanning" onPress={() => setScanning(false)} />
          </>
        )}
      </Card>
      {incoming && roster && (
        <Card title="Review import">
          <Body>
            {incoming.kind === "team"
              ? `${incoming.team.name} · ${incoming.players.length} players`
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
            title="Confirm import"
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
                  const result = await db.matches.importMatch(incoming.match);
                  if (result === "conflict")
                    throw new Error(
                      "This match already exists with different scoring. The saved match was preserved. Use Cloud & following to resolve a cloud conflict.",
                    );
                  setNotice(
                    result === "skipped"
                      ? "This exact match is already saved."
                      : "Match imported. Open Matches to continue scoring.",
                  );
                }
                setIncoming(null);
              })
            }
          />
          <Button
            title="Cancel import"
            disabled={busy}
            onPress={() => setIncoming(null)}
          />
        </Card>
      )}
    </Screen>
  );
}
