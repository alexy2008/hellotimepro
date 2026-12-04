import { type ReactNode } from "react";
import { Pressable, View } from "react-native";
import { useTheme } from "@/stores/theme";
import { fontSize, space, usePalette } from "@/theme";
import { T } from "./ui";

export function ThemeToggle() {
  const pal = usePalette();
  const { toggle, setSkin } = useTheme();
  const paper = pal.skin === "paper";
  return (
    <View style={{ flexDirection: "row", alignItems: "center", gap: space[1],
      borderRadius: pal.radius.sm, borderWidth: paper ? 1 : 0, borderColor: pal.border.subtle,
      paddingHorizontal: paper ? space[1] : 0, backgroundColor: paper ? pal.surface[1] : "transparent" }}>
      {(["paper", "amber"] as const).map((skin) => (
        <Pressable
          key={skin} testID={`skin-${skin}`} accessibilityRole="radio"
          accessibilityState={{ checked: pal.skin === skin }} onPress={() => setSkin(skin)}
          style={{ paddingHorizontal: space[2], minHeight: 44, justifyContent: "center", borderRadius: pal.radius.sm,
            backgroundColor: pal.skin === skin ? pal.accent.soft : "transparent" }}
        >
          <T size={fontSize.sm} tone={pal.skin === skin ? "accent" : "secondary"}>{skin === "paper" ? "时笺" : "琥珀"}</T>
        </Pressable>
      ))}
      <Pressable testID="theme-toggle" accessibilityRole="switch" accessibilityLabel="深色模式"
        accessibilityState={{ checked: pal.mode === "dark" }} onPress={toggle} hitSlop={8}
        style={{ minHeight: 44, minWidth: 30, alignItems: "center", justifyContent: "center" }}>
        <T size={20}>{pal.mode === "dark" ? "☾" : "☀"}</T>
      </Pressable>
    </View>
  );
}

export function ScreenHeader({ title, right }: { title: string; right?: ReactNode }) {
  const pal = usePalette();
  return (
    <View style={{ flexDirection: "row", alignItems: "center", justifyContent: "space-between",
      flexWrap: "wrap", gap: space[2], paddingHorizontal: space[4], paddingVertical: space[2],
      borderBottomWidth: 1, borderBottomColor: pal.border.subtle }}>
      <T display weight="700" size={fontSize.xl}>{title}</T>
      <View style={{ flexDirection: "row", gap: space[2], alignItems: "center" }}>{right}</View>
    </View>
  );
}
