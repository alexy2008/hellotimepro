import { Platform, type ViewStyle } from "react-native";
import { tokens } from "./tokens";
import { useTheme, type Theme, type Skin } from "@/stores/theme";

const size = (token: string) => Number.parseFloat(token.replace(/^clamp\(/, ""));
export const space = {
  1: size(tokens.base["space-1"]),
  2: size(tokens.base["space-2"]),
  3: size(tokens.base["space-3"]),
  4: size(tokens.base["space-4"]),
  5: size(tokens.base["space-5"]),
  6: size(tokens.base["space-6"]),
  8: size(tokens.base["space-8"]),
  10: size(tokens.base["space-10"]),
  12: size(tokens.base["space-12"]),
  16: size(tokens.base["space-16"]),
  20: size(tokens.base["space-20"]),
} as const;
export const fontSize = {
  xs: size(tokens.base["text-xs"]), sm: size(tokens.base["text-sm"]),
  base: size(tokens.base["text-base"]), lg: size(tokens.base["text-lg"]),
  xl: size(tokens.base["text-xl"]), "2xl": size(tokens.base["text-2xl"]),
  "3xl": size(tokens.base["text-3xl"]),
};
export const fonts = {
  sans: "Inter_400Regular",
  sansMedium: "Inter_500Medium",
  sansSemibold: "Inter_600SemiBold",
  sansBold: "Inter_700Bold",
  mono: Platform.OS === "ios" ? "Menlo" : "monospace",
};

function makePalette(skin: Skin, mode: Theme) {
  const t = tokens.skins[skin][mode];
  const gradient = t["bg-primary"].match(/#[a-f0-9]+/gi);
  return {
    skin,
    mode,
    radius: { sm: size(t["radius-sm"]), md: size(t["radius-md"]), lg: size(t["radius-lg"]), full: size(t["radius-pill"]) },
    lightAvatarInk: tokens.skins.amber.light["color-surface"],
    display: skin === "paper" ? (Platform.OS === "ios" ? "Songti SC" : "serif") : "Orbitron_700Bold",
    surface: [t["color-bg"], t["color-surface"], t["color-surface-hover"], t["color-field"]] as const,
    backdrop: t["color-backdrop"],
    text: { primary: t["color-text"], secondary: t["color-text-2"], muted: t["color-text-3"] },
    accent: { primary: t["color-accent"], soft: t["color-accent-soft"] },
    signal: { primary: t["color-accent-text"], on: t["color-on-accent"] },
    brand: { primary: gradient?.[0] ?? t["bg-primary"], hover: t["color-accent-text"], on: t["color-on-primary"] },
    gradient: gradient?.length === 3 ? gradient as [string, string, string] : null,
    border: { subtle: t["color-border"], default: t["color-border-strong"] },
    capsule: {
      sealed: { accent: t["color-sealed"], border: t["color-sealed"] },
      opened: { accent: t["color-opened"], border: t["color-opened"] },
    },
    favorite: { active: t["color-favorite"], inactive: t["color-text-3"] },
    success: { bg: t["color-success-soft"], fg: t["color-success"], border: t["color-border"] },
    danger: { bg: t["color-danger-soft"], fg: t["color-danger"], border: t["color-border"] },
    plaza: { glow: t["color-highlight"] },
  };
}

const palettes = {
  paper: { light: makePalette("paper", "light"), dark: makePalette("paper", "dark") },
  amber: { light: makePalette("amber", "light"), dark: makePalette("amber", "dark") },
};

export function usePalette() {
  const skin = useTheme((s) => s.skin);
  const mode = useTheme((s) => s.mode);
  return palettes[skin][mode];
}

export function glow(color: string, opts: { radius?: number; opacity?: number; elevation?: number } = {}): ViewStyle {
  return {
    shadowColor: color,
    shadowOpacity: opts.opacity ?? 0.32,
    shadowRadius: opts.radius ?? 16,
    shadowOffset: { width: 0, height: 0 },
    elevation: opts.elevation ?? 1,
  };
}
