import { useState, type ReactNode } from "react";
import { Modal, Pressable, View } from "react-native";
import { Redirect, useIsFocused, usePathname, useRouter, type Href } from "expo-router";
import { useAuth } from "@/stores/auth";
import { space, usePalette } from "@/theme";
import { Button, Card, T } from "./ui";

export function AuthGate({ children }: { children: ReactNode }) {
  const hydrated = useAuth((s) => s.hydrated);
  const user = useAuth((s) => s.user);
  const path = usePathname();
  const focused = useIsFocused();
  if (!hydrated) return null;
  if (user) return <>{children}</>;
  if (!focused) return null;
  return <Redirect href={{ pathname: "/login", params: { redirect: path } }} />;
}

export function loginTarget(path?: string | string[]): Href {
  if (typeof path === "string" && (/^\/c\/[A-Z0-9]{8}$/i.test(path) || ["/", "/open", "/create", "/me", "/settings"].includes(path))) {
    return path as Href;
  }
  return "/me";
}

export function useLoginPrompt() {
  const router = useRouter();
  const [prompt, setPrompt] = useState<{ path: string; title: string } | null>(null);
  function requireLogin(path: string, title: string, proceed?: () => void) {
    if (useAuth.getState().user) proceed?.();
    else setPrompt({ path, title });
  }
  const dialog = prompt && (
    <ConfirmDialog title={prompt.title} confirm="去登录" cancel="再逛逛" close={() => setPrompt(null)}
      onConfirm={() => router.push({ pathname: "/login", params: { redirect: prompt.path } })} />
  );
  return { requireLogin, dialog };
}

export function ConfirmDialog({ title, body, confirm, cancel, danger, close, onConfirm }: {
  title: string; body?: string; confirm: string; cancel: string; danger?: boolean;
  close: () => void; onConfirm: () => void;
}) {
  const pal = usePalette();
  return (
    <Modal transparent visible onRequestClose={close}>
      <View style={{ flex: 1, justifyContent: "center", padding: space[6], backgroundColor: pal.backdrop }}>
        <Pressable style={{ position: "absolute", inset: 0 }} onPress={close} accessible={false} />
        <View testID="confirm-dialog" accessibilityViewIsModal>
          <Card style={{ gap: space[4] }}>
            <T weight="700">{title}</T>
            {body ? <T tone="secondary">{body}</T> : null}
            <View style={{ flexDirection: "row", justifyContent: "flex-end", gap: space[2], flexWrap: "wrap" }}>
              <Button title={cancel} testID="confirm-cancel" variant="ghost" onPress={close} />
              <Button title={confirm} testID="confirm-ok" variant={danger ? "danger" : "primary"} onPress={() => { close(); onConfirm(); }} />
            </View>
          </Card>
        </View>
      </View>
    </Modal>
  );
}
