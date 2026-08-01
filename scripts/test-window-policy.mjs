import assert from "node:assert/strict";
import { build } from "esbuild";

const result = await build({
  entryPoints: ["plugin/src/window-policy.ts"],
  bundle: true,
  format: "esm",
  platform: "node",
  write: false,
});
const source = result.outputFiles[0].text;
const moduleURL = `data:text/javascript;base64,${Buffer.from(source).toString("base64")}`;
const { shortcutWindowAction } = await import(moduleURL);

const cases = [
  { name: "focused window", focused: true, expected: "hide" },
  { name: "background window", focused: false, expected: "summon" },
  { name: "hidden window", focused: false, expected: "summon" },
  { name: "minimized window", focused: false, expected: "summon" },
  { name: "window on another Space", focused: false, expected: "summon" },
];

for (const testCase of cases) {
  assert.equal(
    shortcutWindowAction(testCase.focused),
    testCase.expected,
    testCase.name,
  );
}

console.log("Window shortcut policy passed");
