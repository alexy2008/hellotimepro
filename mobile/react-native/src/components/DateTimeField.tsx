import { useRef, useState } from "react";
import { Pressable, ScrollView, View, type GestureResponderEvent } from "react-native";
import Svg, { Circle, Line, Text as SvgText } from "react-native-svg";
import { countdownTo, fmtDateTime, pad2 } from "@/utils/format";
import { calendarDay, clampOpen, DAY, MINUTE, openBounds } from "@/utils/openTime";
import { fontSize, space, usePalette } from "@/theme";
import { Button, Card, T } from "./ui";

const WEEK = ["一", "二", "三", "四", "五", "六", "日"];
const CLOCK = 184;
const CENTER = CLOCK / 2;

function dialPoint(step: number, steps: number, radius: number) {
  const angle = step / steps * Math.PI * 2;
  return { x: CENTER + Math.sin(angle) * radius, y: CENTER - Math.cos(angle) * radius };
}

function Clock({ time, onChange }: { time: number; onChange: (time: number) => void }) {
  const pal = usePalette();
  const d = new Date(time);
  const [hand, setHand] = useState<"hour" | "minute">("hour");
  const previous = useRef<number | null>(null);
  const current = useRef(time);
  const origin = useRef({ x: 0, y: 0 });
  const hour = dialPoint(d.getHours() + d.getMinutes() / 60, 12, 48);
  const minute = dialPoint(d.getMinutes(), 60, 68);

  function move(x: number, y: number) {
    const frac = ((Math.atan2(x - CENTER, CENTER - y) / (2 * Math.PI)) + 1) % 1;
    const value = Math.round(frac * (hand === "hour" ? 12 : 60)) % (hand === "hour" ? 12 : 60);
    const next = new Date(current.current);
    if (hand === "hour") next.setHours(value + (next.getHours() >= 12 ? 12 : 0));
    else if (previous.current === null) next.setMinutes(value, 0, 0);
    else {
      let delta = value - previous.current;
      if (delta > 30) delta -= 60;
      if (delta < -30) delta += 60;
      next.setMinutes(next.getMinutes() + delta, 0, 0);
    }
    previous.current = value;
    current.current = clampOpen(next.getTime());
    onChange(current.current);
  }

  function begin(e: GestureResponderEvent) {
    const { pageX, pageY, locationX, locationY } = e.nativeEvent;
    origin.current = { x: pageX - locationX, y: pageY - locationY };
    current.current = time;
    previous.current = null;
    move(locationX, locationY);
  }

  return (
    <View style={{ alignItems: "center", gap: space[2] }}>
      <View style={{ flexDirection: "row", gap: space[2], flexWrap: "wrap", justifyContent: "center" }}>
        <Button size="sm" title={`时 ${pad2(d.getHours())}`} variant={hand === "hour" ? "primary" : "ghost"} onPress={() => setHand("hour")} />
        <Button size="sm" title={`分 ${pad2(d.getMinutes())}`} variant={hand === "minute" ? "primary" : "ghost"} onPress={() => setHand("minute")} />
        <Button size="sm" title={d.getHours() >= 12 ? "下午" : "上午"} variant="ghost"
          onPress={() => onChange(new Date(time).setHours((d.getHours() + 12) % 24))} />
      </View>
      <View testID="amber-clock" onStartShouldSetResponder={() => true} onResponderGrant={begin}
        onResponderMove={(e) => move(e.nativeEvent.pageX - origin.current.x, e.nativeEvent.pageY - origin.current.y)}
        onResponderRelease={() => { if (hand === "hour") setHand("minute"); }}
        style={{ width: CLOCK, height: CLOCK }}>
        <View pointerEvents="none">
          <Svg width={CLOCK} height={CLOCK}>
            <Circle cx={CENTER} cy={CENTER} r={CENTER - 2} fill={pal.surface[3]} stroke={pal.accent.primary} />
            {Array.from({ length: 12 }, (_, i) => {
              const p = dialPoint(i, 12, 75);
              return <SvgText key={i} x={p.x} y={p.y + 4} textAnchor="middle" fill={pal.text.primary} fontSize={12}>{i || 12}</SvgText>;
            })}
            <Line x1={CENTER} y1={CENTER} x2={hour.x} y2={hour.y} stroke={pal.accent.primary} strokeWidth={4} strokeLinecap="round" />
            <Line x1={CENTER} y1={CENTER} x2={minute.x} y2={minute.y} stroke={pal.text.secondary} strokeWidth={2} strokeLinecap="round" />
            <Circle cx={CENTER} cy={CENTER} r={4} fill={pal.accent.primary} />
            <SvgText x={CENTER + 38} y={CENTER + 4} fill={pal.text.muted} fontSize={11}>{d.getDate()}</SvgText>
          </Svg>
        </View>
      </View>
    </View>
  );
}

