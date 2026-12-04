// 收藏按钮：移植自 frontends/react-ts/src/components/FavoriteButton.tsx。
// 差异：window.confirm → RN Alert.alert；导航用 expo-router。

import { useEffect, useRef, useState } from "react";
import { Alert, Pressable, Text } from "react-native";
import { usePathname } from "expo-router";
import { useAuth } from "@/stores/auth";
import { useCapsule } from "@/stores/capsule";
import { useLoginPrompt } from "./AuthGate";
import { api } from "@/api/client";
import type { CapsuleDetail, CapsuleListItem } from "@/types";
import { fonts, fontSize, space, usePalette } from "@/theme";

interface Props {
  capsule: Pick<CapsuleListItem | CapsuleDetail, "id" | "favoritedByMe" | "favoriteCount">;
  size?: "sm" | "md";
  onChange?: (favorited: boolean, count: number) => void;
}

export function FavoriteButton({ capsule, size = "sm", onChange }: Props) {
  const pal = usePalette();
  const user = useAuth((s) => s.user);
  const pathname = usePathname();
  const { requireLogin, dialog } = useLoginPrompt();
  const update = useCapsule((s) => s.favoriteChanged);
  const pending = useRef(false);

  const [active, setActive] = useState(capsule.favoritedByMe);
  const [count, setCount] = useState(capsule.favoriteCount);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    setActive(capsule.favoritedByMe);
    setCount(capsule.favoriteCount);
  }, [capsule.id, capsule.favoritedByMe, capsule.favoriteCount]);

  async function toggle() {
    if (!user) {
      requireLogin(pathname, "登录后才能收藏");
      return;
    }
    if (pending.current) return;
    pending.current = true;
    const owner = user.id;
    setBusy(true);
    try {
      if (active) {
        await api.unfavorite(capsule.id);
        if (useAuth.getState().user?.id !== owner) return;
        const next = Math.max(0, count - 1);
        setActive(false);
        setCount(next);
        update(capsule.id, false, next);
        onChange?.(false, next);
      } else {
        const r = await api.favorite(capsule.id);
        if (useAuth.getState().user?.id !== owner) return;
        setActive(true);
        setCount(r.favoriteCount);
        update(capsule.id, true, r.favoriteCount);
        onChange?.(true, r.favoriteCount);
      }
    } catch (e) {
      if (useAuth.getState().user?.id === owner) Alert.alert("收藏没有成功，请稍后再试");
    } finally {
      pending.current = false;
      setBusy(false);
    }
  }

  const heart = active ? "♥" : "♡";
  const heartColor = active ? pal.favorite.active : pal.favorite.inactive;

  if (size === "md") {
    return (
      <><Pressable
        testID="favorite-button"
        accessibilityRole="button"
        accessibilityLabel={active ? "取消收藏" : "收藏"}
        accessibilityState={{ selected: active }}
        onPress={toggle}
        disabled={busy}
        style={{
          flexDirection: "row",
          alignItems: "center",
          gap: space[2],
          paddingHorizontal: space[3],
          height: 44,
          borderRadius: pal.radius.md,
          borderWidth: 1,
          borderColor: active ? pal.accent.primary : pal.border.default,
          backgroundColor: pal.surface[2],
          opacity: busy ? 0.6 : 1,
        }}
      >
        <Text style={{ color: heartColor, fontSize: fontSize.lg }}>{heart}</Text>
        <Text style={{ color: pal.text.primary, fontFamily: fonts.sansSemibold, fontSize: fontSize.sm }}>
          收藏 · {count}
        </Text>
      </Pressable>{dialog}</>
    );
  }

  return (
    <><Pressable
      testID="favorite-button"
      accessibilityRole="button"
      accessibilityLabel={active ? "取消收藏" : "收藏"}
      accessibilityState={{ selected: active }}
      onPress={toggle}
      disabled={busy}
      style={{
        flexDirection: "row",
        alignItems: "center",
        gap: space[1],
        opacity: busy ? 0.6 : 1,
      }}
      hitSlop={8}
    >
      <Text style={{ color: heartColor, fontSize: fontSize.base }}>{heart}</Text>
      <Text style={{ color: pal.text.muted, fontSize: fontSize.sm, fontFamily: fonts.sans }}>{count}</Text>
    </Pressable>{dialog}</>
  );
}
