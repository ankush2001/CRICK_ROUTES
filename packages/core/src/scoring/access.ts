import type { Match } from "./types";
export function canScore(
  match: Match,
  account: { id: string; firebaseUID?: string } | null | undefined,
): boolean {
  const owner = match.config.ownerAccountID;
  if (!owner) return true;
  if (!account) return false;
  const ids = [
    account.id,
    account.firebaseUID,
    account.firebaseUID ? `cloud:${account.firebaseUID}` : undefined,
  ].filter((v): v is string => !!v);
  return (
    ids.includes(owner) ||
    (match.config.scorerAccountIDs ?? []).some((id) => ids.includes(id))
  );
}
