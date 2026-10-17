import { database } from "./database";

/**
 * The phone's junior players. If the setting can't be read this throws rather than share full
 * names by mistake (fail closed); a build without the store returns none.
 */
export async function juniorIds(): Promise<Set<string>> {
  const db = await database();
  if (!db.privacy) return new Set();
  try {
    return await db.privacy.juniors();
  } catch {
    throw new Error("Couldn't check which players are juniors, so nothing was shared. Try again.");
  }
}
