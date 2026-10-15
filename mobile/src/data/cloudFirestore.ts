import Constants from "expo-constants";
import { cloudActive, cloudEpoch, guardCloudRemote } from "./cloudLifecycle";
import { database } from "./database";
import { cloudAuth, cloudConfigured } from "./firebaseAuth";
import { auth } from "./auth";
import {
  rosterDocumentID,
  eventPayload,
  lineup,
  matchDetails,
  operationType,
  parseFollowID,
  followLink,
  followSnapshotState,
  rebuildCloudMatch,
  type Fields,
  type RemoteEvent,
} from "./syncProtocol";
import type { SyncRemote } from "./syncEngine";
import type {
  Match,
  ScoringPlayer,
  ScoringTeam,
} from "@crick-routes/core/src/scoring/types";
import { initials } from "./syncProtocol";
let connection: Promise<Awaited<ReturnType<typeof connect>>> | undefined;
async function connect() {
  if (!cloudConfigured())
    throw new Error(
      "Cloud is not configured in this build. Your data stays on this phone.",
    );
  const sdk = await import("@react-native-firebase/firestore");
  const app = await import("@react-native-firebase/app");
  const db = await sdk.initializeFirestore(app.getApp(), {
    persistence: false,
  });
  return { sdk, db };
}
export function cloudConnection() {
  return (connection ??= connect().catch((e) => {
    connection = undefined;
    throw e;
  }));
}
export async function cloudIdentity() {
  const book = await auth.get();
  const account = book.accounts.find((a) => a.id === book.currentId);
  const { instance } = await cloudAuth();
  if (
    !account?.firebaseUID ||
    instance.currentUser?.uid !== account.firebaseUID
  )
    throw new Error("Sign in to cloud for the active local profile in Me.");
  if (await (await database()).sync.isSuspended(account.firebaseUID))
    throw new Error(
      "Account deletion is pending. Sign in again if needed, then retry deletion.",
    );
  const epoch = cloudEpoch(account.firebaseUID);
  const accountId = account.id,
    uid = account.firebaseUID;
  return {
    uid,
    account,
    async active() {
      const b = await auth.get();
      return (
        cloudActive(uid, epoch) &&
        !(await (await database()).sync.isSuspended(uid)) &&
        b.currentId === accountId &&
        b.accounts.find((a) => a.id === accountId)?.firebaseUID === uid &&
        instance.currentUser?.uid === uid
      );
    },
  };
}
export async function firestoreRemote(
  identity: Awaited<ReturnType<typeof cloudIdentity>>,
) {
  const { sdk, db } = await cloudConnection();
  const check = async () => {
    if (!(await identity.active()))
      throw new Error("The active account changed. Sync paused.");
  };
  const ref = (id: string) => sdk.doc(db, `matches/${parseFollowID(id)}`);
  const remote: SyncRemote = {
    async verify(id, seq) {
      await check();
      const doc = await sdk.getDocFromServer(ref(id));
      if (doc.data()?.lastSeq !== seq)
        throw new Error(
          "sync-conflict: cloud score changed. Choose which copy to keep.",
        );
    },
    async ensure(id, match) {
      if (
        match.players.some(
          (p) =>
            p.id.includes("/") ||
            p.id === "." ||
            p.id === ".." ||
            p.id.length > 1000,
        )
      )
        throw new Error(
          "This imported match contains player IDs that cannot be uploaded. Keep its local copy.",
        );
      await check();
      try {
        const d = await sdk.getDocFromServer(ref(id));
        if (d.exists()) {
          if (d.data()?.ownerAccountID !== identity.uid)
            throw new Error("Only the match owner can upload this copy.");
          return;
        }
      } catch (e) {
        if (
          !(e instanceof Error) ||
          !("code" in e) ||
          !String(e.code).includes("permission-denied")
        )
          throw e;
      }
      await check();
      await sdk.setDoc(ref(id), {
        ...matchDetails(match, identity.uid),
        lastSeq: 0,
        createdAt: sdk.serverTimestamp(),
        updatedAt: sdk.serverTimestamp(),
      });
    },
    async details(id, match) {
      await check();
      const d = matchDetails(match, identity.uid);
      delete d.scorerAccountIDs;
      const batch = sdk.writeBatch(db);
      batch.update(ref(id), { ...d, updatedAt: sdk.serverTimestamp() });
      for (const [player, fields] of Object.entries(lineup(match)))
        batch.set(sdk.doc(db, `matches/${id}/lineup/${player}`), fields);
      await check();
      await batch.commit();
    },
    async append(id, p) {
      await check();
      await sdk.runTransaction(db, async (tx) => {
        await check();
        const m = await tx.get(ref(id));
        const eRef = sdk.doc(db, `matches/${id}/events/${p.seq}`);
        const existing = await tx.get(eRef);
        if (existing.exists()) {
          if (existing.data()?.clientEventID === p.clientEventID) return;
          throw new Error("sync-conflict: another scorer sent changes first.");
        }
        if (m.data()?.lastSeq !== p.seq - 1)
          throw new Error("sync-conflict: cloud sequence changed.");
        await check();
        tx.set(eRef, {
          seq: p.seq,
          type: operationType(p.op),
          payload: eventPayload(p.op),
          authorAccountID: identity.uid,
          createdAt: sdk.serverTimestamp(),
          clientEventID: p.clientEventID,
        });
        tx.update(ref(id), {
          lastSeq: p.seq,
          summary: p.summary,
          updatedAt: sdk.serverTimestamp(),
        });
      });
    },
  };
  return guardCloudRemote(identity.uid, {
    ...remote,
    async setFollow(id: string, enabled: boolean) {
      await check();
      // Build the link first, so a misconfigured site never leaves a link on that nobody got.
      const url = followLink(
        id,
        Constants.expoConfig?.extra?.followBaseURL,
        db.app.options.projectId,
      );
      const expiresAt = new Date(Date.now() + 6 * 24 * 60 * 60 * 1000);
      await sdk.updateDoc(ref(id), {
        follow: enabled
          ? { enabled: true, expiresAt: sdk.Timestamp.fromDate(expiresAt) }
          : { enabled: false },
        updatedAt: sdk.serverTimestamp(),
      });
      return url;
    },
    async setScorers(id: string, uids: string[]) {
      await check();
      const clean = [...new Set(uids.map((s) => s.trim()).filter(Boolean))];
      if (
        clean.length > 20 ||
        clean.some((s) => s.length > 128 || s.includes("/"))
      )
        throw new Error("Use up to 20 valid Firebase account IDs.");
      await sdk.updateDoc(ref(id), {
        scorerAccountIDs: clean,
        updatedAt: sdk.serverTimestamp(),
      });
    },
    async listMatches() {
      await check();
      const [owned, scoring] = await Promise.all([
        sdk.getDocsFromServer(
          sdk.query(
            sdk.collection(db, "matches"),
            sdk.where("ownerAccountID", "==", identity.uid),
          ),
        ),
        sdk.getDocsFromServer(
          sdk.query(
            sdk.collection(db, "matches"),
            sdk.where("scorerAccountIDs", "array-contains", identity.uid),
          ),
        ),
      ]);
      await check();
      return [
        ...new Map(
          [...owned.docs, ...scoring.docs].map((d) => [
            d.id,
            { id: d.id, fields: d.data() as Fields },
          ]),
        ).values(),
      ];
    },
    async restoreRoster() {
      await check();
      const [teams, players] = await Promise.all([
        sdk.getDocsFromServer(
          sdk.query(
            sdk.collection(db, "teams"),
            sdk.where("ownerAccountID", "==", identity.uid),
          ),
        ),
        sdk.getDocsFromServer(
          sdk.query(
            sdk.collection(db, "players"),
            sdk.where("ownerAccountID", "==", identity.uid),
          ),
        ),
      ]);
      await check();
      return {
        teams: teams.docs.map((d) => {
          const t = d.data();
          return {
            id: t.localID,
            name: t.name,
            shortName: t.shortName,
            colorHex: t.colorHex,
            playerIDs: t.playerIDs,
          } as ScoringTeam;
        }),
        players: players.docs.map((d) => {
          const p = d.data();
          return {
            id: p.localID,
            name: p.displayName,
            ...(p.role ? { role: p.role } : {}),
            ...(p.battingHand ? { battingHand: p.battingHand } : {}),
            ...(p.bowlingStyle ? { bowlingStyle: p.bowlingStyle } : {}),
          } as ScoringPlayer;
        }),
      };
    },
    async syncRoster(teams: ScoringTeam[], players: ScoringPlayer[]) {
      await check();
      const writes: [string, Fields][] = [
        [
          "users/" + identity.uid,
          {
            displayName: identity.account.displayName.slice(0, 60),
            initials: initials(identity.account.displayName),
            localAccountID: identity.account.id,
            createdAt: sdk.Timestamp.fromDate(
              new Date(identity.account.createdAt),
            ),
            updatedAt: sdk.serverTimestamp(),
          },
        ],
        ...teams.map((t): [string, Fields] => [
          `teams/${rosterDocumentID(identity.uid, t.id)}`,
          {
            ownerAccountID: identity.uid,
            memberAccountIDs: [],
            name: t.name.slice(0, 80),
            shortName: t.shortName,
            colorHex: t.colorHex,
            playerIDs: t.playerIDs,
            localID: t.id,
            updatedAt: sdk.serverTimestamp(),
          },
        ]),
        ...players.map((p): [string, Fields] => [
          `players/${rosterDocumentID(identity.uid, p.id)}`,
          {
            ownerAccountID: identity.uid,
            displayName: p.name.slice(0, 60),
            initials: initials(p.name),
            isJunior: true,
            localID: p.id,
            ...(p.role ? { role: p.role } : {}),
            ...(p.battingHand ? { battingHand: p.battingHand } : {}),
            ...(p.bowlingStyle ? { bowlingStyle: p.bowlingStyle } : {}),
            updatedAt: sdk.serverTimestamp(),
          },
        ]),
      ];
      for (let n = 0; n < writes.length; n += 400) {
        await check();
        const b = sdk.writeBatch(db);
        for (const [path, fields] of writes.slice(n, n + 400))
          b.set(sdk.doc(db, path), fields);
        await b.commit();
      }
    },
    async deleteMatch(id: string) {
      await check();
      const people = await sdk.getDocsFromServer(
        sdk.collection(db, `matches/${parseFollowID(id)}/lineup`),
      );
      const b = sdk.writeBatch(db);
      people.docs.forEach((p) => b.delete(p.ref));
      b.delete(ref(id));
      await check();
      await b.commit();
    },
  });
}
export async function downloadCloudMatch(
  id: string,
): Promise<{ match: Match; seq: number; owner: string }> {
  const { sdk, db } = await cloudConnection();
  id = parseFollowID(id);
  const [doc, people, events] = await Promise.all([
    sdk.getDocFromServer(sdk.doc(db, `matches/${id}`)),
    sdk.getDocsFromServer(sdk.collection(db, `matches/${id}/lineup`)),
    sdk.getDocsFromServer(
      sdk.query(sdk.collection(db, `matches/${id}/events`), sdk.orderBy("seq")),
    ),
  ]);
  if (!doc.exists()) throw new Error("This match is unavailable.");
  const fields = doc.data()!;
  return {
    match: rebuildCloudMatch(
      fields,
      people.docs.map((p) => ({ id: p.id, fields: p.data() })),
      events.docs.map((e) => e.data() as unknown as RemoteEvent),
    ),
    seq: fields.lastSeq as number,
    owner: fields.ownerAccountID as string,
  };
}
export async function listenFollow(
  id: string,
  update: (value: Fields) => void,
  error: (error: Error) => void,
) {
  const { sdk, db } = await cloudConnection();
  id = parseFollowID(id);
  let current: Fields | null = null;
  let names: Fields = {};
  const publish = () => {
    if (current) update({ ...current, lineup: names });
  };
  const stopMatch = sdk.onSnapshot(
    sdk.doc(db, `matches/${id}`),
    { includeMetadataChanges: true },
    (snap) => {
      const state = followSnapshotState(snap.exists(), snap.metadata.fromCache);
      // Offline before the server answers: an unknown match isn't an unavailable one.
      if (state === "waiting") return;
      if (state === "gone") {
        current = null;
        error(new Error("This follow link is unavailable."));
        return;
      }
      const data = snap.data()!,
        expires = data.follow?.expiresAt?.toMillis?.();
      if (data.follow?.enabled !== true || !expires || expires <= Date.now()) {
        current = null;
        error(new Error("The follow link expired or was switched off."));
        return;
      }
      current = { ...data, expiresAt: expires };
      publish();
    },
    error,
  );
  const stopLineup = sdk.onSnapshot(
    sdk.collection(db, `matches/${id}/lineup`),
    (snap) => {
      names = Object.fromEntries(
        snap.docs.map((p) => [p.id, p.data().publicName]),
      );
      publish();
    },
    error,
  );
  return () => {
    stopMatch();
    stopLineup();
  };
}

