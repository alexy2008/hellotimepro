import { readFileSync, writeFileSync } from "node:fs";

const read = (path) => JSON.parse(readFileSync(new URL(path, import.meta.url), "utf8"));
const { base, skins } = read("../../../spec/tokens/skins.json");
const { avatars } = read("../../../spec/avatars/v2/catalog.json");
const target = new URL("../app/src/main/kotlin/pro/hellotime/android/theme/Tokens.kt", import.meta.url);

function color(value) {
  if (value.startsWith("#")) {
    const hex = value.slice(1);
    return `Color(0xFF${hex.length === 3 ? [...hex].map((digit) => digit.repeat(2)).join("") : hex})`;
  }
  const rgba = value.match(/^rgba\((\d+),\s*(\d+),\s*(\d+),\s*([\d.]+)\)$/);
  if (!rgba) throw new Error(`Unsupported color: ${value}`);
  return `Color(${rgba.slice(1, 4).join(", ")}, ${Math.round(Number(rgba[4]) * 255)})`;
}
const aliases = {
  surface0: "color-bg", surface1: "color-surface", surface2: "color-surface-hover",
  surface3: "color-field", surfaceRaised: "color-surface", borderSubtle: "color-border",
  borderDefault: "color-border-strong", textPrimary: "color-text", textSecondary: "color-text-2",
  textMuted: "color-text-3", textDisabled: "color-text-3", textLink: "color-info",
  brandPrimary: "color-accent", brandHover: "color-accent-text", brandOn: "color-on-accent",
  accentPrimary: "color-highlight", signalPrimary: "color-accent-text", signalOn: "color-on-primary",
  signalSubtle: "color-accent-soft", successBg: "color-success-soft", successFg: "color-success",
  successSolid: "color-success", successOn: "color-bg", warningFg: "color-highlight",
  dangerBg: "color-danger-soft", dangerFg: "color-danger", dangerSolid: "color-danger",
  dangerBorder: "color-danger", capsuleSealedAccent: "color-sealed",
  capsuleOpenedAccent: "color-opened", favoriteActive: "color-favorite", favoriteInactive: "color-text-3",
};
const sizes = { fsXs: "text-xs", fsSm: "text-sm", fsBase: "text-base", fsLg: "text-md",
  fsXl: "text-lg", fs2xl: "text-xl", fs3xl: "text-2xl" };

const contents = `// 由 scripts/gen-tokens.mjs 根据 spec/tokens/skins.json 和 v2 头像目录生成。
package pro.hellotime.android.theme

import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color

object AppSize {
${Object.entries(base).filter(([key]) => key.startsWith("space-")).map(([key, value]) =>
  `    const val s${key.slice(6)} = ${parseFloat(value)}f`).join("\n")}
${Object.entries(sizes).map(([key, source]) =>
  `    const val ${key} = ${parseFloat(base[source].replace("clamp(", ""))}f`).join("\n")}
}

class SemanticColors(
${Object.keys(aliases).map((key) => `    val ${key}: Color,`).join("\n")}
    val gradientBrandHero: Brush,
    val radiusSm: Float,
    val radiusMd: Float,
    val radiusLg: Float,
)

${Object.entries(skins).flatMap(([skin, modes]) => ["light", "dark"].map((mode) => {
  const values = modes[mode];
  const stops = values["bg-primary"].match(/#[a-f0-9]+/gi);
  const brush = stops.length === 1
    ? `Brush.linearGradient(listOf(${color(stops[0])}, ${color(stops[0])}))`
    : `Brush.linearGradient(listOf(${stops.map(color).join(", ")}))`;
  return `internal val ${skin}${mode === "dark" ? "Dark" : "Light"} = SemanticColors(
${Object.entries(aliases).map(([key, source]) => `    ${key} = ${color(values[source])},`).join("\n")}
    gradientBrandHero = ${brush},
    radiusSm = ${parseFloat(values["radius-sm"])}f,
    radiusMd = ${parseFloat(values["radius-md"])}f,
    radiusLg = ${parseFloat(values["radius-lg"])}f,
)`;
})).join("\n\n")}

internal val avatarColors = mapOf(
${avatars.map(({ id, primaryColor }) => `    "${id}" to ${color(primaryColor)},`).join("\n")}
)
`;
let current;
try { current = readFileSync(target, "utf8"); } catch (error) {
  if (error.code !== "ENOENT") throw error;
}
if (current !== contents) {
  if (process.argv.includes("--check")) throw new Error("Android 令牌已过期，请运行 node scripts/gen-tokens.mjs");
  writeFileSync(target, contents);
}
