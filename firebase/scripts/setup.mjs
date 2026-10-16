#!/usr/bin/env node
// Repeatable development setup. No billing, Cloud Functions or video Storage is enabled.
import { spawnSync } from "node:child_process";
import { readFileSync, mkdirSync, writeFileSync, rmSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { resolve, dirname } from "node:path";
const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const options = new Map(
  process.argv
    .slice(2)
    .filter((s) => s.includes("="))
    .map((s) => s.replace(/^--/, "").split("=")),
);
const project = options.get("project"),
  location = options.get("location");
if (
  !project ||
  !/^[-a-z0-9]{6,30}$/.test(project) ||
  !location ||
  !/^[a-z0-9-]+$/.test(location)
) {
  console.error(
    "Usage: node scripts/setup.mjs --project=YOUR_DEV_PROJECT --location=REGION [--apply] [--deploy]",
  );
  process.exit(1);
}
const apply = process.argv.includes("--apply"),
  deploy = process.argv.includes("--deploy");
const app = JSON.parse(
  readFileSync(resolve(root, "../mobile/app.json"), "utf8"),
).expo;
console.log(
  `Development Firebase project: ${project}\nFirestore location: ${location}\niOS: ${app.ios.bundleIdentifier}\nAndroid: ${app.android.package}\nDeployment: ${deploy ? "rules, indexes and follow Hosting" : "off"}`,
);
if (!apply) {
  console.log(
    "Dry run. Add --apply after firebase login to provision the project and download native configuration.",
  );
  process.exit(0);
}
const cli = resolve(root, "node_modules/firebase-tools/lib/bin/firebase.js");
function call(args, { scope = true } = {}) {
  const result = spawnSync(
    process.execPath,
    [
      cli,
      ...args,
      ...(scope ? ["--project", project] : []),
      "--json",
      "--non-interactive",
    ],
    { cwd: root, encoding: "utf8", maxBuffer: 4 * 1024 * 1024 },
  );
  let payload;
  try {
    payload = JSON.parse(result.stdout);
  } catch {
    throw new Error(
      `${args[0]} returned unreadable output. Inspect firebase-debug.log locally.`,
    );
  }
  if (result.status !== 0 || payload.status !== "success")
    throw new Error(payload.error ?? `${args[0]} failed`);
  return payload.result;
}
try {
  const projects = call(["projects:list"], { scope: false });
  if (!projects.some((p) => p.projectId === project))
    call(
      [
        "projects:create",
        project,
        "--display-name",
        "Crick Routes Development",
      ],
      { scope: false },
    );
  const databases = call(["firestore:databases:list"]);
  if (!databases.some((d) => d.name.endsWith("/databases/(default)")))
    call([
      "firestore:databases:create",
      "(default)",
      "--location",
      location,
      "--edition",
      "standard",
      "--delete-protection",
      "ENABLED",
    ]);
  let apps = call(["apps:list"]);
  for (const [platform, name, flag, value, file] of [
    [
      "IOS",
      "Crick Routes Expo iOS",
      "--bundle-id",
      app.ios.bundleIdentifier,
      "GoogleService-Info.plist",
    ],
    [
      "ANDROID",
      "Crick Routes Expo Android",
      "--package-name",
      app.android.package,
      "google-services.json",
    ],
    ["WEB", "Crick Routes Follow", null, null, null],
  ]) {
    let existing = apps.find(
      (a) =>
        a.platform === platform &&
        (platform === "WEB"
          ? a.displayName === name
          : // Newer CLIs report the bundle ID / package name as `namespace`.
            (platform === "IOS" ? a.bundleId : a.packageName) === value ||
            a.namespace === value),
    );
    if (!existing)
      existing = call([
        "apps:create",
        platform,
        name,
        ...(flag ? [flag, value] : []),
      ]);
    if (file) {
      const configDir = resolve(root, "../mobile/firebase");
      mkdirSync(configDir, { recursive: true });
      // apps:sdkconfig refuses to overwrite; the file is fully re-downloadable.
      rmSync(resolve(configDir, file), { force: true });
      call([
        "apps:sdkconfig",
        platform,
        existing.appId,
        "--out",
        resolve(configDir, file),
      ]);
    }
  }
  writeFileSync(
    resolve(root, ".firebaserc"),
    JSON.stringify({ projects: { development: project } }, null, 2) + "\n",
  );
  if (deploy)
    call(["deploy", "--only", "firestore:rules,firestore:indexes,hosting"]);
  console.log(
    "Project, Firestore and app registrations are ready. Configure Authentication providers in Firebase Console before sign-in testing. Native config files are ignored by Git.",
  );
  console.log(
    "Build environment: GOOGLE_SERVICES_PLIST=./firebase/GoogleService-Info.plist GOOGLE_SERVICES_JSON=./firebase/google-services.json",
  );
} catch (error) {
  console.error(error.message);
  process.exit(1);
}
