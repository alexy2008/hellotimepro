import { Pressable, StyleSheet, View } from "react-native";
import Svg, { Circle, Path } from "react-native-svg";
import type { CapsuleRecommendation } from "@/types";
import { fontSize, space, usePalette } from "@/theme";
import { T } from "./ui";

function openingSpan(days: number) {
  if (days < 60) return `${days} 天`;
  if (days < 360) return `${Math.round(days / 30.44)} 个月`;
  const years = Math.floor(days / 365.25);
  const months = Math.round((days - years * 365.25) / 30.44);
  if (!years || months >= 12) return `${years + 1} 年`;
  return months ? `${years} 年 ${months} 个月` : `${years} 年`;
}

export function RecommendationStrip({ recos, busy, disabled, onPick, onRefresh }: {
  recos: CapsuleRecommendation[];
  busy: boolean;
  disabled?: boolean;
  onPick: (reco: CapsuleRecommendation) => void;
  onRefresh: () => void;
}) {
  const pal = usePalette();
  const paper = pal.skin === "paper";
  const accents = [pal.plaza.glow, pal.signal.primary, pal.capsule.opened.accent, pal.success.fg];
  return <View style={{ gap: space[3] }}>
    <View style={{ flexDirection: "row", alignItems: "center", gap: space[2] }}>
      <T size={fontSize.sm} weight="600" tone={paper ? "secondary" : "signal"} style={{ flex: 1 }}>
        {paper ? "没想好写什么？" : "✦  从一个灵感开始"}
      </T>
      <Pressable accessibilityRole="button" onPress={onRefresh} disabled={busy || disabled} hitSlop={8}
        style={{ paddingVertical: space[1], paddingHorizontal: space[2], borderRadius: pal.radius.sm,
          borderWidth: paper ? StyleSheet.hairlineWidth : 0, borderColor: pal.border.default }}>
        <T tone={paper ? "primary" : "signal"} size={fontSize.sm}>{busy ? "换一批中…" : "换一批"}</T>
      </Pressable>
    </View>
    <View style={{ gap: space[2] }}>
      {Array.from({ length: Math.ceil(recos.length / 2) }, (_, row) => (
        <View key={row} style={{ flexDirection: "row", gap: space[2] }}>
          {recos.slice(row * 2, row * 2 + 2).map((reco, index) => (
            <Pressable key={reco.title} onPress={() => onPick(reco)} accessibilityRole="button"
              disabled={busy || disabled} style={({ pressed }) => ({
                flex: 1, minWidth: 0, gap: space[1], padding: space[3],
                backgroundColor: pressed ? pal.accent.soft : paper ? pal.surface[0] : pal.surface[3],
                borderRadius: paper ? pal.radius.sm : pal.radius.md,
                borderWidth: StyleSheet.hairlineWidth, borderColor: pal.border.subtle,
                borderLeftWidth: paper ? 2 : StyleSheet.hairlineWidth,
                borderLeftColor: paper ? accents[(row * 2 + index) % accents.length] : pal.border.subtle,
                opacity: busy || disabled ? 0.5 : 1,
              })}>
              <T weight="700" size={fontSize.sm} numberOfLines={2}>{reco.title}</T>
              <T tone="muted" size={fontSize.xs} numberOfLines={2} style={{ flexGrow: 1 }}>{reco.hint}</T>
              {!paper ? <View style={{ flexDirection: "row", alignItems: "center", gap: space[1] }}>
                <Svg width={13} height={13} viewBox="0 0 16 16" accessible={false}>
                  <Circle fill="none" stroke={pal.signal.primary} cx={8} cy={8} r={6} />
                  <Path d="M8 4v4l2.5 1.5" fill="none" stroke={pal.signal.primary} />
                </Svg>
                <T tone="signal" weight="600" size={fontSize.xs} style={{ flexShrink: 1 }}>{openingSpan(reco.openInDays)}后开启</T>
              </View> : null}
            </Pressable>
          ))}
          {recos.length === row * 2 + 1 ? <View style={{ flex: 1 }} /> : null}
        </View>
      ))}
    </View>
  </View>;
}
