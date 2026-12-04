// 凭码胶囊详情：移植自 CapsuleByCodePage + CapsuleDetail（匿名可访问）。
// 实时倒计时卡 + 到期自动开启轮询 + 复制码 / 分享 / 收藏。

import { useCallback, useEffect, useRef, useState } from "react";
import { AppState, Pressable, View } from "react-native";
import Svg, { Path } from "react-native-svg";
import { useFocusEffect, useLocalSearchParams, useRouter } from "expo-router";
import { useAuth } from "@/stores/auth";
import { CapsuleCeremony, CopyCapsule } from "@/components/CapsuleMoment";
import { CapsuleArtwork, WaitingProgress } from "@/components/CapsuleArtwork";
import { CapsuleCountdown } from "@/components/CapsuleCountdown";
import { CODE_MISSING } from "@/components/CapsuleCodeInput";
import { ThemeToggle } from "@/components/chrome";
import { takeCheckedCapsule } from "@/api/capsuleHandoff";
import { api } from "@/api/client";
import { ApiError, type CapsuleDetail } from "@/types";
import { countdownTo, fmtDateTime } from "@/utils/format";
import { fontSize, space, usePalette } from "@/theme";
import { Alert, Badge, Button, Card, Screen, T } from "@/components/ui";
import { Avatar } from "@/components/media";
import { FavoriteButton } from "@/components/FavoriteButton";

