import type { SharePayload } from "@crick-routes/core/src/scoring/transfer";
export function receiveSharedMatch(
  payload: Exclude<SharePayload, { kind: "team" }>,
  recipientId: string | null,
) {
  if (payload.kind === "match")
    return { match: payload.match, access: "snapshot" as const };
  if (!recipientId)
    throw Error(
      "Create or select a local profile in Me before receiving a scoring handover.",
    );
  return {
    match: {
      ...payload.match,
      config: {
        ...payload.match.config,
        ownerAccountID:
          payload.match.config.ownerAccountID ??
          payload.info.fromAccountID ??
          recipientId,
        scorerAccountIDs: [recipientId],
      },
    },
    access: "editable" as const,
  };
}
