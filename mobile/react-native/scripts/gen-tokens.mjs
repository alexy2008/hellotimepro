import { existsSync, readFileSync, writeFileSync } from "node:fs";

const spec = JSON.parse(readFileSync(new URL("../../../spec/tokens/skins.json", import.meta.url), "utf8"));
const { base, skins } = spec;
const catalog = JSON.parse(readFileSync(new URL("../../../spec/avatars/v2/catalog.json", import.meta.url), "utf8"));
const colors = Object.fromEntries(catalog.avatars.map(({ id, primaryColor }) => [id, primaryColor]));
const output = "// 由 scripts/gen-tokens.mjs 读取主题令牌和 v2 头像目录生成。\n"
  + `export const tokens = ${JSON.stringify({ base, skins }, null, 2)} as const;\n`
  + `export const avatarColors: Readonly<Record<string, string>> = ${JSON.stringify(colors, null, 2)};\n`;
const target = new URL("../src/theme/tokens.ts", import.meta.url);
if (!existsSync(target) || readFileSync(target, "utf8") !== output) writeFileSync(target, output);
