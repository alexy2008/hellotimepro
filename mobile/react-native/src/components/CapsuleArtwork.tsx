import { useMemo, type ReactNode } from "react";
import { Animated, StyleSheet, View } from "react-native";
import Svg, { Circle, Defs, Ellipse, LinearGradient, Path, Rect, Stop } from "react-native-svg";
import { capsuleColors } from "@/theme/capsuleColors";
import { usePalette } from "@/theme";

export interface ArtworkMotion {
  separation: Animated.Value;
  letter: Animated.Value;
  seal: Animated.Value;
  pulse: Animated.Value;
}

function layer(children: ReactNode) {
  return <Svg width="100%" height="100%" viewBox="0 0 240 142">{children}</Svg>;
}

function movement(value: Animated.Value | undefined, fallback: number, from: number, to: number) {
  return value?.interpolate({ inputRange: [0, 1], outputRange: [from, to] }) ?? from + (to - from) * fallback;
}

export function CapsuleArtwork({ code, width, opened = false, motion, cracked = false }: {
  code?: string;
  width: number;
  opened?: boolean;
  motion?: ArtworkMotion;
  cracked?: boolean;
}) {
  const pal = usePalette();
  const colors = useMemo(() => capsuleColors(code), [code]);
  const scale = width / 240;
  const open = opened ? 1 : 0;
  const move = (v: Animated.Value | undefined, a: number, b: number) => movement(v, open, a * scale, b * scale);
  const fade = (v: Animated.Value | undefined, a: number, b: number) => movement(v, open, a, b);
  const full = StyleSheet.absoluteFill;
  const paper = pal.skin === "paper";

  return <View pointerEvents="none" accessibilityElementsHidden importantForAccessibility="no-hide-descendants"
    style={{ width, height: 142 * scale }}>
    {paper ? <>
      {layer(<Rect x={38} y={53} width={164} height={82} rx={4} fill={pal.surface[3]} stroke={pal.text.muted} strokeOpacity={0.56} />)}
      <Animated.View style={[full, { opacity: fade(motion?.separation, 0, 1),
        transform: [{ translateY: move(motion?.separation, 32, 0) }] }]}>
        {layer(<Path d="M38 54 120 8 202 54Z" fill={pal.capsule.sealed.accent} fillOpacity={0.42} stroke={pal.border.default} />)}
      </Animated.View>
      <Animated.View style={[full, { opacity: fade(motion?.letter, 0, 1),
        transform: [{ translateY: move(motion?.letter, 52, 0) }] }]}>
        {layer(<>
          <Rect x={58} y={19} width={124} height={70} rx={2} fill={pal.surface[1]} stroke={pal.border.default} />
          <Path d="M69 34h100M69 44h100M69 54h100M69 64h70" stroke={pal.capsule.sealed.accent} strokeOpacity={0.40} />
        </>)}
      </Animated.View>
      <View style={full}>{layer(<>
        <Path d="M38 54 120 103 202 54V135H38Z" fill={pal.surface[3]} stroke={pal.text.muted} strokeOpacity={0.56} />
        <Path d="M39 134 103 94M201 134 137 94" fill="none" stroke={pal.text.muted} strokeOpacity={0.56} />
      </>)}</View>
      <Animated.View style={[full, { opacity: fade(motion?.separation, 1, 0) }]}>
        {layer(<Path d="M38 54H202L120 100Z" fill={pal.surface[3]} stroke={pal.text.muted} strokeOpacity={0.56} />)}
      </Animated.View>
      <Animated.View style={[full, { opacity: movement(motion?.seal, 1 - open, 0, 1),
        transform: [{ translateY: movement(motion?.seal, 1 - open, -26 * scale, 0) }] }]}>
        {layer(<>
          <Circle cx={120} cy={100} r={12} fill={pal.capsule.sealed.accent} />
          <Circle cx={120} cy={100} r={8} fill="none" stroke={pal.surface[1]} strokeOpacity={0.72} />
          {cracked ? <Path d="m124 88-7 10 5 4-6 10" stroke={pal.surface[1]} strokeWidth={2} fill="none" /> : null}
        </>)}
      </Animated.View>
    </> : <>
      {layer(<Ellipse cx={120} cy={123} rx={70} ry={5} fill={colors.glow} />)}
      <Animated.View style={[full, { opacity: fade(motion?.letter, 0, 1),
        transform: [{ translateY: move(motion?.letter, 35, 0) }] }]}>
        {layer(<>
          <Rect x={100} y={11} width={40} height={63} rx={4} fill={pal.surface[1]} stroke={colors.accent} />
          <Path d="M107 25h26m-26 9h26m-26 9h19" stroke={pal.text.muted} strokeOpacity={0.64} />
        </>)}
      </Animated.View>
      <Animated.View style={[full, { transform: [{ translateX: move(motion?.separation, 0, -21) }] }]}>
        {layer(<>
          <Defs><LinearGradient id="metal" x1="0" x2="0" y1="0" y2="1">
            <Stop offset="0" stopColor={colors.light} /><Stop offset="1" stopColor={colors.deep} />
          </LinearGradient></Defs>
          <Path d="M120 42H60C20 42 20 102 60 102H120Z" fill="url(#metal)" />
          <Path d="M103 45v54m8-54v54" stroke={colors.deep} strokeOpacity={0.55} />
          <Path d="M55 53h37" stroke={pal.surface[1]} strokeOpacity={0.62} strokeLinecap="round" />
        </>)}
      </Animated.View>
      <Animated.View style={[full, { transform: [{ translateX: move(motion?.separation, 0, 21) }] }]}>
        {layer(<>
          <Defs><LinearGradient id="glass" x1="0" x2="0" y1="0" y2="1">
            <Stop offset="0" stopColor={pal.surface[1]} stopOpacity={0.8} />
            <Stop offset="1" stopColor={colors.accent} stopOpacity={0.52} />
          </LinearGradient></Defs>
          <Path d="M120 42H180C220 42 220 102 180 102H120Z" fill="url(#glass)" stroke={colors.accent} strokeWidth={1.4} />
          <Rect x={139} y={60} width={44} height={25} rx={5} fill={pal.surface[1]} fillOpacity={0.86} />
          <Path d="M146 69h30m-30 7h23" stroke={colors.deep} strokeOpacity={0.7} />
          <Path d="M137 51h39" stroke={pal.surface[1]} strokeOpacity={0.84} strokeLinecap="round" />
        </>)}
      </Animated.View>
      <Animated.View style={[full, { opacity: movement(motion?.seal, 1 - open, 0, 1) }]}>
        {layer(<><Rect x={115} y={40} width={10} height={64} rx={5} fill={colors.deep} />
          <Circle cx={120} cy={72} r={4} fill={pal.surface[1]} /></>)}
      </Animated.View>
    </>}
    {motion ? <Animated.View style={[full, {
      opacity: motion.pulse.interpolate({ inputRange: [0, 0.25, 1], outputRange: [0, 0.55, 0] }),
      transform: [{ scale: motion.pulse.interpolate({ inputRange: [0, 1], outputRange: [0.46, 1.3] }) }],
    }]}>{layer(<Ellipse cx={120} cy={paper ? 94 : 72} rx={58} ry={37} fill="none"
      stroke={paper ? pal.accent.primary : colors.accent} strokeWidth={2} />)}</Animated.View> : null}
  </View>;
}

export function WaitingProgress({ createdAt, openAt, now, accent }: { createdAt: string; openAt: string; now: number; accent?: string }) {
  const pal = usePalette();
  const start = Date.parse(createdAt);
  const span = Date.parse(openAt) - start;
  const progress = span > 0 ? Math.max(0, Math.min(1, (now - start) / span)) : 0;
  const color = accent ?? pal.capsule.sealed.accent;
  return pal.skin === "paper" ? <View pointerEvents="none" style={{ height: 12, width: "100%" }}>
    <Svg width="100%" height={12} viewBox="0 0 310 12" preserveAspectRatio="none">
      {Array.from({ length: 31 }, (_, tick) => <Path key={tick} d={`M${5 + tick * 10} 2v${tick % 5 === 0 ? 8 : 5}`}
        stroke={tick / 30 <= progress ? color : pal.border.default} />)}
      <Circle cx={5 + 300 * progress} cy={4} r={3} fill={color} />
    </Svg>
  </View> : <View style={{ width: "100%", height: 4, borderRadius: 2, backgroundColor: pal.border.default }}>
    <View style={{ width: `${Math.max(1, progress * 100)}%`, height: 4, borderRadius: 2, backgroundColor: color }} />
  </View>;
}
