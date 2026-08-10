import { build } from "esbuild";
import { builtinModules } from "node:module";
import { mkdir, copyFile, readFile } from "node:fs/promises";

const packageMetadata = JSON.parse(await readFile("package.json", "utf8"));
const pluginManifest = JSON.parse(await readFile("plugin/manifest.json", "utf8"));
if (packageMetadata.version !== pluginManifest.version) {
  throw new Error(
    `Version mismatch: package.json=${packageMetadata.version}, manifest.json=${pluginManifest.version}`,
  );
}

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
