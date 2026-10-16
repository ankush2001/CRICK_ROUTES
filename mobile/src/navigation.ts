/** The five main destinations, in the original SwiftUI app's tab order. */
export const destinations = [
  "Home",
  "Matches",
  "Analysis",
  "Teams",
  "Me",
] as const;
export type Destination = (typeof destinations)[number];

/** Tab bar entries: route file, title and icon (our SVG cricket set). */
export const tabs: readonly { route: string; title: Destination; icon: string }[] = [
  { route: "index", title: "Home", icon: "home" },
  { route: "matches", title: "Matches", icon: "matches" },
  { route: "analysis", title: "Analysis", icon: "analysis" },
  { route: "teams", title: "Teams", icon: "teams" },
  { route: "me", title: "Me", icon: "me" },
];
