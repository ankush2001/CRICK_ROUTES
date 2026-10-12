import tokens from "../../../design/tokens.json";
export const colors = Object.fromEntries(
  Object.entries(tokens.color)
    .filter(([, v]) => "dark" in v)
    .map(([k, v]) => [k, (v as { dark: string }).dark]),
) as Record<Exclude<keyof typeof tokens.color, "contact">, string>;
export const spacing = tokens.spacing;
export const radius = tokens.radius;
