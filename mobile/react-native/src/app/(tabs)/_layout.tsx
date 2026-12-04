import { Tabs, useRouter } from "expo-router";
import { Platform, StyleSheet, type ColorValue } from "react-native";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import Svg, { Circle, Path, Rect } from "react-native-svg";
import { fonts, space, usePalette } from "@/theme";
import { useLoginPrompt } from "@/components/AuthGate";

function TabIcon({ kind, color }: { kind: "plaza" | "open" | "create" | "me"; color: ColorValue }) {
  const ink = String(color);
  return <Svg width={22} height={22} viewBox="0 0 24 24" fill="none" stroke={ink} strokeWidth={1.7}
    strokeLinejoin="round" strokeLinecap="round" accessible={false}>
    {kind === "plaza" ? <Path d="M3.5 3.5h7v7h-7zm10 0h7v7h-7zm-10 10h7v7h-7zm10 0h7v7h-7z" /> :
      kind === "open" ? <><Rect x={5} y={10} width={13} height={11} rx={2} /><Path d="M9 10V6a4 4 0 0 1 8 0M11.5 14v3" /></> :
      kind === "create" ? <><Circle cx={12} cy={12} r={9} /><Path d="M8 12h8m-4-4v8" /></> :
      <><Circle cx={12} cy={12} r={9} /><Circle cx={12} cy={9} r={2.5} /><Path d="M6.8 18a5.5 5.5 0 0 1 10.4 0" /></>}
  </Svg>;
}

export default function TabsLayout() {
  const pal = usePalette();
  const insets = useSafeAreaInsets();
  const router = useRouter();
  const { requireLogin, dialog } = useLoginPrompt();
  return <>
    <Tabs safeAreaInsets={{ bottom: 0 }} screenOptions={{
      headerShown: false,
      tabBarHideOnKeyboard: Platform.OS === "ios",
      tabBarActiveTintColor: pal.signal.primary,
      tabBarInactiveTintColor: pal.text.primary,
      tabBarActiveBackgroundColor: pal.accent.soft,
      tabBarStyle: {
        height: 61, marginHorizontal: space[4], marginBottom: Math.max(insets.bottom, space[2]),
        backgroundColor: pal.surface[1],
        borderColor: pal.border.default, borderWidth: StyleSheet.hairlineWidth,
        borderRadius: pal.skin === "paper" ? pal.radius.sm : pal.radius.full,
        shadowColor: pal.text.primary, shadowOpacity: 0.14, shadowRadius: 12,
        shadowOffset: { width: 0, height: 4 }, elevation: 3,
      },
      tabBarItemStyle: { margin: space[1], borderRadius: pal.radius.full, overflow: "hidden" },
      tabBarLabelStyle: { fontFamily: fonts.sansMedium, fontSize: 11 },
      sceneStyle: { backgroundColor: pal.surface[0] },
    }}>
      <Tabs.Screen name="index" options={{ tabBarButtonTestID: "tab-plaza", title: "广场",
        tabBarIcon: ({ color }) => <TabIcon kind="plaza" color={color} /> }} />
      <Tabs.Screen name="open" options={{ tabBarButtonTestID: "tab-open", title: "开启",
        tabBarIcon: ({ color }) => <TabIcon kind="open" color={color} /> }} />
      <Tabs.Screen name="create" listeners={{ tabPress: (event) => {
        event.preventDefault();
        requireLogin("/create", "登录后才能写胶囊", () => router.navigate("/create"));
      } }} options={{ tabBarButtonTestID: "tab-create", title: "创建",
        tabBarIcon: ({ color }) => <TabIcon kind="create" color={color} /> }} />
      <Tabs.Screen name="me" options={{ tabBarButtonTestID: "tab-me", title: "我的",
        tabBarIcon: ({ color }) => <TabIcon kind="me" color={color} /> }} />
    </Tabs>
    {dialog}
  </>;
}
