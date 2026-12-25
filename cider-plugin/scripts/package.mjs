// Puts the built plugin and the helper in one folder, ready to hand out.
import { cpSync, mkdirSync, rmSync } from "node:fs";

rmSync("release", { recursive: true, force: true });
mkdirSync("release/plugin", { recursive: true });
mkdirSync("release/helper", { recursive: true });
for (const file of ["plugin.js", "plugin.yml"]) cpSync(`dist/${file}`, `release/plugin/${file}`);
for (const file of ["cidrio-helper.mjs", "Start helper.cmd"]) cpSync(`helper/${file}`, `release/helper/${file}`);
cpSync("README.md", "release/README.md");
