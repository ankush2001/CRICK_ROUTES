import { it, expect } from "vitest";
import fixture from "../../../contract/scoring/fixtures/correction-ball-edit.json";
import { decodeMatch, record, replay, type Match } from "../src/scoring/match";
import { redoFromStack, undoWithRedo, type RedoStack } from "../src/scoring/undoHistory";

function started(): Match {
  const m = decodeMatch(fixture.match);
  return { ...m, events: m.events.slice(0, 2) };
}
const scored = () =>
  [
    { type: "ball", batRuns: 4, isBoundary: true, shot: { angleDeg: 58, distance: "boundary", type: "drive" } },
    { type: "ball", extra: "wide" },
    { type: "ball", batRuns: 1 },
  ].reduce((m, e) => record(m, e as Parameters<typeof record>[1]), started());

it("undo then redo restores an identical match", () => {
  const m = scored();
  const undone = undoWithRedo(m, [])!;
  expect(undone.match.events).toEqual(m.events.slice(0, -1));
  expect(undone.stack).toEqual([m.events.at(-1)]);
  const redone = redoFromStack(undone.match, undone.stack)!;
  expect(redone.match.events).toEqual(m.events);
  expect(redone.stack).toEqual([]);
  expect(replay(redone.match)).toEqual(replay(m));
});

it("stacks several undos and redoes them in order", () => {
  const m = scored();
  let match = m,
    stack: RedoStack = [];
  for (let i = 0; i < 3; i++) ({ match, stack } = undoWithRedo(match, stack)!);
  expect(match.events).toEqual(m.events.slice(0, -3));
  expect(stack.map((e) => e.type === "ball" && (e.extra ?? e.batRuns))).toEqual([1, "wide", 4]);
  ({ match, stack } = redoFromStack(match, stack)!);
  expect(match.events).toEqual(m.events.slice(0, -2));
  ({ match, stack } = redoFromStack(match, stack)!);
  ({ match, stack } = redoFromStack(match, stack)!);
  expect(match.events).toEqual(m.events);
  expect(stack).toEqual([]);
});

it("does nothing with nothing to undo or redo, and never mutates its input", () => {
  const m = scored(),
    before = JSON.stringify(m);
  expect(undoWithRedo({ ...m, events: [] }, [])).toBeNull();
  expect(redoFromStack(m, [])).toBeNull();
  undoWithRedo(m, []);
  expect(JSON.stringify(m)).toBe(before);
});
