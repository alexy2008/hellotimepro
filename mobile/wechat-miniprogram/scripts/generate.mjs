import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const url = (path) => new URL(path, import.meta.url);
const read = (path) => readFileSync(url(path), "utf8");
const { base, skins } = JSON.parse(read("../../../spec/tokens/skins.json"));
const { avatars } = JSON.parse(read("../../../spec/avatars/v2/catalog.json"));
const check = process.argv.includes("--check");
const banner = "由 scripts/generate.mjs 从 spec 2.0 生成，请勿手改。";

function output(path, content) {
  let current;
  try { current = readFileSync(url(path)); }
  catch (error) { if (error.code !== "ENOENT") throw error; }
  if (current && current.equals(Buffer.from(content))) return;
  if (check) throw new Error(`请重新生成 ${path}`);
  writeFileSync(url(path), content);
}

const rules = (selector, values) => `${selector} {\n${Object.entries(values)
  .map(([key, value]) => `  --${key}: ${value};`).join("\n")}\n}`;
const palette = {};
const blocks = [rules(".app-root, .tab-root", base)];
for (const [skin, themes] of Object.entries(skins)) {
  palette[skin] = {};
  for (const mode of ["light", "dark"]) {
    const values = themes[mode];
    palette[skin][mode] = values;
    blocks.push(rules(`.skin-${skin}.theme-${mode}`, values));
  }
}
output("../tokens/tokens.wxss", `/* ${banner} */\n${blocks.join("\n\n")}\n`);
output("../tokens/palette.js", `// ${banner}\nmodule.exports = ${JSON.stringify(palette, null, 2)};\n`);
output("../tokens/avatars.js", `// ${banner}\nmodule.exports = ${JSON.stringify(avatars, null, 2)};\n`);

if (!check) mkdirSync(url("../assets/avatars/"), { recursive: true });
for (const { id, primaryColor } of avatars) {
  const original = read(`../../../spec/avatars/v2/${id}.svg`);
  for (const skin of ["paper", "amber"]) {
    const ink = skin === "paper" ? primaryColor : palette.amber.light["color-on-accent"];
    const svg = original.replaceAll("currentColor", ink)
      .replace(/stroke-width="[^"]+"/g, `stroke-width="${skin === "paper" ? 1.6 : 1.8}"`);
    const png = spawnSync("rsvg-convert", ["-w", "96", "-h", "96"], { input: svg });
    if (png.error || png.status !== 0) {
      throw new Error("生成 v2 头像需要 rsvg-convert（librsvg）。");
    }
    output(`../assets/avatars/${skin === "paper" ? id : "amber-" + id}.png`, png.stdout);
  }
}
