import { it, expect } from "vitest";
import { mkdtemp, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const { prepareCorePods } = require("../../modules/cr-analysis/app.plugin.js");
it("generates exact original Swift sources and an idempotent local Podfile integration", async () => {
  const temp = await mkdtemp(join(tmpdir(), "cr-native-plugin-"));
  try {
    const projectRoot = resolve(import.meta.dirname, "../..");
    const config = {
      modRequest: { projectRoot, platformProjectRoot: temp },
      modResults: {
        contents:
          "target 'CrickRoutes' do\n  use_expo_modules!\n  pod 'OtherLibrary'\nend\n",
      },
    };
    const first = (await prepareCorePods(config)).modResults.contents;
    const second = (await prepareCorePods(config)).modResults.contents;
    expect(first).toBe(second);
    expect(first).toContain("pod 'OtherLibrary'");
    expect(first.match(/pod 'CREngines'/g)).toHaveLength(1);
    const copied = await readFile(
      join(
        temp,
        "CrickRoutesCorePods/CREngines/Sources/OnDeviceAnalysis.swift",
      ),
      "utf8",
    );
    const original = await readFile(
      resolve(
        projectRoot,
        "../ios/Packages/CRCore/Sources/CREngines/OnDeviceAnalysis.swift",
      ),
      "utf8",
    );
    expect(copied).toBe(original);
    expect(
      await readFile(
        join(temp, "CrickRoutesCorePods/CRPoseVision/CRPoseVision.podspec"),
        "utf8",
      ),
    ).toContain("s.dependency 'CREngines'");
  } finally {
    await rm(temp, { recursive: true, force: true });
  }
});

it("retains the authoritative native high-frame-rate capture implementation exactly", async () => {
  const root = resolve(import.meta.dirname, "../../..");
  const copied = await readFile(
    join(root, "mobile/modules/cr-analysis/ios/LiveCaptureSupport.swift"),
    "utf8",
  );
  const original = await readFile(
    join(root, "ios/CrickRoutes/Features/LiveMode/LiveCapture.swift"),
    "utf8",
  );
  expect(copied).toBe(
    "// Exact original capture implementation; checked by analysisEnginePlugin.test.ts.\n#if os(iOS)\n" +
      original.replace(
        "@Observable\nfinal class LiveCaptureController",
        "@MainActor @Observable\nfinal class LiveCaptureController",
      ) +
      "\n#endif\n",
  );
});
