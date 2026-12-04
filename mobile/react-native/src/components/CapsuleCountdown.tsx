import { useEffect, useRef, useState } from "react";
import { Animated, StyleSheet, View } from "react-native";
import { fontSize, space, usePalette } from "@/theme";
import { pad2, type Countdown } from "@/utils/format";
import { useReducedMotion } from "./CapsuleMoment";
import { T } from "./ui";

const height = 37;

function useDigitMotion(value: string, reduced: boolean, duration: number) {
  const last = useRef(value);
  const [previous, setPrevious] = useState(value);
  const progress = useRef(new Animated.Value(1)).current;
  useEffect(() => {
    const before = last.current;
    last.current = value;
    if (reduced || before === value) { progress.setValue(1); setPrevious(value); return; }
    setPrevious(before);
    progress.setValue(0);
    const animation = Animated.timing(progress, { toValue: 1, duration, useNativeDriver: true });
    animation.start(({ finished }) => { if (finished) setPrevious(value); });
    return () => animation.stop();
  }, [value, reduced, duration, progress]);
  return { previous, progress };
}

function PaperNumber({ value, reduced }: { value: string; reduced: boolean }) {
  const pal = usePalette();
  const { progress } = useDigitMotion(value, reduced, 230);
  return <View style={{ alignItems: "center", borderBottomWidth: 1, borderColor: pal.border.subtle, width: "100%" }}>
    <Animated.View style={{
      opacity: progress.interpolate({ inputRange: [0, 1], outputRange: [0.38, 1] }),
      transform: [{ translateY: progress.interpolate({ inputRange: [0, 1], outputRange: [-6, 0] }) }],
    }}><T display style={{ color: pal.capsule.sealed.accent, lineHeight: height }} size={fontSize.xl}>{value}</T></Animated.View>
  </View>;
}

function SplitDigit({ value, reduced }: { value: string; reduced: boolean }) {
  const pal = usePalette();
  const { previous, progress } = useDigitMotion(value, reduced, 290);
  const number = (digit: string) => <T mono center weight="700" size={fontSize.base} tone="signal"
    style={{ lineHeight: height, includeFontPadding: false }}>{digit}</T>;
  function half(digit: string, top: boolean) {
    return <View style={{ position: "absolute", left: 0, right: 0, top: top ? 0 : height / 2,
      height: height / 2, overflow: "hidden", backgroundColor: pal.surface[3] }}>
      <View style={{ marginTop: top ? 0 : -height / 2 }}>{number(digit)}</View>
    </View>;
  }
  return <View style={{ height, width: 22, backgroundColor: pal.surface[3], borderRadius: space[1],
    borderColor: pal.border.default, borderWidth: StyleSheet.hairlineWidth, overflow: "hidden" }}>
    {number(value)}
    {previous !== value ? <>
      <Animated.View style={[StyleSheet.absoluteFill, { opacity: progress.interpolate({
        inputRange: [0, 0.49, 0.5, 1], outputRange: [1, 1, 0, 0],
      }) }]}>
        {half(previous, false)}
        <Animated.View style={[StyleSheet.absoluteFill, { transform: [{ perspective: 100 }, {
          rotateX: progress.interpolate({ inputRange: [0, 0.5, 1], outputRange: ["0deg", "-90deg", "-90deg"] }),
        }] }]}>{half(previous, true)}</Animated.View>
      </Animated.View>
      <Animated.View style={[StyleSheet.absoluteFill, { opacity: progress.interpolate({
        inputRange: [0, 0.5, 0.51, 1], outputRange: [0, 0, 1, 1],
      }), transform: [{ perspective: 100 }, {
        rotateX: progress.interpolate({ inputRange: [0, 0.5, 1], outputRange: ["88deg", "88deg", "0deg"] }),
      }] }]}>{half(value, false)}</Animated.View>
    </> : null}
    <View style={{ position: "absolute", left: 0, right: 0, top: height / 2,
      height: 1, backgroundColor: pal.text.muted, opacity: 0.36 }} />
  </View>;
}

export function CapsuleCountdown({ countdown }: { countdown: Countdown }) {
  const pal = usePalette();
  const reduced = useReducedMotion();
  const units = [[countdown.days, "天"], [countdown.hours, "时"], [countdown.minutes, "分"], [countdown.seconds, "秒"]] as const;
  return <View testID="countdown" style={{ width: "100%", flexDirection: "row", justifyContent: "center", flexWrap: "wrap", gap: space[2] }}>
    {units.map(([value, unit]) => <View key={unit} accessible accessibilityLabel={`${value}${unit}`}
      style={{ flexGrow: 1, alignItems: "center", gap: space[1] }}>
      {pal.skin === "paper" ? <PaperNumber value={pad2(value)} reduced={reduced} /> :
        <View style={{ flexDirection: "row", gap: 2 }}>{[...pad2(value)].map((digit, i) =>
          <SplitDigit key={i} value={digit} reduced={reduced} />)}</View>}
      <T tone="muted" size={fontSize.xs}>{unit}</T>
    </View>)}
  </View>;
}
