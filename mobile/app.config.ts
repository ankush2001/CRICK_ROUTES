import type { ExpoConfig, ConfigContext } from "expo/config";
export default ({ config }: ConfigContext): ExpoConfig => {
  const iosFile = process.env.GOOGLE_SERVICES_PLIST,
    androidFile = process.env.GOOGLE_SERVICES_JSON;
  const cloudEnabled = !!iosFile && !!androidFile;
  return {
    ...config,
    name: "Crick Routes",
    slug: "crick-routes",
    ios: {
      ...config.ios,
      ...(cloudEnabled ? { googleServicesFile: iosFile } : {}),
    },
    android: {
      ...config.android,
      ...(cloudEnabled ? { googleServicesFile: androidFile } : {}),
    },
    plugins: [
      ...(config.plugins ?? []),
      "expo-secure-store",
      [
        "expo-media-library",
        {
          photosPermission:
            "Allow Crick Routes to access selected cricket videos.",
          savePhotosPermission:
            "Allow Crick Routes to save your recordings to Photos.",
          granularPermissions: ["video"],
        },
      ],
      [
        "expo-camera",
        {
          cameraPermission:
            "Allow Crick Routes to record cricket sessions and scan team codes.",
          microphonePermission:
            "Allow Crick Routes to record audio with your cricket videos.",
          recordAudioAndroid: true,
        },
      ],
      "./modules/cr-analysis/app.plugin.js",
      "./plugins/with-scene-lifecycle.js",
      [
        "expo-build-properties",
        {
          ios: {
            deploymentTarget: "18.0",
            ...(cloudEnabled ? { useFrameworks: "dynamic" } : {}),
          },
        },
      ],
      ...(cloudEnabled
        ? [
            "@react-native-firebase/app",
            "@react-native-firebase/auth",
            "@react-native-google-signin/google-signin",
          ]
        : []),
    ],
    extra: {
      ...config.extra,
      cloudEnabled,
      googleWebClientId: process.env.EXPO_PUBLIC_GOOGLE_WEB_CLIENT_ID ?? null,
      followBaseURL: process.env.EXPO_PUBLIC_FOLLOW_BASE_URL ?? null,
    },
  };
};
