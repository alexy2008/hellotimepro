import { useCallback, useState } from "react";
import { useFocusEffect } from "expo-router";
import { api } from "@/api/client";
import { useAuth } from "@/stores/auth";
import type { CapsuleListItem } from "@/types";
import { fontSize, space } from "@/theme";
import { Card, Screen, T } from "@/components/ui";
import { ScreenHeader, ThemeToggle } from "@/components/chrome";
import { CapsuleCodeInput } from "@/components/CapsuleCodeInput";
import { CapsuleList } from "@/components/CapsuleList";

export default function OpenScreen() {
  const userId = useAuth((s) => s.user?.id);
  const [recent, setRecent] = useState<{ owner: string; items: CapsuleListItem[] } | null>(null);
  useFocusEffect(useCallback(() => {
    if (!userId) return;
    let active = true;
    void api.myCapsules(1, 3).then((r) => { if (active) setRecent({ owner: userId, items: r.items }); }).catch(() => {});
    return () => { active = false; };
  }, [userId]));

  return (
    <Screen scroll contentStyle={{ gap: space[5] }}>
      <ScreenHeader title="开启胶囊" right={<ThemeToggle />} />
      <Card style={{ gap: space[3] }}>
        <T display size={fontSize.xl}>用胶囊码开启</T>
        <T tone="secondary">输入 8 位字母和数字，查阅你的胶囊。</T>
        <CapsuleCodeInput />
      </Card>
      {recent && recent.owner === userId && recent.items.length > 0 ? <>
        <T display size={fontSize.lg}>我封存过的胶囊</T>
        <CapsuleList items={recent.items} hideFavorite />
      </> : null}
    </Screen>
  );
}
