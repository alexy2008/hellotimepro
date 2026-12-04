import { useCallback, useEffect, useRef, useState } from "react";
import { Keyboard, ScrollView, Switch, View } from "react-native";
import AsyncStorage from "@react-native-async-storage/async-storage";
import { api } from "@/api/client";
import { useAuth } from "@/stores/auth";
import type { CapsuleDetail, CapsuleRecommendation } from "@/types";
import { clampOpen, openBounds, PRESETS } from "@/utils/openTime";
import { fontSize, space, usePalette } from "@/theme";
import { Alert, Button, Card, Field, Input, Screen, T } from "@/components/ui";
import { ScreenHeader, ThemeToggle } from "@/components/chrome";
import { AuthGate } from "@/components/AuthGate";
import { DateTimeField } from "@/components/DateTimeField";
import { RecommendationStrip } from "@/components/RecommendationStrip";
import { SealReceipt, useReducedMotion } from "@/components/CapsuleMoment";

type Draft = { title: string; content: string; openAt: number; inPlaza: boolean; preset: string | null };
const blank = (): Draft => ({ title: "", content: "", openAt: Date.now() + 3_600_000, inPlaza: true, preset: null });
const storageKey = (id: string) => `hellotime.draft.${id}`;
const trimTo = (text: string, limit: number) => Array.from(text).slice(0, limit).join("");

useAuth.subscribe((state, previous) => {
  const oldId = previous.user?.id;
  if (oldId && oldId !== state.user?.id) void AsyncStorage.removeItem(storageKey(oldId)).catch(() => {});
});

