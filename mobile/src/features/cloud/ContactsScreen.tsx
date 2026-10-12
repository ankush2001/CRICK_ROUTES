import { useCallback, useRef, useState } from "react";
import { Share } from "react-native";
import { useFocusEffect } from "expo-router";
import {
  Body,
  Button,
  Card,
  Choices,
  ErrorText,
  Field,
  Screen,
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
    <Screen title="Player contacts & invites">
      <ErrorText message={error} />
      <Card title="Private to your profile">
        <Body>
          Numbers stay securely on this phone, visible only in the local profile
          that saved them. They are excluded from cloud sync, shared matches and
          backups.
        </Body>
        <Body>
          Invites do not grant scoring permission. A match owner adds the
          recipient’s cloud account ID in Cloud & following.
        </Body>
      </Card>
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
          />
          <Button
            title="Save contact"
            disabled={busy || !player}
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
          <Body>{c.phone}</Body>
          <Button
            title="Share invitation"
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
            title="Remove private number"
            disabled={busy}
            onPress={() => run((id) => contacts.remove(id, c.playerId))}
          />
        </Card>
      ))}
    </Screen>
  );
}
