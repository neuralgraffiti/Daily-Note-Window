import assert from "node:assert/strict";
import { build } from "esbuild";

const result = await build({
  entryPoints: ["plugin/src/window-presentation.ts"],
  bundle: true, format: "esm", platform: "node", write: false,
});
const source = result.outputFiles[0].text;
const { WindowPresentation } = await import(`data:text/javascript;base64,${Buffer.from(source).toString("base64")}`);

function deferred() {
  let resolve;
  const promise = new Promise((done) => { resolve = done; });
  return { promise, resolve };
}

for (const boundary of ["note", "leaf", "open"]) {
  const pending = deferred();
  const events = [];
  const window = { visible: false, focused: false };
  const leaf = { window };
  const file = {};
  const controller = new WindowPresentation({
    ensureNote: () => boundary === "note" ? pending.promise : Promise.resolve(file),
    ensureLeaf: async (_file, isCurrent) => {
      if (boundary === "leaf") {
        window.visible = true; // openPopoutLeaf can display a new window before returning.
        const created = await pending.promise;
        if (!isCurrent()) { window.visible = false; events.push("hide created window"); }
        return created;
      }
      return leaf;
    },
    revealInactive: () => { events.push("inactive reveal"); window.visible = true; },
    openFile: () => boundary === "open" ? pending.promise : Promise.resolve(),
    focusEditor: () => { events.push("editor focus"); window.focused = true; },
    hide: () => { events.push("hide"); window.visible = false; window.focused = false; },
  });
  const showing = controller.show({});
  if (boundary !== "note") await Promise.resolve();
  if (boundary === "open") await Promise.resolve();
  controller.hide();
  pending.resolve(boundary === "note" ? file : leaf);
  await showing;
  assert.equal(window.visible, false, `${boundary}: pop-out remains hidden`);
  assert.equal(window.focused, false, `${boundary}: editor never refocused`);
  assert.ok(!events.includes("editor focus"), `${boundary}: stale summon cannot focus`);
}

const events = [];
let visible = false;
let focused = false;
let delayedRelease;
const controller = new WindowPresentation({
  ensureNote: async () => ({}),
  ensureLeaf: async () => ({}),
  revealInactive: () => {
    events.push("inactive reveal");
    visible = true;
    assert.equal(events.at(-1), "inactive reveal", "inactive reveal is a separate step before this summon focuses");
  },
  openFile: async () => { events.push("open file"); },
  focusEditor: (_leaf, _file, _request, isCurrent) => {
    events.push("focus pop-out editor");
    focused = true;
    delayedRelease = () => { if (isCurrent() && visible) events.push("Space release"); };
  },
  hide: () => { events.push("hide"); visible = false; focused = false; },
});
await controller.show({});
assert.deepEqual(events, ["inactive reveal", "open file", "focus pop-out editor"]);
assert.equal(focused, true);
controller.hide();
delayedRelease();
assert.equal(visible, false);
assert.equal(focused, false);
assert.deepEqual(events, ["inactive reveal", "open file", "focus pop-out editor", "hide"]);
await controller.show({});
assert.equal(focused, true, "subsequent summon refocuses editor");
console.log("Window presentation ordering and cancellation passed");
