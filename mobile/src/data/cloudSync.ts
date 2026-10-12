import type { Match } from "@crick-routes/core/src/scoring/types";
import { auth } from "./auth";
import { database } from "./database";
import { cloudConfigured } from "./firebaseAuth";
import { cloudIdentity, firestoreRemote } from "./cloudFirestore";
import { drainSync } from "./syncEngine";
/** Call after a successful local save. Only matches the user opted into cloud are queued. */
export async function queueMatchForSync(match: Match): Promise<void> {
  if (!cloudConfigured()) return;
  const book = await auth.get(),
    account = book.accounts.find((a) => a.id === book.currentId);
  if (!account?.firebaseUID) return;
  const d = await database(),
    existing = await d.sync.get(account.firebaseUID, match.config.id);
  if (!existing) return;
  await d.sync.enqueue(
    account.firebaseUID,
    match,
    existing.cloudId,
    existing.role,
  );
}
/** Foreground/manual retry reconciles accepted local saves, including a crash before enqueue. */
export async function retryCloudSync(): Promise<void> {
  if (!cloudConfigured()) return;
  const identity = await cloudIdentity(),
    d = await database(),
    remote = await firestoreRemote(identity);
  for (const r of await d.sync.list(identity.uid)) {
    if (!(await identity.active())) return;
    if (r.status === "conflict") continue;
    const local = await d.matches.get(r.localId);
    if (local)
      await d.sync.enqueue(identity.uid, local.match, r.cloudId, r.role);
    try {
      await drainSync(d.sync, identity.uid, r.localId, remote, identity.active);
    } catch {
      /* The persisted record exposes failure/conflict in Cloud & following. */
    }
  }
}
