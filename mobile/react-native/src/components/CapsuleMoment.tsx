import { useEffect, useMemo, useRef, useState } from "react";
import { AccessibilityInfo, Animated, Easing, View } from "react-native";
import * as Clipboard from "expo-clipboard";
import { useRouter } from "expo-router";
import { capsuleLink } from "@/api/config";
import type { CapsuleDetail } from "@/types";
import { fontSize, space, usePalette } from "@/theme";
import { fmtDateTime } from "@/utils/format";
import { Button, Card, T } from "./ui";
import { CapsuleArtwork } from "./CapsuleArtwork";

function useMotionPreference() {
  const [reduced, setReduced] = useState<boolean | null>(null);
  useEffect(() => {
    let active = true;
    let receivedChange = false;
    void AccessibilityInfo.isReduceMotionEnabled().then((value) => {
      if (active && !receivedChange) setReduced(value);
    }, () => { if (active && !receivedChange) setReduced(true); });
    const subscription = AccessibilityInfo.addEventListener("reduceMotionChanged", (value) => {
      receivedChange = true;
      setReduced(value);
    });
    return () => { active = false; subscription.remove(); };
  }, []);
  return reduced;
}

export function useReducedMotion() {
  return useMotionPreference() ?? true;
}

function tween(value: Animated.Value, toValue: number, duration: number) {
  return Animated.timing(value, { toValue, duration, easing: Easing.inOut(Easing.ease), useNativeDriver: true });
}

export function CapsuleCeremony({ code, opening, onFinish }: {
  code: string; opening: boolean; onFinish: () => void;
}) {
  const pal = usePalette();
  const paper = pal.skin === "paper";
  const reduced = useMotionPreference();
  const finish = useRef(onFinish);
  finish.current = onFinish;
  const motion = useMemo(() => ({
    separation: new Animated.Value(opening ? 0 : 1),
    letter: new Animated.Value(opening ? 0 : 1),
    seal: new Animated.Value(opening ? 1 : 0),
    pulse: new Animated.Value(0),
    tilt: new Animated.Value(0),
  }), [opening]);

  useEffect(() => {
    if (reduced === null) return;
    if (reduced) { finish.current(); return; }
    const { separation, letter, seal, pulse, tilt } = motion;
    separation.setValue(opening ? 0 : 1);
    letter.setValue(opening ? 0 : 1);
    seal.setValue(opening ? 1 : 0);
    pulse.setValue(0);
    tilt.setValue(0);
    const animation = opening ? Animated.sequence([
      paper ? Animated.delay(190) : Animated.sequence([-1, 1, -0.5, 0].map((angle) => tween(tilt, angle, 65))),
      Animated.parallel([
        tween(separation, 1, 380),
        tween(seal, 0, 270),
        Animated.sequence([Animated.delay(165), tween(letter, 1, 470)]),
        tween(pulse, 1, 650),
      ]),
    ]) : Animated.sequence([
      Animated.delay(110),
      tween(letter, 0, 320),
      tween(separation, 0, 360),
      Animated.parallel([tween(seal, 1, 280), tween(pulse, 1, 390)]),
    ]);
    animation.start(({ finished }) => { if (finished) finish.current(); });
    return () => animation.stop();
  }, [motion, opening, paper, reduced]);

  return <Card style={{ alignItems: "center", gap: space[3] }}>
    <Animated.View style={{ transform: [{ rotate: motion.tilt.interpolate({ inputRange: [-1, 1], outputRange: ["-5deg", "5deg"] }) }] }}>
      <CapsuleArtwork width={238} code={code} motion={motion} cracked={opening && !reduced} />
    </Animated.View>
    <T tone="muted" size={fontSize.sm}>{opening ? "时间到了，胶囊正在开启…" : "正在封存…"}</T>
  </Card>;
}

export function CopyCapsule({ code }: { code: string }) {
  const [message, setMessage] = useState("");
  async function copy(link: boolean) {
    try {
      await Clipboard.setStringAsync(link ? capsuleLink(code) : code);
      setMessage(link ? "已复制链接" : "已复制胶囊码");
    } catch { setMessage("复制失败，请再试一次"); }
  }
  return <View style={{ gap: space[2] }}>
    <View style={{ flexDirection: "row", flexWrap: "wrap", gap: space[2] }}>
      <Button title="复制胶囊码" testID="copy-code" variant="ghost" onPress={() => void copy(false)} />
      <Button title="复制链接" testID="copy-link" variant="ghost" onPress={() => void copy(true)} />
    </View>
    {message ? <T tone="secondary" size={fontSize.sm}>{message}</T> : null}
  </View>;
}

function ReceiptCode({ code }: { code: string }) {
  const pal = usePalette();
  const reduced = useMotionPreference();
  const progress = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    if (reduced === null) return;
    if (reduced) { progress.setValue(1); return; }
    progress.setValue(0);
    const animation = tween(progress, 1, 490);
    animation.start();
    return () => animation.stop();
  }, [progress, reduced]);
  return <View testID="seal-code" accessible accessibilityLabel={code} style={{ flexDirection: "row", gap: space[1] }}>
    {[...code].map((char, index) => {
      const frame = progress.interpolate({ inputRange: [index * 0.057, index * 0.057 + 0.52], outputRange: [0, 1], extrapolate: "clamp" });
      return <Animated.View key={index} style={{
        flex: 1, minHeight: 36, justifyContent: "center", alignItems: "center",
        marginLeft: index === 4 ? space[1] : 0,
        backgroundColor: pal.surface[3], borderRadius: pal.radius.sm, opacity: frame,
        transform: pal.skin === "paper"
          ? [{ translateY: frame.interpolate({ inputRange: [0, 1], outputRange: [8, 0] }) }]
          : [{ perspective: 260 }, { rotateX: frame.interpolate({ inputRange: [0, 1], outputRange: ["-85deg", "0deg"] }) }],
      }}><T mono weight="600">{char}</T></Animated.View>;
    })}
  </View>;
}

export function SealReceipt({ capsule, onAgain }: { capsule: CapsuleDetail; onAgain: () => void }) {
  const router = useRouter();
  const pal = usePalette();
  const [ready, setReady] = useState(false);
  if (!ready) return <CapsuleCeremony code={capsule.code} opening={false} onFinish={() => setReady(true)} />;
  return <View testID="sealed-receipt">
    <Card style={{ gap: space[4], paddingVertical: space[5] }}>
      <View style={{ alignItems: "center" }}><CapsuleArtwork width={228} code={capsule.code} /></View>
      <T display weight="700" size={fontSize["2xl"]}>封存完成</T>
      <T weight="600">{pal.skin === "paper" ? `《${capsule.title}》` : capsule.title}</T>
      <ReceiptCode code={capsule.code} />
      <T tone="secondary">开启于 {fmtDateTime(capsule.openAt)}</T>
      <CopyCapsule key={capsule.code} code={capsule.code} />
      <Button title="查看这枚胶囊" onPress={() => router.push(`/c/${capsule.code}`)} />
      <Button title="再写一枚" variant="ghost" onPress={onAgain} />
    </Card>
  </View>;
}
