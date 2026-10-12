import type { SqlDriver } from "./teamRepository";
export interface Preferences {
  defaultHand: "RIGHT" | "LEFT";
  autoSavePhotos: boolean;
}
const defaults: Preferences = { defaultHand: "RIGHT", autoSavePhotos: false };
function valid(value: Preferences) {
  if (
    !["RIGHT", "LEFT"].includes(value.defaultHand) ||
    typeof value.autoSavePhotos !== "boolean"
  )
    throw new Error("Invalid app settings.");
  return {
    defaultHand: value.defaultHand,
    autoSavePhotos: value.autoSavePhotos,
  };
}
export function preferencesRepository(db: SqlDriver) {
  return {
    async initialize() {
      await db.run(
        "CREATE TABLE IF NOT EXISTS mobile_preferences(id INTEGER PRIMARY KEY CHECK(id=1),payload TEXT NOT NULL)",
      );
    },
    async get(): Promise<Preferences> {
      const [row] = await db.all<{ payload: string }>(
        "SELECT payload FROM mobile_preferences WHERE id=1",
      );
      return row ? valid(JSON.parse(row.payload)) : { ...defaults };
    },
    async save(value: Preferences) {
      const data = valid(value);
      await db.run(
        "INSERT INTO mobile_preferences(id,payload) VALUES(1,?) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload",
        JSON.stringify(data),
      );
      return data;
    },
  };
}
