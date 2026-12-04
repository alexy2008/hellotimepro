import { useCallback, useRef, useState } from "react";
import { Keyboard, StyleSheet, TextInput, View } from "react-native";
import { useFocusEffect, useRouter } from "expo-router";
import * as Clipboard from "expo-clipboard";
import { rememberCheckedCapsule } from "@/api/capsuleHandoff";
import { useAuth } from "@/stores/auth";
import { api } from "@/api/client";
import { ApiError } from "@/types";
import { cleanCode, CODE_LENGTH, normalizeCodeInput } from "@/utils/code";
import { fonts, space, usePalette } from "@/theme";
import { Alert, Button, T } from "./ui";

export const CODE_MISSING = "没有找到这枚胶囊，请核对胶囊码——留意 O 与 0、I 与 1";

export function CapsuleCodeInput() {
  const pal = usePalette();
  const router = useRouter();
  const request = useRef<AbortController | null>(null);
  const [code, setCode] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const current = useRef("");
  const focused = useRef(false);
  useFocusEffect(useCallback(() => {
    focused.current = true;
    setBusy(false);
    return () => { focused.current = false; request.current?.abort(); request.current = null; };
  }, []));

  async function open(value: string) {
    if (request.current || value.length !== CODE_LENGTH) return;
    const session = useAuth.getState().session;
    const controller = new AbortController();
    request.current = controller;
    setError("");
    setBusy(true);
    try {
      const cap = await api.capsuleByCode(value, controller.signal);
      if (controller.signal.aborted || useAuth.getState().session !== session) return;
      rememberCheckedCapsule(cap, session);
      current.current = "";
      setCode("");
      Keyboard.dismiss();
      router.push(`/c/${cap.code}`);
    } catch (e) {
      if (!controller.signal.aborted) setError(e instanceof ApiError && e.status === 404 ? CODE_MISSING : "查询失败，请稍后再试");
    } finally {
      if (request.current === controller) {
        request.current = null;
        setBusy(false);
      }
    }
  }

  function change(raw: string) {
    const next = normalizeCodeInput(raw, current.current);
    if (current.current === next) return;
    current.current = next;
    request.current?.abort();
    request.current = null;
    setBusy(false);
    setError("");
    setCode(next);
    if (next.length === CODE_LENGTH) void open(next);
  }

  async function paste() {
    const before = current.current;
    try {
      const pasted = await Clipboard.getStringAsync();
      if (!focused.current || before !== current.current) return;
      if (cleanCode(pasted).length !== CODE_LENGTH) setError("胶囊码是 8 位大写字母与数字");
      else if (cleanCode(pasted) === before) void open(before);
      else change(pasted);
    } catch {
      if (focused.current) setError("读取剪贴板失败");
    }
  }

  return (
    <View style={{ gap: space[3] }}>
      <View>
        <View pointerEvents="none" style={{ flexDirection: "row", gap: space[2] }}>
          {[0, 4].map((offset) => (
            <View key={offset} style={{ flex: 1, flexDirection: "row", gap: space[1] }}>
              {[0, 1, 2, 3].map((index) => {
                const i = offset + index;
                return <View key={i} testID={`code-cell-${i}`} style={{ flex: 1, minHeight: 42, alignItems: "center", justifyContent: "center",
                  borderWidth: 1, borderRadius: pal.radius.sm, borderColor: code[i] ? pal.accent.primary : pal.border.default,
                  backgroundColor: pal.surface[3] }}>
                  <T mono weight="600">{code[i] ?? "·"}</T>
                </View>;
              })}
            </View>
          ))}
        </View>
        <TextInput testID="code-input" accessibilityLabel="八位胶囊码"
          style={[StyleSheet.absoluteFill, { color: "transparent", fontFamily: fonts.mono }]}
          selectionColor={pal.accent.primary} caretHidden autoCapitalize="characters" autoCorrect={false} value={code}
          onChangeText={change} onSubmitEditing={() => void open(code)} returnKeyType="go" />
      </View>
      <View style={{ flexDirection: "row", flexWrap: "wrap", gap: space[2] }}>
        <Button title={busy ? "查询中…" : "开启"} disabled={busy || code.length !== CODE_LENGTH} testID="open-submit" onPress={() => void open(code)} />
        <Button title="粘贴胶囊码" variant="ghost" onPress={() => void paste()} />
      </View>
      {error ? <Alert variant="danger">{error}</Alert> : null}
    </View>
  );
}
