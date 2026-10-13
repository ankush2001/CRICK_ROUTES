import React from "react";
import { describe, it, expect, jest } from "@jest/globals";
import { render, screen } from "@testing-library/react-native";

/** Every main tab renders on a fresh phone: no backend, no data, no crash. */
jest.mock("expo-router", () => ({
  router: { navigate: jest.fn(), push: jest.fn(), back: jest.fn() },
  useLocalSearchParams: () => ({}),
  useFocusEffect: (callback: () => void) => require("react").useEffect(callback, [callback]),
}));
jest.mock("../src/data/auth", () => ({
  auth: { get: async () => ({ currentId: null, accounts: [] }) },
}));
jest.mock("../src/data/cloudSync", () => ({ queueMatchForSync: async () => {} }));
jest.mock("expo-video", () => ({
  useVideoPlayer: () => ({ status: "idle", currentTime: 0, play: () => {}, seekBy: () => {} }),
  VideoView: () => null,
}));
// The Photos library is native; a fresh phone has not granted access.
jest.mock("expo-media-library", () => ({
  Asset: class {},
  Query: class {},
  AssetField: {},
  MediaType: { VIDEO: "video" },
  getPermissionsAsync: async () => ({ granted: false, canAskAgain: true }),
  requestPermissionsAsync: async () => ({ granted: false, canAskAgain: true }),
}));
jest.mock("../src/data/database", () => {
  const empty = new Proxy(
    {},
    { get: () => async () => [] },
  );
  return {
    database: async () =>
      new Proxy(
        {
          roster: { get: async () => ({ teams: [], players: [], revision: 0 }) },
          cameraLink: {
            settings: async () => ({ lookForClips: false, lastCheck: null, answers: {} }),
          },
          preferences: {
            get: async () => ({ defaultHand: "RIGHT", autoSavePhotos: false, haptics: true }),
          },
        } as Record<string, unknown>,
        { get: (target, key: string) => target[key] ?? empty },
      ),
  };
});

const screens: [string, () => React.ReactElement, RegExp][] = [
  ["Matches", () => React.createElement(require("../src/features/matches/MatchScreen").default), /No matches yet/],
  ["Teams", () => React.createElement(require("../src/features/teams/TeamsScreen").default), /No teams yet/],
  ["Analysis", () => React.createElement(require("../src/features/analysis/AnalysisScreen").default), /No net sessions yet/],
  ["Me", () => React.createElement(require("../src/features/profile/MeScreen").default), /Backups & restore/],
];

describe("tabs on a fresh phone", () => {
  for (const [name, make, text] of screens)
    it(`${name} renders with no data`, async () => {
      await render(make());
      expect(await screen.findByText(text)).toBeTruthy();
    });
});
