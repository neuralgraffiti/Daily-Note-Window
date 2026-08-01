import { build } from "esbuild";
import { builtinModules } from "node:module";
import { mkdir, copyFile } from "node:fs/promises";

const output = "dist/plugin";
await mkdir(output, { recursive: true });

await build({
  entryPoints: ["plugin/src/main.ts"],
  bundle: true,
  external: ["obsidian", "electron", "@electron/remote", ...builtinModules],
  format: "cjs",
  platform: "node",
  target: "node18",
  outfile: `${output}/main.js`,
  sourcemap: "inline",
  logLevel: "info"
});

await Promise.all([
  copyFile("plugin/manifest.json", `${output}/manifest.json`),
  copyFile("plugin/styles.css", `${output}/styles.css`)
]);
