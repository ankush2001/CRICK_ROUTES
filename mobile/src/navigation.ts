export const destinations = [
  "Home",
  "Analysis",
  "Matches",
  "Teams",
  "Me",
] as const;
export type Destination = (typeof destinations)[number];