/** Matches' append-only events remain inaccessible after deleting their parent, per rules. */
export async function deleteOwnedCloudDocuments(
  uid: string,
  accountId: string,
) {
  const { sdk, db } = await cloudConnection();
  const { instance } = await cloudAuth();
  const check = async () => {
    const book = await auth.get();
    if (book.currentId !== accountId || instance.currentUser?.uid !== uid)
      throw new Error(
        "The account changed during deletion. Sign in to the original account to retry.",
      );
  };
  await check();
  const matches = await sdk.getDocsFromServer(
    sdk.query(
      sdk.collection(db, "matches"),
      sdk.where("ownerAccountID", "==", uid),
    ),
  );
  for (const m of matches.docs) {
    await check();
    const lineup = await sdk.getDocsFromServer(
      sdk.collection(db, `matches/${m.id}/lineup`),
    );
    for (let start = 0; start < lineup.docs.length; start += 400) {
      await check();
      const batch = sdk.writeBatch(db);
      lineup.docs.slice(start, start + 400).forEach((p) => batch.delete(p.ref));
      await batch.commit();
    }
    await check();
    await sdk.deleteDoc(m.ref);
  }
  for (const collection of ["teams", "players"]) {
    await check();
    const docs = await sdk.getDocsFromServer(
      sdk.query(
        sdk.collection(db, collection),
        sdk.where("ownerAccountID", "==", uid),
      ),
    );
    for (let start = 0; start < docs.docs.length; start += 400) {
      await check();
      const batch = sdk.writeBatch(db);
      docs.docs.slice(start, start + 400).forEach((d) => batch.delete(d.ref));
      await batch.commit();
    }
  }
  await check();
  const privateDocs = await sdk.getDocsFromServer(
    sdk.collection(db, `users/${uid}/private`),
  );
  for (let start = 0; start < privateDocs.docs.length; start += 400) {
    await check();
    const batch = sdk.writeBatch(db);
    privateDocs.docs
      .slice(start, start + 400)
      .forEach((d) => batch.delete(d.ref));
    await batch.commit();
  }
  await check();
  await sdk.deleteDoc(sdk.doc(db, `users/${uid}`));
}
