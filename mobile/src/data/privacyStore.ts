import type { Match } from "@crick-routes/core/src/scoring/types";
import { database } from "./database";
import { privatiseMatch } from "./privacy";

/**
 * The phone's junior players. If the setting can't be read this throws rather than share full
 * names by mistake (fail closed).
 */
export async function juniorIds(): Promise<Set<string>> {
  try {
    return await (await database()).privacy.juniors();
  } catch {
    throw new Error("Couldn't check which players are juniors, so nothing was shared. Try again.");
  }
}

/**
 * The one call every match export makes right before it builds a PDF, CSV or image: the match
 * with juniors by initials. Throws (so nothing is shared) if the junior list can't be read.
 */
export async function shareableMatch<M extends Match>(match: M): Promise<M> {
  return privatiseMatch(match, await juniorIds());
}
