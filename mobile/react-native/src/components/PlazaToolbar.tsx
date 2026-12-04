import { useEffect, useRef, useState } from "react";
import { Animated, Pressable, StyleSheet, TextInput, View } from "react-native";
import { LinearGradient } from "expo-linear-gradient";
import Svg, { Circle, Path } from "react-native-svg";
import { usePlaza } from "@/stores/plaza";
import type { PlazaFilter, PlazaSort } from "@/types";
import { fonts, fontSize, space, usePalette } from "@/theme";
import { useReducedMotion } from "./CapsuleMoment";
import { T } from "./ui";

const SORTS: Array<{ key: PlazaSort; label: string }> = [
  { key: "new", label: "最新" },
  { key: "hot", label: "热门" },
];
const FILTERS: Array<{ key: PlazaFilter; label: string }> = [
  { key: "all", label: "全部" },
  { key: "unopened", label: "封存中" },
  { key: "opened", label: "已开启" },
];

function Segmented<T extends string>({ options, value, onChange }: {
  options: Array<{ key: T; label: string }>;
  value: T;
  onChange: (v: T) => void;
}) {
  const pal = usePalette();
  const paper = pal.skin === "paper";
  const reduced = useReducedMotion();
  const [width, setWidth] = useState(0);
  const selected = Math.max(0, options.findIndex((option) => option.key === value));
  const position = useRef(new Animated.Value(selected)).current;
  useEffect(() => {
    if (paper || reduced) { position.setValue(selected); return; }
    const animation = Animated.timing(position, { toValue: selected, duration: 240, useNativeDriver: true });
    animation.start();
    return () => animation.stop();
  }, [paper, reduced, position, selected]);

  const spacing = space[1];
  const step = (width + spacing) / options.length;
  return <View style={{
    borderRadius: pal.radius.full, padding: paper ? 0 : spacing,
    borderWidth: paper ? 0 : StyleSheet.hairlineWidth, borderColor: pal.border.subtle,
    backgroundColor: paper ? "transparent" : pal.surface[3],
  }}>
    <View onLayout={(event) => setWidth(event.nativeEvent.layout.width)}
      style={{ flexDirection: "row", gap: spacing }}>
      {!paper && width > spacing * (options.length - 1) && pal.gradient ? (
        <Animated.View pointerEvents="none" style={{
          position: "absolute", top: 0, bottom: 0, width: step - spacing,
          transform: [{ translateX: Animated.multiply(position, step) }],
          borderRadius: pal.radius.full, overflow: "hidden",
        }}><LinearGradient colors={pal.gradient} end={{ x: 1, y: 1 }} style={StyleSheet.absoluteFill} /></Animated.View>
      ) : null}
      {options.map((option) => {
        const active = option.key === value;
        return <Pressable key={option.key} testID={`plaza-option-${option.key}`} accessibilityRole="button"
          accessibilityState={{ selected: active }} onPress={() => onChange(option.key)} style={{
            flex: 1, minHeight: 44, alignItems: "center", justifyContent: "center", paddingHorizontal: spacing,
            borderRadius: paper ? pal.radius.sm : pal.radius.full,
            borderWidth: paper ? StyleSheet.hairlineWidth : 0,
            borderColor: active ? pal.signal.primary : pal.border.default,
            backgroundColor: paper ? active ? pal.accent.soft : pal.surface[1] : "transparent",
          }}>
          <T size={fontSize.sm} weight={active ? "600" : "400"} center style={{
            color: active ? paper ? pal.signal.primary : pal.brand.on : pal.text.secondary,
          }}>{option.label}</T>
        </Pressable>;
      })}
    </View>
  </View>;
}

export function PlazaToolbar() {
  const pal = usePalette();
  const paper = pal.skin === "paper";
  const counts = usePlaza((s) => s.stats?.counts);
  const sort = usePlaza((s) => s.sort);
  const filter = usePlaza((s) => s.filter);
  const q = usePlaza((s) => s.q);
  const setSort = usePlaza((s) => s.setSort);
  const setFilter = usePlaza((s) => s.setFilter);
  const setQ = usePlaza((s) => s.setQ);
  const [draft, setDraft] = useState(q);
  const [focused, setFocused] = useState(false);

  useEffect(() => {
    if (draft === q) return;
    const timer = setTimeout(() => setQ(draft), 300);
    return () => clearTimeout(timer);
  }, [draft, q, setQ]);

  return <View style={{
    gap: space[2], padding: paper ? 0 : space[3], borderRadius: pal.radius.lg,
    backgroundColor: paper ? "transparent" : pal.surface[1],
    borderColor: pal.border.subtle, borderWidth: paper ? 0 : StyleSheet.hairlineWidth,
  }}>
    <Segmented options={SORTS} value={sort} onChange={setSort} />
    <Segmented options={FILTERS.map((item) => ({ ...item, label: counts ? `${item.label} ${counts[item.key]}` : item.label }))}
      value={filter} onChange={setFilter} />
    <View style={{ flexDirection: "row", alignItems: "center", gap: space[2], minHeight: 44,
      backgroundColor: pal.surface[3], borderColor: !paper && focused ? pal.accent.primary : pal.border.default,
      borderWidth: 1, borderRadius: paper ? pal.radius.sm : pal.radius.full, paddingHorizontal: space[3] }}>
      {!paper ? <Svg width={17} height={17} viewBox="0 0 20 20" accessible={false}>
        <Circle cx={8.3} cy={8.3} r={5.3} stroke={pal.text.muted} strokeWidth={1.6} fill="none" />
        <Path d="m12 12 4.2 4.2" stroke={pal.text.muted} strokeWidth={1.6} strokeLinecap="round" />
      </Svg> : null}
      <TextInput testID="plaza-search" value={draft} autoCorrect={false} returnKeyType="search"
        onFocus={() => setFocused(true)} onBlur={() => setFocused(false)}
        onChangeText={(value) => setDraft(Array.from(value).slice(0, 50).join(""))}
        placeholder="搜索标题或昵称…" placeholderTextColor={pal.text.muted}
        style={{ flex: 1, color: pal.text.primary, fontFamily: fonts.sans, fontSize: fontSize.base, paddingVertical: space[2] }} />
      {!paper && draft ? <Pressable accessibilityLabel="清空搜索" accessibilityRole="button"
        hitSlop={8} onPress={() => { setDraft(""); if (q) setQ(""); }}>
        <T tone="muted" size={fontSize.lg}>×</T>
      </Pressable> : null}
    </View>
  </View>;
}
