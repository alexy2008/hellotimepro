// 远端 SVG 渲染（头像 / 技术栈图标），复用后端 /static 真实资源——
// 与 desktop/swiftui「复用后端真实 SVG，不自造头像」一致。

import { Text, View, type StyleProp, type ViewStyle } from "react-native";
import Svg, { Circle, Defs, Mask, Rect, SvgUri } from "react-native-svg";
import { LinearGradient } from "expo-linear-gradient";
import { avatarColors } from "@/theme/tokens";
import { avatarUrl } from "@/utils/avatar";
import { usePalette } from "@/theme";


export function RemoteSvg({
  uri,
  size,
  style,
}: {
  uri: string;
  size: number;
  style?: StyleProp<ViewStyle>;
}) {
  return (
    <View style={[{ width: size, height: size }, style]}>
      <SvgUri uri={uri} width={size} height={size} onError={() => {}} />
    </View>
  );
}

export function Avatar({
  avatarId,
  size = 32,
}: {
  avatarId: string | undefined | null;
  size?: number;
}) {
  const pal = usePalette();
  const paper = pal.skin === "paper";
  const identity = avatarColors[avatarId || "neo"] ?? pal.accent.primary;
  const ink = paper ? (pal.mode === "dark" ? pal.text.primary : identity) : pal.lightAvatarInk;
  return <View style={{ width: size, height: size, alignItems: "center", justifyContent: "center" }}>
    {paper ? <Svg width={size} height={size} viewBox="0 0 48 48" style={{ position: "absolute" }}>
      <Defs><Mask id="perforations" maskUnits="userSpaceOnUse" x={0} y={0} width={48} height={48}>
        <Rect width={48} height={48} fill="white" />
        {Array.from({ length: 7 }, (_, i) => {
          const position = (i + 0.5) * 48 / 7;
          return [[position, 0], [position, 48], [0, position], [48, position]].map(([x, y]) =>
            <Circle key={`${x}:${y}`} cx={x} cy={y} r={2.1} fill="black" />);
        })}
      </Mask></Defs>
      <Rect width={48} height={48} fill={pal.surface[3]} mask="url(#perforations)" />
      <Rect x={6} y={6} width={36} height={36} fill={identity} fillOpacity={0.16}
        stroke={identity} strokeOpacity={0.64} strokeWidth={0.9} />
    </Svg> : <LinearGradient colors={[`${identity}bb`, identity]} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }}
      style={{ position: "absolute", width: size, height: size, borderRadius: size / 2 }} />}
    <SvgUri uri={avatarUrl(avatarId)} width={size * 0.56} height={size * 0.56} color={ink} onError={() => {}} />
  </View>;
}

// 品牌字标：HelloTime + PRO（PRO 用信号青）。
export function BrandMark({ size = 20 }: { size?: number }) {
  const pal = usePalette();
  return (
    <Text style={{ fontFamily: pal.display, fontSize: size, color: pal.text.primary }}>
      HelloTime<Text style={{ color: pal.signal.primary }}>PRO</Text>
    </Text>
  );
}