function CreateForm({ owner }: { owner: string }) {
  const pal = usePalette();
  const reduced = useReducedMotion();
  const [draft, setDraft] = useState(blank);
  const current = useRef(draft);
  const [ready, setReady] = useState(false);
  const [receipt, setReceipt] = useState<CapsuleDetail | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [note, setNote] = useState("");
  const [aiBusy, setAiBusy] = useState(false);
  const [recos, setRecos] = useState<CapsuleRecommendation[]>([]);
  const [recoBusy, setRecoBusy] = useState(false);
  const [recoError, setRecoError] = useState(false);
  const submitLock = useRef(false);
  const aiRun = useRef(0);
  const recoRun = useRef(0);
  const alive = useRef(true);

  useEffect(() => {
    alive.current = true;
    void AsyncStorage.getItem(storageKey(owner)).then((raw) => {
      if (!raw || !alive.current) return;
      const saved = JSON.parse(raw) as Draft;
      const next = { ...saved, openAt: Number.isFinite(saved.openAt) ? clampOpen(saved.openAt) : blank().openAt };
      current.current = next;
      setDraft(next);
    }).catch(() => {}).finally(() => { if (alive.current) setReady(true); });
    return () => { alive.current = false; aiRun.current++; recoRun.current++; };
  }, [owner]);

  const isOwner = () => alive.current && useAuth.getState().user?.id === owner;

  function patch(update: Partial<Draft>) {
    if (!isOwner()) return;
    const next = { ...current.current, ...update };
    current.current = next;
    setDraft(next);
    void AsyncStorage.setItem(storageKey(owner), JSON.stringify(next)).catch(() => {});
  }

  function stopAI() {
    aiRun.current++;
    setAiBusy(false);
  }

  function edit(update: Partial<Draft>) {
    stopAI();
    setError("");
    setNote("");
    patch(update);
  }

  const loadRecos = useCallback(async () => {
    const request = ++recoRun.current;
    setRecoBusy(true);
    setRecoError(false);
    try {
      const result = await api.capsuleRecommendations({ count: 4 });
      if (request === recoRun.current) setRecos(result.items);
    } catch {
      if (request === recoRun.current) setRecoError(true);
    } finally {
      if (request === recoRun.current) setRecoBusy(false);
    }
  }, []);

  useEffect(() => { void loadRecos(); }, [loadRecos]);

  async function writeAI(recommendation?: string) {
    const request = ++aiRun.current;
    const title = (recommendation ?? current.current.title).trim();
    if (recommendation) patch({ title });
    setError("");
    setNote("");
    setAiBusy(true);
    const active = () => request === aiRun.current && isOwner();

    async function type(field: "title" | "content", text: string) {
      const chars = Array.from(text);
      if (!reduced) {
        const step = field === "title" ? 2 : Math.max(5, Math.ceil(chars.length / 80));
        for (let i = step; i < chars.length && active(); i += step) {
          patch({ [field]: chars.slice(0, i).join("") });
          await new Promise((resolve) => setTimeout(resolve, 16));
        }
      }
      if (active()) patch({ [field]: text });
    }

    try {
      const suggestion = await api.suggestCapsule({ title: title || undefined });
      if (!active()) return;
      if (!title && suggestion.title) await type("title", trimTo(suggestion.title, 60));
      if (!active()) return;
      const time = Date.parse(suggestion.openAt);
      if (Number.isFinite(time)) patch({ openAt: clampOpen(time), preset: null });
      await type("content", trimTo(suggestion.content, 5000));
      if (active()) setNote(`已为你代笔 · 建议 ${suggestion.openInDays} 天后开启 · ${suggestion.generatedBy === "local-template" ? "本地模板" : suggestion.generatedBy}`);
    } catch {
      if (active()) setError("AI 暂时没有回应，请稍后再试");
    } finally {
      if (active()) setAiBusy(false);
    }
  }

  async function submit() {
    if (submitLock.current) return;
    stopAI();
    const snapshot = current.current;
    const { min, max } = openBounds();
    if (!snapshot.title.trim()) return setError("先给这枚胶囊起个标题");
    if (!snapshot.content.trim()) return setError("还没写内容呢，写点什么吧");
    if (snapshot.openAt < min) return setError("开启时间至少要在 1 分钟之后");
    if (snapshot.openAt > max) return setError("开启时间不能超过 10 年");

    submitLock.current = true;
    Keyboard.dismiss();
    setError("");
    setBusy(true);
    try {
      const capsule = await api.createCapsule({ title: snapshot.title.trim(), content: snapshot.content,
        openAt: new Date(snapshot.openAt).toISOString(), inPlaza: snapshot.inPlaza });
      if (!isOwner()) return;
      if (current.current === snapshot) patch(blank());
      setReceipt(capsule);
    } catch (e) {
      if (isOwner()) setError(e instanceof Error ? e.message : "封存失败，请稍后再试");
    } finally {
      submitLock.current = false;
      if (isOwner()) setBusy(false);
    }
  }

  return (
    <Screen>
      <ScreenHeader title="写一枚胶囊" right={<ThemeToggle />} />
      <ScrollView key={receipt ? "receipt" : "draft"} keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag" automaticallyAdjustKeyboardInsets
        contentContainerStyle={{ padding: space[4], paddingBottom: space[8], gap: space[4] }}>
        {receipt ? <SealReceipt capsule={receipt} onAgain={() => { setReceipt(null); setNote(""); }} /> : !ready
          ? <T tone="muted">正在恢复草稿…</T> : <>
          <Card style={{ gap: space[3] }}>
            <RecommendationStrip recos={recos} busy={recoBusy} disabled={aiBusy || busy}
              onPick={(reco) => void writeAI(reco.title)} onRefresh={() => void loadRecos()} />
            {recoError ? <T tone="muted">推荐加载失败，可以点击「换一批」重试。</T> : null}
            <Field label="标题">
              <Input testID="create-title" value={draft.title} onChangeText={(title) => edit({ title: trimTo(title, 60) })} />
            </Field>
            <Field label="正文" hint={`${Array.from(draft.content).length} / 5000`}>
              <Input testID="create-content" value={draft.content} multiline style={{ minHeight: 140 }}
                onChangeText={(content) => edit({ content: trimTo(content, 5000) })} />
            </Field>
            <Button title={aiBusy ? "正在代笔…" : "AI 代笔"} variant="ghost" testID="create-ai"
              disabled={busy || aiBusy} onPress={() => void writeAI()} />
            {note ? <Alert variant="success">{note}</Alert> : null}
          </Card>
          <Card style={{ gap: space[3] }}>
            <T display size={fontSize.lg}>何时开启？</T>
            <DateTimeField value={draft.openAt} onChange={(openAt) => edit({ openAt, preset: null })} />
            <View style={{ flexDirection: "row", flexWrap: "wrap", gap: space[2] }}>
              {PRESETS.map((preset) => <Button key={preset.key} size="sm" title={preset.label}
                testID={`openat-preset-${preset.key}`} variant={preset.key === draft.preset ? "primary" : "ghost"}
                onPress={() => edit({ openAt: clampOpen(preset.at()), preset: preset.key })} />)}
            </View>
            <View style={{ flexDirection: "row", alignItems: "center", justifyContent: "space-between" }}>
              <T>公开到广场</T>
              <Switch testID="create-inplaza" accessibilityLabel="公开到广场" value={draft.inPlaza}
                trackColor={{ true: pal.accent.primary }} onValueChange={(inPlaza) => patch({ inPlaza })} />
            </View>
          </Card>
          {error ? <Alert variant="danger">{error}</Alert> : null}
          <T tone="secondary" size={fontSize.sm}>封存后，内容和开启时间都不能再修改；可以在「我创建的」里删除。</T>
          <Button testID="create-submit" title={busy ? "封存中…" : "封存胶囊"} size="lg" disabled={busy} onPress={() => void submit()} />
        </>}
      </ScrollView>
    </Screen>
  );
}

export default function CreateScreen() {
  const owner = useAuth((s) => s.user?.id);
  return <AuthGate>{owner ? <CreateForm key={owner} owner={owner} /> : null}</AuthGate>;
}
