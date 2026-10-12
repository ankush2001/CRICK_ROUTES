const { withPodfile } = require("expo/config-plugins");
const fs = require("node:fs/promises");
const path = require("node:path");
const dependencies = {
  CRContract: [],
  CRDomain: ["CRContract"],
  CREngines: ["CRDomain", "CRContract"],
  CRPoseVision: ["CREngines"],
  CRBallVision: ["CREngines"],
};
// Copy authoritative Swift sources only into generated native projects. No second tracked engine.
async function prepareCorePods(config) {
  const repository = path.resolve(config.modRequest.projectRoot, "..");
  const destination = path.join(
    config.modRequest.platformProjectRoot,
    "CrickRoutesCorePods",
  );
  for (const [name, deps] of Object.entries(dependencies)) {
    const folder = path.join(destination, name);
    await fs.mkdir(folder, { recursive: true });
    await fs.rm(path.join(folder, "Sources"), {
      force: true,
      recursive: true,
    });
    await fs.cp(
      path.join(repository, "ios", "Packages", "CRCore", "Sources", name),
      path.join(folder, "Sources"),
      { recursive: true },
    );
    await fs.writeFile(
      path.join(folder, `${name}.podspec`),
      `Pod::Spec.new do |s|\n  s.name = '${name}'\n  s.version = '1.0.0'\n  s.summary = 'Crick Routes authoritative Swift core'\n  s.author = 'Crick Routes'\n  s.homepage = 'https://github.com/ankush2001/CRICK_ROUTES'\n  s.license = { :type => 'Proprietary' }\n  s.source = { :git => 'https://github.com/ankush2001/CRICK_ROUTES.git' }\n  s.platform = :ios, '18.0'\n  s.swift_version = '6.0'\n  s.static_framework = true\n  s.source_files = 'Sources/**/*.swift'\n${deps.map((d) => `  s.dependency '${d}'`).join("\n")}\nend\n`,
    );
  }
  const marker = "# Crick Routes shared Swift core";
  let text = config.modResults.contents.replace(
    /\n  # Crick Routes shared Swift core[\s\S]*?  # End Crick Routes shared Swift core\n/g,
    "",
  );
  const pods = Object.keys(dependencies)
    .map((name) => `  pod '${name}', :path => './CrickRoutesCorePods/${name}'`)
    .join("\n");
  if (!/target ['"][^'"]+['"] do/.test(text))
    throw new Error(
      "CrAnalysis could not find the app target in the generated Podfile.",
    );
  config.modResults.contents = text.replace(
    /(target ['"][^'"]+['"] do)/,
    `$1\n  ${marker}\n${pods}\n  # End Crick Routes shared Swift core\n`,
  );
  return config;
}
module.exports = function withCrAnalysis(config) {
  return withPodfile(config, prepareCorePods);
};
module.exports.prepareCorePods = prepareCorePods;
