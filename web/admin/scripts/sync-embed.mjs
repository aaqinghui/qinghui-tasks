import { cp, mkdir, rm, writeFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import path from "node:path";

const here = path.dirname(fileURLToPath(import.meta.url));
const source = path.resolve(here, "..", "dist");
const target = path.resolve(here, "..", "..", "..", "server", "internal", "adminui", "dist");

await rm(target, { recursive: true, force: true });
await mkdir(target, { recursive: true });
await cp(source, target, { recursive: true });
await writeFile(path.join(target, ".gitkeep"), "# Keeps the embed directory present before the React build runs.\n");
console.log(`copied ${source} -> ${target}`);
