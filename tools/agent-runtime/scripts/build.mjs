import { build } from "esbuild";
import { mkdir, readFile, writeFile } from "node:fs/promises";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const dist = resolve(root, "dist");
const bundlePath = resolve(dist, "bundle.js");
const htmlPath = resolve(dist, "index.html");

await mkdir(dist, { recursive: true });
await build({
  entryPoints: [resolve(root, "src/main.mjs")],
  outfile: bundlePath,
  bundle: true,
  format: "iife",
  globalName: "QhAgentRuntime",
  platform: "browser",
  target: ["chrome100", "safari16"],
  minify: true,
  sourcemap: false,
  legalComments: "none",
  logLevel: "info",
  define: {
    "process.env.NODE_ENV": '"production"',
  },
});

const bundle = await readFile(bundlePath, "utf8");
const html = await readFile(resolve(root, "src/index.html"), "utf8");
const encoded = JSON.stringify(bundle).replace(/</g, "\\u003c");
const injected = [
  `<script id="qh-bundle" type="application/json">${encoded}</script>`,
  `<script>(0, eval)(JSON.parse(document.getElementById("qh-bundle").textContent));</script>`,
].join("\n");
await writeFile(htmlPath, html.replace("<!--QH_BUNDLE-->", () => injected), "utf8");
console.log(`Wrote ${htmlPath} (${Buffer.byteLength(await readFile(htmlPath))} bytes)`);
