import { useCallback, useRef, useState } from "react";
import { Share } from "react-native";
import { router, useFocusEffect } from "expo-router";
import {
  Body,
  Button,
  Card,
  Choices,
  ErrorText,
  Field,
  Screen,
  EmptyState,
} from "../../components/ui";
import { auth } from "../../data/auth";
import { contacts } from "../../data/cloudContactsNative";
import type { PlayerContact } from "../../data/cloudContacts";
import { database } from "../../data/database";
import type { ScoringPlayer } from "@crick-routes/core/src/scoring/types";
export default function ContactsScreen() {
  const [account, setAccount] = useState<string | null>(null),
    [players, setPlayers] = useState<ScoringPlayer[]>([]),
    [list, setList] = useState<PlayerContact[]>([]),
    [player, setPlayer] = useState(""),
    [phone, setPhone] = useState(""),
    [error, setError] = useState(""),
    [busy, setBusy] = useState(false);
  const lock = useRef(false);
  const refresh = useCallback(async (active: () => boolean = () => true) => {
    const book = await auth.get();
    const roster = (await (await database()).roster.get()).players;
    const saved = book.currentId ? await contacts.list(book.currentId) : [];
    if (!active() || (await auth.get()).currentId !== book.currentId) return;
    setAccount(book.currentId);
    setPlayers(roster);
    setList(saved);
  }, []);
  useFocusEffect(
    useCallback(() => {
      let live = true;
      refresh(() => live).catch((e) => {
        if (live) setError(String(e));
      });
      return () => {
        live = false;
        setAccount(null);
        setList([]);
        setPhone("");
      };
    }, [refresh]),
  );
  async function run(action: (id: string) => Promise<void>) {
    if (lock.current) return;
    lock.current = true;
    setBusy(true);
    setError("");
    try {
      if (!account || (await auth.get()).currentId !== account)
        throw new Error("Choose your local profile in Me first.");
      await action(account);
      await refresh();
    } catch (e) {
      setError(e instanceof Error ? e.message : "Could not update contacts.");
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }
  return (
    <Screen title="Contacts & invites">
      <Button variant="quiet" icon="chevronLeft" title="Back" onPress={() => router.back()} />
      <ErrorText message={error} />
      <Card title="Private to you">
        <Body size="callout">
          Numbers stay on this phone, in the profile that saved them. They&apos;re
          never synced, shared with a match or put in a backup.
        </Body>
        <Body size="caption">
          An invitation doesn&apos;t let someone score. The match owner adds them in
          Cloud & following.
        </Body>
      </Card>
      {!account && (
        <EmptyState
          art="teams"
          title="Choose a profile first"
          message="Contacts belong to a local profile. Create or pick one in Me."
        />
      )}
      {account && (
        <Card title="Save a player’s number">
          <Choices
            label="Player"
            values={players.map((p) => ({ id: p.id, name: p.name }))}
            selected={player}
            onSelect={setPlayer}
          />
          <Field
            label="Phone number with country code"
            value={phone}
            onChangeText={setPhone}
            keyboardType="phone-pad"
            textContentType="telephoneNumber"
            autoComplete="tel"
          />
          <Button
            variant="primary"
            title="Save number"
            loading={busy}
            disabled={!player || !phone.trim()}
            onPress={() =>
              run(async (id) => {
                await contacts.set(id, player, phone);
                setPhone("");
              })
            }
          />
        </Card>
      )}
      {list.map((c) => (
        <Card
          key={c.playerId}
          title={players.find((p) => p.id === c.playerId)?.name ?? "Player"}
        >
          <Body tone="primary">{c.phone}</Body>
          <Button
            icon="share"
            title="Send an invitation"
            disabled={busy}
            onPress={() =>
              run(async () => {
                await Share.share({
                  message:
                    "Join me on Crick Routes. Sign in to your local profile and cloud account, then send me the cloud account ID shown under Cloud & following so I can add you as a scorer.",
                });
              })
            }
          />
          <Button
            variant="destructive"
            title="Remove the number"
            disabled={busy}
            onPress={() => run((id) => contacts.remove(id, c.playerId))}
          />
        </Card>
      ))}
    </Screen>
  );
}
