/** Account epochs cancel stale work; tracked calls let deletion wait for already-sent writes. */
const epochs = new Map<string, number>();
const suspended = new Set<string>();
const operations = new Map<string, Set<Promise<unknown>>>();
export const cloudEpoch = (uid: string) => epochs.get(uid) ?? 0;
export const cloudActive = (uid: string, epoch: number) =>
  !suspended.has(uid) && cloudEpoch(uid) === epoch;
export function suspendCloud(uid: string) {
  suspended.add(uid);
  epochs.set(uid, cloudEpoch(uid) + 1);
}
export async function waitCloudIdle(uid: string) {
  await Promise.allSettled([...(operations.get(uid) ?? [])]);
}
export function trackCloud<T>(
  uid: string,
  operation: () => Promise<T>,
): Promise<T> {
  if (suspended.has(uid))
    return Promise.reject(
      new Error("Account deletion is in progress. Cloud writes are paused."),
    );
  const active = operations.get(uid) ?? new Set<Promise<unknown>>();
  operations.set(uid, active);
  const job = Promise.resolve()
    .then(() => {
      if (suspended.has(uid))
        throw new Error(
          "Account deletion is in progress. Cloud writes are paused.",
        );
      return operation();
    })
    .finally(() => active.delete(job));
  active.add(job);
  return job;
}
export function guardCloudRemote<T extends object>(uid: string, remote: T): T {
  return new Proxy(remote, {
    get(target, key) {
      const value = Reflect.get(target, key);
      return typeof value === "function"
        ? (...args: unknown[]) =>
            trackCloud(uid, () => value.apply(target, args))
        : value;
    },
  });
}
