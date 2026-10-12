import { suspendCloud, waitCloudIdle } from "./cloudLifecycle";
export interface DeletionSteps {
  markDeleting(): Promise<void>;
  waitForSync(): Promise<void>;
  deleteOwnedCloudData(): Promise<void>;
  deleteIdentity(): Promise<void>;
  clearQueue(): Promise<void>;
  markDeleted(): Promise<void>;
}
/** A failed partial deletion stays paused across launches. Retrying is safe and explicit. */
export async function deleteCloudData(uid: string, steps: DeletionSteps) {
  suspendCloud(uid);
  await steps.markDeleting();
  await steps.waitForSync();
  await waitCloudIdle(uid);
  await steps.deleteOwnedCloudData();
  await steps.deleteIdentity();
  await steps.clearQueue();
  await steps.markDeleted();
}