function Timeline({ time, onChange }: { time: number; onChange: (time: number) => void }) {
  const pal = usePalette();
  const { min, max } = openBounds();
  const [width, setWidth] = useState(0);
  const origin = useRef(0);
  const year = new Date(time).getFullYear();
  const firstYear = new Date(min).getFullYear();
  const lastYear = new Date(max).getFullYear();

  function pick(x: number) {
    if (!width) return;
    const t = new Date(min + Math.round((max - min) * Math.max(0, Math.min(1, x / width)) / DAY) * DAY);
    const d = new Date(time);
    onChange(calendarDay(d, t.getFullYear(), t.getMonth(), t.getDate()));
  }

  return (
    <View style={{ gap: space[2] }}>
      <T tone="accent" size={fontSize.sm}>{pal.skin === "amber" ? "十年星轨" : "时间标尺"}</T>
      <View testID={pal.skin === "amber" ? "amber-orbit" : "paper-ruler"}
        onLayout={(e) => setWidth(e.nativeEvent.layout.width)}
        onStartShouldSetResponder={() => true}
        onResponderGrant={(e) => { origin.current = e.nativeEvent.pageX - e.nativeEvent.locationX; pick(e.nativeEvent.locationX); }}
        onResponderMove={(e) => pick(e.nativeEvent.pageX - origin.current)}
        style={{ height: 34, justifyContent: "center" }}>
        <View pointerEvents="none" style={{ height: 2, backgroundColor: pal.accent.primary }} />
        <View pointerEvents="none" style={{ position: "absolute", left: Math.max(0, Math.min(width - 14, (time - min) / (max - min) * width)),
          top: 10, width: 14, height: 14, borderRadius: pal.radius.full, backgroundColor: pal.accent.primary }} />
      </View>
      <ScrollView horizontal showsHorizontalScrollIndicator={false} keyboardShouldPersistTaps="handled" contentContainerStyle={{ gap: space[1] }}>
        {Array.from({ length: lastYear - firstYear + 1 }, (_, i) => firstYear + i).map((y) => (
          <Button key={y} title={String(y)} size="sm" variant={y === year ? "primary" : "ghost"} onPress={() => {
            const d = new Date(time);
            onChange(calendarDay(d, y, d.getMonth(), d.getDate()));
          }} />
        ))}
      </ScrollView>
    </View>
  );
}

export function DateTimeField({ value, onChange }: { value: number; onChange: (time: number) => void }) {
  const pal = usePalette();
  const [open, setOpen] = useState(false);
  const [limitHint, setLimitHint] = useState("");
  const d = new Date(value);
  const year = d.getFullYear();
  const month = d.getMonth();
  const first = (new Date(year, month, 1).getDay() + 6) % 7;
  const days = new Date(year, month + 1, 0).getDate();
  const { min, max } = openBounds();
  const cd = countdownTo(d.toISOString());
  const change = (time: number) => {
    setLimitHint(time < min ? "已到最早开启时间" : time > max ? "已到最晚开启时间" : "");
    onChange(clampOpen(time));
  };
  const byMonth = (delta: number) => change(calendarDay(d, year, month + delta, d.getDate()));
  const adjust = (delta: number) => change(value + delta * MINUTE);

  return (
    <View style={{ gap: space[2] }}>
      <Pressable testID="create-openat" accessibilityRole="button" accessibilityState={{ expanded: open }}
        onPress={() => { setLimitHint(""); setOpen(!open); }} style={{ padding: space[3], borderRadius: pal.radius.md, backgroundColor: pal.surface[3] }}>
        <T weight="600">{fmtDateTime(d.toISOString())}　{open ? "⌃" : "⌄"}</T>
        <T tone="secondary" size={fontSize.sm}>{`还有 ${cd.days} 天 ${cd.hours} 小时 ${cd.minutes} 分钟`}</T>
      </Pressable>
      {open ? <Card style={{ gap: space[3], padding: space[3] }}>
        <Timeline time={value} onChange={change} />
        <View style={{ flexDirection: "row", alignItems: "center", justifyContent: "space-between" }}>
          <Button title="‹" variant="ghost" size="sm" onPress={() => byMonth(-1)} />
          <T weight="600">{year} 年 {month + 1} 月</T>
          <Button title="›" variant="ghost" size="sm" onPress={() => byMonth(1)} />
        </View>
        <View style={{ flexDirection: "row", flexWrap: "wrap" }}>
          {WEEK.map((day) => <View key={day} style={{ width: "14.28%", alignItems: "center" }}><T tone="muted">{day}</T></View>)}
          {Array.from({ length: first + days }, (_, i) => {
            const day = i - first + 1;
            if (day < 1) return <View key={i} style={{ width: "14.28%" }} />;
            const endOfDay = new Date(year, month, day, 23, 59, 59).getTime();
            const startOfDay = new Date(year, month, day).getTime();
            const selected = day === d.getDate();
            return <Pressable key={i} accessibilityRole="button" accessibilityState={{ selected }}
              accessibilityLabel={`${month + 1}月${day}日`} disabled={endOfDay < min || startOfDay > max}
              onPress={() => change(calendarDay(d, year, month, day))}
              style={{ width: "14.28%", height: 38, alignItems: "center", justifyContent: "center",
                borderRadius: pal.radius.sm, backgroundColor: selected ? pal.accent.soft : "transparent",
                opacity: endOfDay < min || startOfDay > max ? 0.4 : 1 }}>
              <T tone={selected ? "accent" : "primary"}>{day}</T>
            </Pressable>;
          })}
        </View>
        {pal.skin === "amber" ? <Clock time={value} onChange={change} /> : null}
        <View style={{ flexDirection: "row", flexWrap: "wrap", alignItems: "center", justifyContent: "center", gap: space[1] }}>
          {[-60, -1, 0, 1, 60].map((delta) => delta
            ? <Button key={delta} size="sm" title={delta > 0 ? `+${delta}` : String(delta)} variant="ghost" onPress={() => adjust(delta)} />
            : <T key={0} mono weight="600">{pad2(d.getHours())}:{pad2(d.getMinutes())}</T>)}
        </View>
        {limitHint ? <T tone="accent" size={fontSize.sm}>{limitHint}</T> : null}
        <Button title="就这一刻" testID="openat-confirm" onPress={() => setOpen(false)} />
      </Card> : null}
    </View>
  );
}
