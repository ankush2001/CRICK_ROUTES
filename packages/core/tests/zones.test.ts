import { it, expect } from "vitest";
import { classifyPitch } from "../src/zones";
import pace from "../../../contract/config/zones.pace.json";
import spin from "../../../contract/config/zones.spin.json";
it("uses half-open versioned length bands", () => {
  for (const [type, config] of [
    ["PACE", pace],
    ["SPIN", spin],
  ] as const)
    for (const band of config.length) {
      if (band.minM !== null)
        expect(classifyPitch(0, band.minM, type)?.length).toBe(band.zone);
      if (band.maxM !== null)
        expect(classifyPitch(0, band.maxM, type)?.length).not.toBe(band.zone);
    }
});
it("keeps coordinates in batter frame and rejects NaN", () => {
  expect(classifyPitch(NaN, 4)).toBeNull();
  expect(classifyPitch(0, Infinity)).toBeNull();
  expect(classifyPitch(-1, 4)?.line).not.toEqual(classifyPitch(1, 4)?.line);
});
