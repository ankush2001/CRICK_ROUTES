import type { Match } from "@crick-routes/core/src/scoring/types";
import { applyOperation, diffEvents, matchSummary } from "./syncProtocol";
import type { PendingEvent } from "./syncRepository";
import { syncRepository } from "./syncRepository";
export interface SyncRemote {
  ensure(cloudId: string, match: Match): Promise<void>;
  details(cloudId: string, match: Match): Promise<void>;
  verify?(cloudId: string, seq: number): Promise<void>;
  append(cloudId: string, event: PendingEvent): Promise<void>;
}
const running = new Map<string, Promise<void>>();
export async function waitForSyncUser(uid: string) {
  await Promise.allSettled(
    [...running.entries()]
      .filter(([key]) => key.startsWith(uid + "/"))
      .map(([, promise]) => promise),
  );
}
/** Only one writer per account/match. A pending operation is persisted before network I/O. */
export function drainSync(
  repo: ReturnType<typeof syncRepository>,
  uid: string,
  id: string,
  remote: SyncRemote,
  active: () => Promise<boolean>,
): Promise<void> {
  const key = `${uid}/${id}`;
  const old = running.get(key);
  if (old) return old;
  const job = drain().finally(() => running.delete(key));
  running.set(key, job);
  return job;
  async function check() {
    if (!(await active()))
      throw new Error("The active account changed. Sync paused.");
  }
  async function drain() {
    try {
      await check();
      let state = await repo.get(uid, id);
      if (!state) throw new Error("Sync record not found");
      if (state.status === "conflict")
        throw new Error("sync-conflict: choose which saved copy to keep.");
      if (state.role === "owner")
        await remote.ensure(state.cloudId, state.desired);
      for (;;) {
        await check();
        state = (await repo.get(uid, id))!;
        if (!state.pending) {
          const [op] = diffEvents(state.remoteEvents, state.desired.events);
          if (!op) {
            await remote.verify?.(state.cloudId, state.seq);
            if (state.role === "owner") {
              await check();
              await remote.details(state.cloudId, state.desired);
            }
            await check();
            const latest = (await repo.get(uid, id))!;
            if (latest.revision !== state.revision) continue;
            await repo.write({ ...latest, status: "synced", error: null });
            return;
          }
          const seq = state.seq + 1;
          state = await repo.write({
            ...state,
            pending: {
              seq,
              op,
              clientEventID: `expo-${state.cloudId}-${seq}-${state.revision}`,
              summary: matchSummary(
                {
                  ...state.desired,
                  events: applyOperation(state.remoteEvents, op),
                },
                seq,
              ),
            },
          });
        }
        await check();
        const pending = state.pending!;
        await remote.append(state.cloudId, pending);
        await check();
        const current = (await repo.get(uid, id))!;
        if (current.pending?.clientEventID !== pending.clientEventID)
          throw new Error("Sync state changed while sending.");
        await repo.write({
          ...current,
          seq: pending.seq,
          remoteEvents: applyOperation(current.remoteEvents, pending.op),
          pending: null,
          error: null,
        });
      }
    } catch (error) {
      const state = await repo.get(uid, id);
      if (state) {
        const message =
          error instanceof Error ? error.message : "Cloud sync failed";
        await repo.write({
          ...state,
          status: message.includes("sync-conflict") ? "conflict" : "failed",
          error: message,
        });
      }
      throw error;
    }
  }
}
