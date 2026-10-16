import type { SqlDriver } from "./teamRepository";
/** When the scoring screen asks where the ball went. */
export type ShotPrompt = "off" | "boundaries" | "every";
const shotPrompts: readonly ShotPrompt[] = ["off", "boundaries", "every"];
export interface Preferences {
  defaultHand: "RIGHT" | "LEFT";
  autoSavePhotos: boolean;
  /** Scoring haptics for boundaries and wickets. Missing in older saves: on. */
  haptics: boolean;
  /** Scoring screen in Sunlight mode, remembered on this phone. Missing in older saves: off. */
  sunlight: boolean;
  /** "Where did it go?" after a ball: off, boundaries only, or every scoring shot. Missing: boundaries. */
  shotPlacement: ShotPrompt;
}
/** What callers may save: fields added after the first release are optional. */
export type PreferencesInput = Omit<Preferences, "haptics" | "sunlight" | "shotPlacement"> & {
  haptics?: boolean;
  sunlight?: boolean;
  shotPlacement?: ShotPrompt;
};
const defaults: Preferences = {
  defaultHand: "RIGHT",
  autoSavePhotos: false,
  haptics: true,
  sunlight: false,
  shotPlacement: "boundaries",
};
function valid(value: PreferencesInput): Preferences {
  if (
    !["RIGHT", "LEFT"].includes(value.defaultHand) ||
    typeof value.autoSavePhotos !== "boolean" ||
    (value.haptics !== undefined && typeof value.haptics !== "boolean") ||
    (value.sunlight !== undefined && typeof value.sunlight !== "boolean") ||
    (value.shotPlacement !== undefined && !shotPrompts.includes(value.shotPlacement))
  )
    throw new Error("Invalid app settings.");
  return {
    defaultHand: value.defaultHand,
    autoSavePhotos: value.autoSavePhotos,
    haptics: value.haptics ?? true,
    sunlight: value.sunlight ?? false,
    shotPlacement: value.shotPlacement ?? "boundaries",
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
    async save(value: PreferencesInput) {
      const data = valid(value);
      await db.run(
        "INSERT INTO mobile_preferences(id,payload) VALUES(1,?) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload",
        JSON.stringify(data),
      );
      return data;
    },
  };
}
