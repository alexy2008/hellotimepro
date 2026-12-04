import { useCallback, useRef, useState } from "react";
import { ScrollView, View } from "react-native";
import { useFocusEffect, useRouter } from "expo-router";
import { useAuth } from "@/stores/auth";
import { useCapsule } from "@/stores/capsule";
import type { CapsuleListItem, MyStats } from "@/types";
import { fontSize, space } from "@/theme";
import { Alert, Button, Card, Screen, T } from "@/components/ui";
import { ScreenHeader, ThemeToggle } from "@/components/chrome";
import { AuthGate, ConfirmDialog } from "@/components/AuthGate";
import { Avatar } from "@/components/media";
import { CapsuleList } from "@/components/CapsuleList";

const METRICS: [keyof MyStats, string][] = [
  ["created", "创建"], ["opened", "已开启"], ["unopened", "封存中"],
  ["inPlaza", "已公开"], ["favoritesReceived", "收到收藏"], ["favoritesGiven", "我的收藏"],
];

function MeHub() {
  const router = useRouter();
  const user = useAuth((s) => s.user);
  const logout = useAuth((s) => s.logout);
  const { mine, favorites, stats, statsError, fetchList, fetchStats, deleteCapsule } = useCapsule();
  const [tab, setTab] = useState<"mine" | "favorites">("mine");
  const [candidate, setCandidate] = useState<CapsuleListItem | null>(null);
  const [deleting, setDeleting] = useState(false);
  const [notice, setNotice] = useState<{ error: boolean; text: string } | null>(null);
  const locked = useRef(false);

  useFocusEffect(useCallback(() => {
    void fetchList(tab);
    void fetchStats();
  }, [tab, fetchList, fetchStats]));

  async function remove(item: CapsuleListItem) {
    if (locked.current) return;
    locked.current = true;
    setDeleting(true);
    setNotice(null);
    try {
      await deleteCapsule(item.id);
      setNotice({ error: false, text: `已删除《${item.title}》` });
    } catch {
      setNotice({ error: true, text: "删除失败，请稍后重试" });
    } finally {
      locked.current = false;
      setDeleting(false);
    }
  }

  const slice = tab === "mine" ? mine : favorites;
  return (
    <Screen>
      <ScreenHeader title="我的空间" right={<ThemeToggle />} />
      <ScrollView keyboardShouldPersistTaps="handled" contentContainerStyle={{ padding: space[4], gap: space[4], paddingBottom: space[8] }}>
        <Card style={{ flexDirection: "row", alignItems: "center", gap: space[3] }}>
          <Avatar avatarId={user?.avatarId} size={52} />
          <View style={{ flex: 1 }}>
            <T display size={fontSize.lg}>{user?.nickname}</T>
            <T tone="secondary">{user?.email}</T>
          </View>
        </Card>
        <View style={{ flexDirection: "row", flexWrap: "wrap", gap: space[2] }}>
          <Button title="账号设置" variant="ghost" onPress={() => router.push("/settings")} />
          <Button title="登出" testID="logout" variant="ghost" onPress={() => { router.replace("/"); void logout(); }} />
        </View>
        {stats ? <Card style={{ gap: space[2] }}>
          <T display size={fontSize.lg}>个人统计</T>
          <View style={{ flexDirection: "row", flexWrap: "wrap", rowGap: space[3] }}>
            {METRICS.map(([id, label]) => <View key={id} testID={`me-stat-${id}`} style={{ width: "33.3%" }}>
              <T tone="accent" mono weight="700">{stats[id]}</T><T tone="secondary" size={fontSize.sm}>{label}</T>
            </View>)}
          </View>
        </Card> : null}
        {statsError ? <Button title="重试个人统计" variant="ghost" onPress={() => void fetchStats()} /> : null}
        <View style={{ flexDirection: "row", gap: space[2] }}>
          <Button title="我创建的" testID="me-created" variant={tab === "mine" ? "primary" : "ghost"} onPress={() => setTab("mine")} style={{ flex: 1 }} />
          <Button title="我收藏的" testID="me-favorites" variant={tab === "favorites" ? "primary" : "ghost"} onPress={() => setTab("favorites")} style={{ flex: 1 }} />
        </View>
        {notice ? <Alert variant={notice.error ? "danger" : "success"}>{notice.text}</Alert> : null}
        {slice.error ? <View testID="list-error" style={{ gap: space[2] }}>
          <Alert variant="danger">{slice.error}</Alert>
          <Button title="重试" testID="list-retry" onPress={() => void fetchList(tab, slice.items.length ? "repair" : "reset")} />
        </View> : null}
        {slice.items.length || !slice.error ? <CapsuleList items={slice.items} loading={slice.loading}
          hideFavorite={tab === "mine"} showCreator={tab !== "mine"}
          emptyHint={<View testID="list-empty" style={{ gap: space[3] }}>
            <T tone="muted">{tab === "mine" ? "还没有创建任何胶囊" : "还没有收藏任何胶囊"}</T>
            <Button title={tab === "mine" ? "写一枚胶囊" : "去广场"} variant="ghost"
              onPress={() => router.navigate(tab === "mine" ? "/create" : "/")} />
          </View>}
          cardSlot={tab === "mine" ? (item) => <Button title="删除" testID="delete-capsule" variant="danger"
            size="sm" disabled={deleting} onPress={() => setCandidate(item)} /> : undefined}
        /> : null}
        {!slice.error && slice.items.length < slice.total ?
          <Button title={slice.loading ? "加载中…" : "加载更多"} testID="list-next" disabled={slice.loading}
            onPress={() => void fetchList(tab, "more")} /> : null}
        {tab === "mine" ? <T tone="muted" size={fontSize.sm}>胶囊的内容与开启时间封存后不可修改；你可以随时删除自己写的胶囊，无论它是否已经开启。</T> : null}
      </ScrollView>
      {candidate ? <ConfirmDialog title="删除这枚胶囊？" confirm="删除" cancel="再想想" danger
        body={`《${candidate.title}》会被永久删除。持有胶囊码 ${candidate.code} 的人将无法再打开它，它也会从所有收藏过它的人的列表里消失。\n此操作不可恢复。`}
        close={() => setCandidate(null)} onConfirm={() => void remove(candidate)} /> : null}
    </Screen>
  );
}

export default function MeScreen() {
  const owner = useAuth((s) => s.user?.id);
  return <AuthGate>{owner ? <MeHub key={owner} /> : null}</AuthGate>;
}
