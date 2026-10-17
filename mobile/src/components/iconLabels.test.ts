import { describe, it, expect } from "vitest";
import { readdirSync, readFileSync, statSync } from "node:fs";
import { join, relative } from "node:path";
import ts from "typescript";

/**
 * Label in name (WCAG 2.5.3, Maya on 4e): when an IconButton shows a word, its spoken label
 * starts with that word, so Voice Control's "Tap More" works ("More session options").
 */
const root = join(__dirname, "..");

function files(dir: string): string[] {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    return statSync(path).isDirectory() ? files(path) : path.endsWith(".tsx") ? [path] : [];
  });
}

function iconButtons(path: string) {
  const sf = ts.createSourceFile(path, readFileSync(path, "utf8"), ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX);
  const found: { where: string; text?: string; label?: string }[] = [];
  const visit = (node: ts.Node) => {
    if ((ts.isJsxSelfClosingElement(node) || ts.isJsxOpeningElement(node)) && node.tagName.getText() === "IconButton") {
      const attr = (name: string) => {
        const a = node.attributes.properties.find(
          (p): p is ts.JsxAttribute => ts.isJsxAttribute(p) && p.name.getText() === name,
        );
        return a?.initializer && ts.isStringLiteral(a.initializer) ? a.initializer.text : undefined;
      };
      const line = sf.getLineAndCharacterOfPosition(node.getStart()).line + 1;
      found.push({ where: `${relative(root, path)}:${line}`, text: attr("text"), label: attr("label") });
    }
    ts.forEachChild(node, visit);
  };
  visit(sf);
  return found;
}

describe("IconButton labels", () => {
  const all = files(root).flatMap(iconButtons);
  it("finds the header buttons that show a word", () => {
    expect(all.filter((b) => b.text).length).toBeGreaterThanOrEqual(6);
  });
  it("starts every spoken label with the visible word", () => {
    const bad = all
      .filter((b) => b.text && !b.label?.toLowerCase().startsWith(b.text.toLowerCase()))
      .map((b) => `${b.where}: shows "${b.text}", says "${b.label}"`);
    expect(bad).toEqual([]);
  });
});
