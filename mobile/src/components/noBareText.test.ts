import { describe, it, expect } from "vitest";
import { readdirSync, readFileSync, statSync } from "node:fs";
import { join, relative } from "node:path";
import ts from "typescript";

/**
 * Guards the crash "Text strings must be rendered within a <Text> component": no JSX text,
 * string literal or `{" "}` may sit directly inside a non-text element anywhere in src.
 * (Found on iPhone on 2026-10-13: a stray `{" "}` in Teams › saved team.)
 */
const root = join(__dirname, "..");
const textTags = /^(Text|Animated\.Text|SvgText|Body|MicroLabel)$/;

function files(dir: string): string[] {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    return statSync(path).isDirectory() ? files(path) : path.endsWith(".tsx") ? [path] : [];
  });
}

function bareText(path: string): string[] {
  const sf = ts.createSourceFile(path, readFileSync(path, "utf8"), ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX);
  const found: string[] = [];
  const visit = (node: ts.Node) => {
    if (ts.isJsxElement(node) || ts.isJsxFragment(node)) {
      const tag = ts.isJsxElement(node) ? node.openingElement.tagName.getText() : "<>";
      if (!textTags.test(tag))
        for (const child of node.children) {
          const literal =
            (ts.isJsxText(child) && child.getText().trim() !== "") ||
            (ts.isJsxExpression(child) &&
              !!child.expression &&
              (ts.isStringLiteral(child.expression) ||
                ts.isNoSubstitutionTemplateLiteral(child.expression) ||
                ts.isTemplateExpression(child.expression)));
          if (literal) {
            const line = sf.getLineAndCharacterOfPosition(child.getStart()).line + 1;
            found.push(`${relative(root, path)}:${line} inside <${tag}>: ${child.getText().trim().slice(0, 40)}`);
          }
        }
    }
    ts.forEachChild(node, visit);
  };
  visit(sf);
  return found;
}

describe("no bare text outside <Text>", () => {
  it("finds no string children in View-like elements", () => {
    expect(files(root).flatMap(bareText)).toEqual([]);
  });
});
