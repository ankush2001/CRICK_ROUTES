import { dismissalRepository } from "../features/dismissals/repository";
import { speedGunRepository } from "../features/speedGun/repository";
import { cameraLinkRepository } from "../features/cameraLink/repository";
import { removeAccountData } from "./accountData";
import { preferencesRepository } from "./preferencesRepository";
import { privacyRepository } from "./privacy";
import { openDatabaseAsync } from "expo-sqlite";
import { matchRepository } from "./matchRepository";
import { teamRepository } from "./teamRepository";
import { rosterRepository } from "./rosterRepository";
import { sessionRepository } from "./sessionRepository";
import { backupRepository, type Transaction } from "./backupRepository";
import { syncRepository } from "./syncRepository";
import { videoDraftRepository } from "./videoDraftRepository";
let ready: ReturnType<typeof initialize> | undefined;
async function initialize() {
  const db = await openDatabaseAsync("crick-routes-migration.db");
  await db.execAsync("PRAGMA journal_mode = WAL; PRAGMA synchronous = FULL;");
  const teams = teamRepository({
    run: (sql, ...params) => db.runAsync(sql, ...params),
    all: <T>(sql: string, ...params: (string | number)[]) =>
      db.getAllAsync<T>(sql, ...params),
  });
  await teams.initialize();
  const matches = matchRepository({
    run: (sql, ...params) => db.runAsync(sql, ...params),
    all: <T>(sql: string, ...params: (string | number)[]) =>
      db.getAllAsync<T>(sql, ...params),
  });
  await matches.initialize();
  const roster = rosterRepository({
    run: (sql, ...params) => db.runAsync(sql, ...params),
    all: <T>(sql: string, ...params: (string | number)[]) =>
      db.getAllAsync<T>(sql, ...params),
  });
  await roster.initialize(await teams.list());
  const sessions = sessionRepository({
    run: (sql, ...params) => db.runAsync(sql, ...params),
    all: <T>(sql: string, ...params: (string | number)[]) =>
      db.getAllAsync<T>(sql, ...params),
  });
  await sessions.initialize();
  const transaction: Transaction = async (body) => {
    let value: Awaited<ReturnType<typeof body>> | undefined;
    await db.withExclusiveTransactionAsync(async (tx) => {
      value = await body({
        run: (sql, ...params) => tx.runAsync(sql, ...params),
        all: <T>(sql: string, ...params: (string | number)[]) =>
          tx.getAllAsync<T>(sql, ...params),
      });
    });
    return value as Awaited<ReturnType<typeof body>>;
  };
  const backups = backupRepository(
    {
      run: (sql, ...params) => db.runAsync(sql, ...params),
      all: <T>(sql: string, ...params: (string | number)[]) =>
        db.getAllAsync<T>(sql, ...params),
    },
    transaction,
  );
  await backups.initialize();
  const sync = syncRepository({
    run: (sql, ...p) => db.runAsync(sql, ...p),
    all: <T>(sql: string, ...p: (string | number)[]) =>
      db.getAllAsync<T>(sql, ...p),
  });
  await sync.initialize();
  const videoDrafts = videoDraftRepository({
    run: (sql, ...p) => db.runAsync(sql, ...p),
    all: <T>(sql: string, ...p: (string | number)[]) =>
      db.getAllAsync<T>(sql, ...p),
  });
  await videoDrafts.initialize();
  const preferences = preferencesRepository({
    run: (sql, ...p) => db.runAsync(sql, ...p),
    all: <T>(sql: string, ...p: (string | number)[]) =>
      db.getAllAsync<T>(sql, ...p),
  });
  await preferences.initialize();
  const extraDriver = {
    run: (sql: string, ...p: (string | number)[]) => db.runAsync(sql, ...p),
    all: <T>(sql: string, ...p: (string | number)[]) =>
      db.getAllAsync<T>(sql, ...p),
  };
  const dismissals = dismissalRepository(extraDriver, transaction);
  await dismissals.initialize();
  const spells = speedGunRepository(extraDriver),
    cameraLink = cameraLinkRepository(extraDriver);
  await spells.initialize();
  await cameraLink.initialize();
  const privacy = privacyRepository(extraDriver);
  await privacy.initialize();
  return {
    privacy,
    dismissals,
    spells,
    cameraLink,
    teams,
    matches,
    roster,
    sessions,
    backups,
    sync,
    videoDrafts,
    preferences,
    async completeVideoDeletion(uri: string) {
      await db.runAsync(
        "DELETE FROM mobile_video_deletion_queue WHERE uri=?",
        uri,
      );
    },
    async removeAccountData(accountId: string, last: boolean) {
      const uris = await transaction((d) =>
        removeAccountData(d, accountId, last),
      );
      if (last) await roster.initialize();
      return uris;
    },
  };
}
export function database() {
  return (ready ??= initialize().catch((error) => {
    ready = undefined;
    throw error;
  }));
}
