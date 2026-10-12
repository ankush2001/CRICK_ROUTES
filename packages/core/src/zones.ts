import pace from "../../../contract/config/zones.pace.json";
import spin from "../../../contract/config/zones.spin.json";
export function classifyPitch(
  x: number,
  y: number,
  bowlerType: string | null = null,
) {
  if (!Number.isFinite(x) || !Number.isFinite(y)) return null;
  const config = bowlerType === "SPIN" ? spin : pace;
  const find = (bands: typeof config.line, v: number) =>
    bands.find(
      (b) =>
        (b.minM === null || v >= b.minM) && (b.maxM === null || v < b.maxM),
    )?.zone;
  const line = find(config.line, x),
    length = find(config.length, y);
  return line && length ? { line, length } : null;
}
