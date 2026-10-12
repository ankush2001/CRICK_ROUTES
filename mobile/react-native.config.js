// Local-only development builds must not initialize Firebase without its platform files.
const enabled = Boolean(
  process.env.GOOGLE_SERVICES_PLIST && process.env.GOOGLE_SERVICES_JSON,
);
module.exports = {
  dependencies: enabled
    ? {}
    : Object.fromEntries(
        ["app", "auth", "firestore"].map((name) => [
          `@react-native-firebase/${name}`,
          { platforms: { ios: null, android: null } },
        ]),
      ),
};
