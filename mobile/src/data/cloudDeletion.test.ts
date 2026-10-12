import { it, expect } from "vitest";
import { deleteCloudData } from "./cloudDeletion";
import { trackCloud, cloudActive, cloudEpoch } from "./cloudLifecycle";
it("waits for an in-flight write and invalidates its epoch before deleting", async () => {
  const uid = "deletion-test",
    epoch = cloudEpoch(uid),
    order: string[] = [];
  let release!: () => void;
  const pending = trackCloud(uid, async () => {
    await new Promise<void>((r) => (release = r));
    order.push("write complete");
  });
  await Promise.resolve();
  const deletion = deleteCloudData(uid, {
    async markDeleting() {
      order.push("mark");
    },
    async waitForSync() {},
    async deleteOwnedCloudData() {
      order.push("data");
    },
    async deleteIdentity() {
      order.push("identity");
    },
    async clearQueue() {
      order.push("clear");
    },
    async markDeleted() {
      order.push("deleted");
    },
  });
  await Promise.resolve();
  expect(cloudActive(uid, epoch)).toBe(false);
  await expect(trackCloud(uid, async () => {})).rejects.toThrow("paused");
  release();
  await pending;
  await deletion;
  expect(order).toEqual([
    "mark",
    "write complete",
    "data",
    "identity",
    "clear",
    "deleted",
  ]);
});
it("does not clear the queue or identity when cloud cleanup fails", async () => {
  let destroyed = false;
  await expect(
    deleteCloudData("failure-test", {
      async markDeleting() {},
      async waitForSync() {},
      async deleteOwnedCloudData() {
        throw new Error("offline");
      },
      async deleteIdentity() {
        destroyed = true;
      },
      async clearQueue() {
        destroyed = true;
      },
      async markDeleted() {
        destroyed = true;
      },
    }),
  ).rejects.toThrow("offline");
  expect(destroyed).toBe(false);
  await expect(trackCloud("failure-test", async () => {})).rejects.toThrow(
    "paused",
  );
});