export default function CapsuleDetailScreen() {
  const pal = usePalette();
  const router = useRouter();
  const { code = "" } = useLocalSearchParams<{ code: string }>();

  const session = useAuth((s) => s.session);
  const [result, setResult] = useState<{ code: string; session: number; capsule: CapsuleDetail; revealing: boolean } | null>(null);
  const [status, setStatus] = useState<"loading" | "ok" | "missing" | "error">("loading");
  const [now, setNow] = useState(Date.now);
  const [retry, setRetry] = useState(0);
  const current = result?.code === code && result.session === session ? result : null;
  const cap = current?.capsule ?? null;
  const opened = cap?.isOpened === true;
  const cd = cap ? countdownTo(cap.openAt, now) : null;
  const active = useRef<AbortController | null>(null);

  useFocusEffect(useCallback(() => {
    let timer: ReturnType<typeof setTimeout> | undefined;
    let attempts = 0;

    function stop() {
      active.current?.abort();
      active.current = null;
      clearTimeout(timer);
    }

    async function load(initial = false) {
      stop();
      const request = new AbortController();
      active.current = request;
      if (initial) setStatus("loading");
      try {
        const handoff = initial ? takeCheckedCapsule(code, useAuth.getState().session) : null;
        const capsule = handoff ?? await api.capsuleByCode(code.toUpperCase(), request.signal);
        if (request.signal.aborted) return;
        const now = Date.now();
        setNow(now);
        setResult((previous) => ({
          code, session, capsule,
          revealing: capsule.isOpened && previous?.code === code && previous.session === session
            && previous.capsule.id === capsule.id && (previous.revealing || !previous.capsule.isOpened),
        }));
        setStatus("ok");
        if (!capsule.isOpened) {
          const delay = Date.parse(capsule.openAt) - now;
          attempts = delay > 0 ? 0 : attempts + 1;
          timer = setTimeout(() => void load(), delay > 0 ? Math.min(delay + 200, 86_400_000) : Math.min(1000 * attempts, 5000));
        }
      } catch (e) {
        if (request.signal.aborted) return;
        setResult(null);
        setStatus(e instanceof ApiError && e.status === 404 ? "missing" : "error");
      }
    }

    void load(true);
    const subscription = AppState.addEventListener("change", (state) => {
      if (state === "active") void load();
      else stop();
    });
    const clock = setInterval(() => setNow(Date.now()), 1000);
    return () => { stop(); clearInterval(clock); subscription.remove(); };
  }, [code, session, retry]));

  return (
    <Screen scroll contentStyle={{ gap: space[5] }}>
      <View style={{ flexDirection: "row", alignItems: "center", justifyContent: "space-between" }}>
        <Pressable onPress={() => (router.canGoBack() ? router.back() : router.replace("/"))} hitSlop={8}>
          <T tone="signal">‹ 返回</T>
        </Pressable>
        <ThemeToggle />
      </View>

      {status === "loading" ? (
        <View style={{ alignItems: "center", paddingVertical: space[16] }}>
          <T tone="muted">加载中…</T>
        </View>
      ) : cap && current?.revealing ? (
        <CapsuleCeremony code={cap.code} opening onFinish={() => setResult((previous) =>
          previous?.code === code && previous.session === session && previous.capsule.id === cap.id
            ? { ...previous, revealing: false } : previous)} />
      ) : cap ? (
        <View testID="capsule-detail" style={{ gap: space[5] }}>
          <View style={{ flexDirection: "row", alignItems: "center", gap: space[2], flexWrap: "wrap" }}>
            <Badge label={opened ? "已开启" : "未开启"} kind={opened ? "opened" : "sealed"} />
            {cap.inPlaza ? <Badge label="广场公开" kind="plaza" /> : null}
            <T tone="signal" mono size={fontSize.sm}>
              {cap.code}
            </T>
          </View>

          <T display weight="700" size={fontSize["3xl"]}>
            {cap.title}
          </T>

          {opened && cap.content !== null ? (
            <View testID="detail-content">
              <Card style={{ gap: space[3] }}>
                {pal.skin === "amber" ? <View pointerEvents="none" style={{ height: 5, overflow: "hidden" }}>
                  <Svg width="100%" height={5} viewBox="0 0 308 5" preserveAspectRatio="none">
                    {Array.from({ length: 24 }, (_, i) => <Path key={i} d={`M${i * 14 - 7} 5l8 -5`}
                      stroke={pal.accent.primary} strokeOpacity={0.64} strokeWidth={2} />)}
                  </Svg>
                </View> : null}
                <View style={{ alignItems: "center" }}><CapsuleArtwork width={150} code={cap.code} opened /></View>
                <View style={{ flexDirection: "row", alignItems: "center", justifyContent: "space-between" }}>
                  <T tone="muted" size={fontSize.sm}>开启于 {fmtDateTime(cap.openAt)}</T>
                  {pal.skin === "paper" ? <View style={{ borderColor: pal.capsule.opened.accent, borderWidth: 1,
                    borderRadius: pal.radius.sm, padding: space[2], transform: [{ rotate: "-8deg" }] }}>
                    <T display style={{ color: pal.capsule.opened.accent }}>启</T>
                  </View> : null}
                </View>
                <View style={{ height: 1, backgroundColor: pal.border.subtle }} />
                <T display={pal.skin === "paper"} size={fontSize.base} style={{ lineHeight: fontSize.base * 1.7 }}>
                  {cap.content}
                </T>
              </Card>
            </View>
          ) : (
            <Card style={{ alignItems: "center", gap: space[4], paddingVertical: space[5] }}>
              <CapsuleArtwork width={218} code={cap.code} />
              <T tone="secondary" size={fontSize.sm} center>
                还没到开启的时候
              </T>
              {cd ? <CapsuleCountdown countdown={cd} /> : null}
              <WaitingProgress createdAt={cap.createdAt} openAt={cap.openAt} now={now} />
              <T tone="secondary" size={fontSize.sm} center>
                {cd?.expired ? "时间到了，胶囊正在开启…" : `开启于 ${fmtDateTime(cap.openAt)}`}
              </T>
            </Card>
          )}

          <View style={{ flexDirection: "row", alignItems: "center", gap: space[2] }}>
            <T tone="secondary" size={fontSize.sm}>
              来自
            </T>
            <Avatar avatarId={cap.creator.avatarId} size={28} />
            <T weight="600" size={fontSize.sm}>
              {cap.creator.nickname}
            </T>
          </View>

          <View style={{ flexDirection: "row", gap: space[2], flexWrap: "wrap" }}>
            <CopyCapsule key={cap.code} code={cap.code} />
            <FavoriteButton
              capsule={cap}
              size="md"
              onChange={(fav, count) => setResult((current) => current?.capsule.id === cap.id ? { ...current, capsule: { ...current.capsule, favoritedByMe: fav, favoriteCount: count } } : current)}
            />
          </View>

          {!opened ? (
            <Alert variant="info">未开启的胶囊仅显示标题与倒计时，内容将在开启后公开。</Alert>
          ) : cap.inPlaza ? (
            <Alert variant="success">这条胶囊已在广场公开，任何人都可以通过广场或 8 位码访问。</Alert>
          ) : null}
        </View>
      ) : (
        <View style={{ gap: space[4], paddingVertical: space[12] }}>
          <Alert variant="danger">{status === "missing" ? `${CODE_MISSING}。它也可能已经被作者删除了。` : "读取胶囊失败，请稍后再试"}</Alert>
          {status === "error" ? <Button title="重试" testID="detail-retry" onPress={() => setRetry((x) => x + 1)} /> : null}
          <Button title="返回输入码" variant="ghost" onPress={() => router.replace("/open")} />
        </View>
      )}
    </Screen>
  );
}
