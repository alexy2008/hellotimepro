import { useCallback, useEffect } from "react";
import { AppState, Pressable, ScrollView, View } from "react-native";
import Svg, { Circle, Path } from "react-native-svg";
import { useFocusEffect, useRouter } from "expo-router";
import { usePlaza } from "@/stores/plaza";
import { useAuth } from "@/stores/auth";
import { fmtDate, fmtNumber } from "@/utils/format";
import { fontSize, space, usePalette } from "@/theme";
import { Alert, Button, Card, Screen, T } from "@/components/ui";
import { ScreenHeader, ThemeToggle } from "@/components/chrome";
import { PlazaToolbar } from "@/components/PlazaToolbar";
import { CapsuleList } from "@/components/CapsuleList";
import { CapsuleCard } from "@/components/CapsuleCard";
import { CapsuleArtwork } from "@/components/CapsuleArtwork";
import { CapsuleCodeInput } from "@/components/CapsuleCodeInput";
import { Pagination } from "@/components/Pagination";
import { useLoginPrompt } from "@/components/AuthGate";

const STAR_POINTS = [[14, 22], [34, 72], [181, 56], [235, 21], [276, 76], [307, 43], [333, 12], [351, 59]];

function AmberSky() {
  const pal = usePalette();
  return <View pointerEvents="none" importantForAccessibility="no-hide-descendants"
    style={{ position: "absolute", top: space[2], right: space[2], left: space[2], height: 110, opacity: 0.45 }}>
    <Svg width="100%" height="100%" viewBox="0 0 360 100" preserveAspectRatio="xMidYMid slice">
      <Path d="M -20 84 Q 163 -30 372 55 M 176 110 Q 264 7 380 24" fill="none" stroke={pal.accent.primary} strokeOpacity={0.22} />
      {STAR_POINTS.map(([x, y], i) => <Circle key={x} cx={x} cy={y} r={i % 3 === 0 ? 2 : 1} fill={pal.accent.primary} />)}
    </Svg>
  </View>;
}

export default function PlazaScreen() {
  const pal = usePalette();
  const router = useRouter();
  const plaza = usePlaza();
  const session = useAuth((s) => s.session);
  const { requireLogin, dialog } = useLoginPrompt();
  const { fetch } = plaza;

  useFocusEffect(useCallback(() => {
    void fetch();
    const listener = AppState.addEventListener("change", (state) => { if (state === "active") void fetch(); });
    return () => listener.remove();
  }, [fetch, session]));

  const next = plaza.stats?.nextOpenAt;
  useEffect(() => {
    if (!next) return;
    const delay = Date.parse(next) - Date.now() + 1000;
    if (delay <= 0 || delay > 2 ** 31 - 1) return;
    const timer = setTimeout(() => void fetch(), delay);
    return () => clearTimeout(timer);
  }, [next, fetch]);

  function create() {
    requireLogin("/create", "登录后才能写胶囊", () => router.navigate("/create"));
  }

  const entry = <Button title="写一枚胶囊" testID="home-create" onPress={create} />;
  const code = <CapsuleCodeInput />;
  return (
    <Screen>
      <ScreenHeader title="胶囊广场" right={<>
        <Pressable accessibilityRole="button" accessibilityLabel="关于" onPress={() => router.push("/about")} hitSlop={8}>
          <T tone="muted" size={20}>ⓘ</T>
        </Pressable>
        <ThemeToggle />
      </>} />
      <ScrollView keyboardShouldPersistTaps="handled" contentContainerStyle={{ padding: space[4], paddingBottom: space[8], gap: space[4] }}>
        <Card style={{ gap: space[4], borderTopWidth: pal.skin === "paper" ? 3 : 1, borderTopColor: pal.accent.primary }}>
          {pal.skin === "amber" ? <AmberSky /> : null}
          <View style={{ flexDirection: "row", alignItems: "center", gap: space[2] }}>
            <View style={{ flex: 1, gap: space[2] }}>
              <T display center={pal.skin === "amber"} weight="700" size={fontSize["2xl"]}>
                {pal.skin === "paper" ? "把此刻，\n寄给" : "把此刻，寄给"}<T display tone="signal" size={fontSize["2xl"]}>未来</T>
              </T>
              <T tone="secondary" center={pal.skin === "amber"}>{pal.skin === "paper"
                ? "写一封信，交给未来的某一天。" : "选一个未来的时刻，把此刻封进胶囊。"}</T>
            </View>
            {pal.skin === "paper" ? <View style={{ transform: [{ rotate: "-8deg" }] }}>
              <CapsuleArtwork width={96} />
            </View> : null}
          </View>
          {entry}
          <View style={{ gap: space[2], paddingTop: space[2] }}>
            <T weight="600">手里有胶囊码？</T>
            {code}
          </View>
        </Card>
        <Card style={{ gap: space[3] }}>
            <T display size={fontSize.lg}>广场概览</T>
            <View style={{ flexDirection: "row", justifyContent: "space-between", gap: space[2] }}>
              {([["all", "全部"], ["unopened", "封存中"], ["opened", "已开启"]] as const).map(([key, label]) => (
                <View key={key}><T tone="accent" mono weight="700" size={fontSize.lg}>{plaza.stats ? fmtNumber(plaza.stats.counts[key]) : "—"}</T><T tone="secondary">{label}</T></View>
              ))}
            </View>
            <T tone="secondary">最远开启 {plaza.stats?.farthestOpenAt ? fmtDate(plaza.stats.farthestOpenAt) : "—"}</T>
            <T tone="secondary">最近开启 {next ? fmtDate(next) : "—"}</T>
        </Card>
        {plaza.featured ? <View style={{ gap: space[2] }}>
          <T display size={fontSize.lg}>最受期待的一枚</T>
          <CapsuleCard capsule={plaza.featured} />
        </View> : null}
        <PlazaToolbar />
        {plaza.error ? <View testID="list-error" style={{ gap: space[2] }}>
          <Alert variant="danger">{plaza.error}</Alert>
          <Button title="重试" testID="list-retry" onPress={() => void fetch()} />
        </View> : <CapsuleList items={plaza.items} loading={plaza.loading} emptyHint={
          <View testID="list-empty" style={{ gap: space[3], paddingVertical: space[4] }}>
            <T tone="muted">没有找到符合条件的胶囊</T>
            <Button title="写一枚胶囊" onPress={create} />
          </View>
        } />}
        <Pagination page={plaza.page} totalPages={plaza.pagination?.totalPages ?? 0} onChange={plaza.setPage} />
      </ScrollView>
      {dialog}
    </Screen>
  );
}
