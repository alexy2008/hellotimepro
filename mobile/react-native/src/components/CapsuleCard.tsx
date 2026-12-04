import { useEffect, useMemo, useState, type ReactNode } from "react";
import { Pressable, StyleSheet, View } from "react-native";
import { LinearGradient } from "expo-linear-gradient";
import { useRouter } from "expo-router";
import type { CapsuleListItem } from "@/types";
import { countdownTo, fmtDate, fmtDateTime, pad2 } from "@/utils/format";
import { capsuleColors } from "@/theme/capsuleColors";
import { fontSize, space, usePalette } from "@/theme";
import { Badge, T } from "./ui";
import { Avatar } from "./media";
import { CapsuleArtwork, WaitingProgress } from "./CapsuleArtwork";
import { FavoriteButton } from "./FavoriteButton";

interface Props {
  capsule: CapsuleListItem;
  showCreator?: boolean;
  rightSlot?: ReactNode;
  hideFavorite?: boolean;
}

export function CapsuleCard({ capsule, showCreator = true, rightSlot, hideFavorite = false }: Props) {
  const pal = usePalette();
  const router = useRouter();
  const opened = capsule.isOpened;
  const paper = pal.skin === "paper";
  const colors = useMemo(() => capsuleColors(capsule.code), [capsule.code]);
  const action = rightSlot ?? (!hideFavorite && <FavoriteButton capsule={capsule} />);
  const accent = opened ? pal.capsule.opened.accent : pal.capsule.sealed.accent;
  const title = <T display={paper} weight="700" size={fontSize.lg} numberOfLines={2}>{capsule.title}</T>;
  const author = showCreator ? <View style={{ flexDirection: "row", alignItems: "center", gap: space[2], flexShrink: 1 }}>
    <Avatar avatarId={capsule.creator.avatarId} size={24} />
    <T tone="muted" size={fontSize.sm} numberOfLines={1} style={{ flexShrink: 1 }}>{capsule.creator.nickname}</T>
  </View> : <T tone="muted" size={fontSize.sm}>封存于 {fmtDate(capsule.createdAt)}</T>;
  const metadata = <View style={{ gap: space[1], alignItems: paper ? "flex-start" : "flex-end" }}>
    <T tone="muted" size={fontSize.xs} mono>{capsule.code}</T>
    {!capsule.inPlaza ? <Badge label="未公开" kind="plaza" /> : null}
  </View>;
  const art = <CapsuleArtwork width={paper ? 108 : 134} code={capsule.code} opened={opened} />;
  const status = paper ? <View style={{ flexDirection: "row", alignItems: "center", gap: space[1] }}>
    <View style={{ height: 23, width: 23, alignItems: "center", justifyContent: "center", borderWidth: 1,
      borderColor: accent, borderRadius: pal.radius.sm, backgroundColor: opened ? "transparent" : accent }}>
      <T display size={fontSize.xs} style={{ color: opened ? accent : pal.signal.on }}>{opened ? "启" : "封"}</T>
    </View>
    <T size={fontSize.xs} weight="600" style={{ color: accent }}>{opened ? "已开启" : "未开启"}</T>
  </View> : <Badge label={opened ? "已开启" : "封存中"} kind={opened ? "opened" : "sealed"} />;

  return <View style={{
    backgroundColor: pal.surface[1], borderColor: paper ? pal.border.default : colors.accent,
    borderWidth: StyleSheet.hairlineWidth, borderRadius: pal.radius.lg, overflow: "hidden",
    padding: space[4], gap: space[3],
  }}>
    {!paper ? <LinearGradient pointerEvents="none" colors={[colors.glow, "transparent"]} end={{ x: 0.85, y: 0.8 }}
      style={StyleSheet.absoluteFill} /> : null}
    <Pressable testID="capsule-card" accessibilityRole="link" onPress={() => router.push(`/c/${capsule.code}`)}
      style={{ gap: space[3] }}>
      {paper ? <View style={{ flexDirection: "row", alignItems: "center", gap: space[2] }}>
        <View style={{ flex: 1, gap: space[2] }}>{status}{title}{metadata}</View>{art}
      </View> : <>
        <View style={{ flexDirection: "row", alignItems: "center", justifyContent: "space-between" }}>
          {art}<View style={{ gap: space[1], alignItems: "flex-end" }}>{status}{metadata}</View>
        </View>
        {title}
        {author}
      </>}
      {opened ? <View style={{ gap: space[2] }}>
        {capsule.contentPreview ? <T tone="secondary" size={fontSize.sm} numberOfLines={2}>{capsule.contentPreview}</T> : null}
        {paper ? <T size={fontSize.xs} style={{ color: accent }}>启于 {fmtDate(capsule.openAt)}</T> : null}
      </View> : <Waiting capsule={capsule} accent={accent} progressAccent={paper ? accent : colors.accent} />}
    </Pressable>
    <View style={{ borderTopWidth: StyleSheet.hairlineWidth, borderColor: pal.border.subtle, paddingTop: space[2],
      flexDirection: "row", alignItems: "center", justifyContent: "space-between", gap: space[2] }}>
      {paper ? author : <T tone="muted" size={fontSize.xs}>{fmtDateTime(capsule.openAt)}</T>}
      {action}
    </View>
  </View>;
}

function Waiting({ capsule, accent, progressAccent }: { capsule: CapsuleListItem; accent: string; progressAccent: string }) {
  const pal = usePalette();
  const paper = pal.skin === "paper";
  const [now, setNow] = useState(Date.now);
  useEffect(() => {
    const timer = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(timer);
  }, []);
  const cd = countdownTo(capsule.openAt, now);
  const clock = [cd.hours, cd.minutes, cd.seconds].map(pad2).join(":");
  return <View style={{ gap: space[2] }}>
    {paper ? <View accessibilityElementsHidden importantForAccessibility="no-hide-descendants" style={{ gap: space[1] }}>
      <View style={{ width: 120, height: 4, backgroundColor: pal.border.default }} />
      <View style={{ width: 86, height: 4, backgroundColor: pal.border.subtle }} />
    </View> : null}
    <View style={{ flexDirection: "row", alignItems: "center", flexWrap: "wrap", gap: space[1] }}>
      {paper ? <T tone="muted" size={fontSize.xs}>距启封</T> : null}
      <T mono size={fontSize.sm} style={{ color: accent }}>{cd.days > 0 ? `${cd.days} 天  ` : ""}{clock}</T>
      {!paper ? <T tone="muted" size={fontSize.xs}>后开启</T> : null}
    </View>
    <WaitingProgress createdAt={capsule.createdAt} openAt={capsule.openAt} now={now} accent={progressAccent} />
    {paper ? <View style={{ flexDirection: "row", justifyContent: "space-between" }}>
      <T tone="muted" size={fontSize.xs}>{fmtDate(capsule.createdAt)}</T>
      <T tone="muted" size={fontSize.xs}>{fmtDate(capsule.openAt)}</T>
    </View> : null}
  </View>;
}
