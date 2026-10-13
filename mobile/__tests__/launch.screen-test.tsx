import React from "react";
import { describe, it, expect, jest } from "@jest/globals";
import { renderRouter } from "expo-router/testing-library";
import Layout from "../src/app/_layout";
import HomeScreen from "../src/features/home/HomeScreen";

jest.mock("../src/data/cloudSync", () => ({
  retryCloudSync: async () => {},
}));
jest.mock("../src/data/database", () => ({
  database: async () => ({
    matches: { list: async () => [] },
    roster: { get: async () => ({ teams: [], players: [], revision: 0 }) },
    sessions: { list: async () => [] },
  }),
}));

const Stub = () => null;

describe("app launch", () => {
  it("renders the tab layout and Home without stray text outside <Text>", async () => {
    const errors: unknown[] = [];
    const spy = jest
      .spyOn(console, "error")
      .mockImplementation((...args) => void errors.push(args));
    const view = await renderRouter(
      {
        _layout: Layout,
        index: HomeScreen,
        analysis: Stub,
        matches: Stub,
        teams: Stub,
        me: Stub,
        dismissals: Stub,
        "live-capture": Stub,
        "speed-gun": Stub,
        contacts: Stub,
        settings: Stub,
        share: Stub,
        cloud: Stub,
      },
      { initialUrl: "/" },
    );
    expect(await view.findByText("Your cricket")).toBeTruthy();
    spy.mockRestore();
    expect(
      errors.filter((e) => String(e).includes("Text strings must be rendered")),
    ).toEqual([]);
  });
});
