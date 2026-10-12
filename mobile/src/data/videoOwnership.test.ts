import { it, expect } from "vitest";
import { isOwnedVideo } from "./videoOwnership";
it("accepts Expo trailing-slash folders and refuses escaped paths outside app storage", () => {
  for (const root of [
    "file:///Documents/Videos",
    "file:///Documents/Videos/",
  ]) {
    expect(isOwnedVideo("file:///Documents/Videos/clip%20one.mp4", root)).toBe(
      true,
    );
    for (const uri of [
      "file:///Documents/VideosOther/clip.mp4",
      "file:///Documents/Videos/../account.json",
      "file:///Documents/Videos/%2e%2e/account.json",
      "file:///Documents/Videos/child%2f..%2f..%2faccount.json",
      "https://host/Documents/Videos/c.mp4",
      "file://remote/Documents/Videos/c.mp4",
    ])
      expect(isOwnedVideo(uri, root)).toBe(false);
  }
});
