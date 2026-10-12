import { openDatabaseAsync } from "expo-sqlite";
import { teamRepository } from "./teamRepository";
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
  return { teams };
}
export function database() {
  return (ready ??= initialize().catch((error) => {
    ready = undefined;
    throw error;
  }));
}
