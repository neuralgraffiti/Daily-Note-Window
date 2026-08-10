import assert from "node:assert/strict";
import { build } from "esbuild";

const result = await build({
  entryPoints: ["plugin/src/window-isolation.ts"],
  bundle: true,
  format: "esm",
  platform: "node",
  write: false,
});
const source = result.outputFiles[0].text;
const moduleURL = `data:text/javascript;base64,${Buffer.from(source).toString("base64")}`;
const { installIndependentWindowBehavior } = await import(moduleURL);

class FakeWindow {
  destroyed = false;
  parentAssignments = [];
  listeners = new Map();

  isDestroyed() {
    return this.destroyed;
  }

  on(event, listener) {
    this.listeners.set(event, listener);
    return this;
  }

  removeListener(event, listener) {
    if (this.listeners.get(event) === listener) this.listeners.delete(event);
    return this;
  }

  setParentWindow(parent) {
    this.parentAssignments.push(parent);
  }

  emit(event) {
    this.listeners.get(event)?.();
  }
}

const window = new FakeWindow();
const stages = [];
const errors = [];
const cleanup = installIndependentWindowBehavior(
  window,
  (stage) => stages.push(stage),
  (error) => errors.push(error),
);

assert.deepEqual(window.parentAssignments, [null], "window is detached immediately");
window.emit("minimize");
window.emit("restore");
assert.deepEqual(window.parentAssignments, [null, null, null], "window remains detached");
assert.deepEqual(stages, [
  "detached-from-parent",
  "minimized-independently",
  "restored-independently",
]);
assert.deepEqual(errors, []);

cleanup();
assert.equal(window.listeners.size, 0, "all native window listeners are removed");
window.emit("minimize");
assert.equal(window.parentAssignments.length, 3, "cleanup stops further mutations");

console.log("Window isolation policy passed");
