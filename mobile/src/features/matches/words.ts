/** Human words for scoring ids, shown and spoken instead of raw enum values. */
export const extraWords: Record<string, string> = {
  none: "None",
  wide: "Wide",
  noBall: "No-ball",
  bye: "Bye",
  legBye: "Leg bye",
};

export const dismissalWords: Record<string, string> = {
  none: "Not out",
  bowled: "Bowled",
  caught: "Caught",
  lbw: "LBW",
  runOut: "Run out",
  stumped: "Stumped",
  hitWicket: "Hit wicket",
  retiredOut: "Retired out",
  obstructingField: "Obstructing the field",
};

export const formatWords: Record<string, string> = {
  standard: "Standard",
  box: "Box cricket",
  gully: "Gully",
  custom: "Custom rules",
};

/** `{id, name}` options for a choice list, in the given order, with words for the names. */
export const worded = (ids: readonly string[], words: Record<string, string>) =>
  ids.map((id) => ({ id, name: words[id] ?? id }));
