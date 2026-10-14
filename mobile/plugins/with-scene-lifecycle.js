const { withAppDelegate, withInfoPlist } = require("expo/config-plugins");

// iOS 27 terminates apps at launch unless they adopt the UIScene life cycle. Expo 57 ships
// ExpoAppSceneDelegate for this, but its prebuild template does not use it yet: the app delegate
// must hand over its React Native factory and leave window creation to the scene delegate.
const sceneDelegateClass = "EXExpoAppSceneDelegate";
// Other plugins (e.g. @react-native-firebase/app's FirebaseApp.configure()) may insert generated
// lines inside this block; they are captured and kept.
const appDelegateWindowStart = /\n#if os\(iOS\) \|\| os\(tvOS\)\n\s*window = UIWindow\(frame: UIScreen\.main\.bounds\)\n([\s\S]*?)\s*factory\.startReactNative\([\s\S]*?\)\n#endif\n/;

function withSceneAppDelegate(config) {
  return withAppDelegate(config, (mod) => {
    if (mod.modResults.language !== "swift") {
      throw new Error("with-scene-lifecycle expects a Swift AppDelegate.");
    }
    let source = mod.modResults.contents;
    if (!source.includes("ExpoReactNativeFactoryProvider")) {
      const declaration = "class AppDelegate: ExpoAppDelegate {";
      if (!source.includes(declaration) || !appDelegateWindowStart.test(source)) {
        throw new Error("with-scene-lifecycle: AppDelegate template changed; update the plugin.");
      }
      source = source
        .replace(declaration, "class AppDelegate: ExpoAppDelegate, ExpoReactNativeFactoryProvider {")
        .replace(
          appDelegateWindowStart,
          (_match, kept) =>
            `\n${kept.trim() ? `${kept.trimEnd()}\n` : ""}    // ExpoAppSceneDelegate creates the window and starts React Native.\n`,
        );
    }
    mod.modResults.contents = source;
    return mod;
  });
}

function withSceneManifest(config) {
  return withInfoPlist(config, (mod) => {
    mod.modResults.UIApplicationSceneManifest = {
      UIApplicationSupportsMultipleScenes: false,
      UISceneConfigurations: {
        UIWindowSceneSessionRoleApplication: [
          {
            UISceneConfigurationName: "Default Configuration",
            UISceneDelegateClassName: sceneDelegateClass,
          },
        ],
      },
    };
    return mod;
  });
}

module.exports = (config) => withSceneManifest(withSceneAppDelegate(config));
