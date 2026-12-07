import { copyFile, mkdir } from "node:fs/promises";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const source = resolve(root, "dist/index.html");
const targets = [
  resolve(root, "../../app/src/main/assets/agent/index.html"),
  resolve(root, "../../harmony/entry/src/main/resources/rawfile/agent/index.html"),
];

for (const target of targets) {
  await mkdir(dirname(target), { recursive: true });
  await copyFile(source, target);
  console.log(`Synced ${target}`);
}
