// ============================================================
// 鉴权状态：access token 在内存 + refresh token + user 持久化到 AsyncStorage
// 移植自 frontends/react-ts/src/stores/auth.ts。
// 差异：localStorage（同步）→ AsyncStorage（异步），故 hydrate 改为 async；
//       启动时需 await hydrate 完成再渲染门禁，避免闪登出。
// 与 api/client 通过 configureApi 解耦（避免循环依赖）。
// ============================================================

import { create } from "zustand";
import AsyncStorage from "@react-native-async-storage/async-storage";
import { api, configureApi } from "@/api/client";
import type { User, AuthTokens } from "@/types";

interface AuthState {
  user: User | null;
  accessToken: string | null;
  refreshToken: string | null;
  hydrated: boolean;
  session: number;
  hydrate: () => Promise<void>;
  setTokens: (t: AuthTokens) => void;
  patchTokens: (accessToken: string, refreshToken: string) => void;
  logout: (callServer?: boolean) => Promise<void>;
  refreshMe: () => Promise<void>;
}

const STORAGE_KEY = "hellotime.auth";

interface PersistShape {
  user: User | null;
  refreshToken: string | null;
}

let storage = Promise.resolve();
let loadingUser: { session: number; request: Promise<void> } | null = null;

function persist(s: PersistShape | null) {
  storage = storage.then(() => s
    ? AsyncStorage.setItem(STORAGE_KEY, JSON.stringify(s))
    : AsyncStorage.removeItem(STORAGE_KEY)).catch(() => {});
}

export const useAuth = create<AuthState>()((set, get) => ({
  user: null,
  accessToken: null,
  refreshToken: null,
  hydrated: false,
  session: 0,

  hydrate: async () => {
    try {
      const raw = await AsyncStorage.getItem(STORAGE_KEY);
      if (raw) {
        const persisted = JSON.parse(raw) as PersistShape;
        set({
          user: persisted.user,
          refreshToken: persisted.refreshToken,
          hydrated: true,
        });
      } else {
        set({ hydrated: true });
      }
    } catch {
      set({ hydrated: true });
    }
  },

  setTokens: (t) => {
    set({
      session: get().session + 1,
      user: t.user,
      accessToken: t.accessToken,
      refreshToken: t.refreshToken,
    });
    persist({ user: t.user, refreshToken: t.refreshToken });
  },

  patchTokens: (accessToken, refreshToken) => {
    set({ accessToken, refreshToken });
    const u = get().user;
    persist({ user: u, refreshToken });
  },

  logout: async (callServer = true) => {
    const rt = get().refreshToken;
    set({ session: get().session + 1, user: null, accessToken: null, refreshToken: null });
    persist(null);

    if (callServer && rt) {
      try {
        await api.logout(rt);
      } catch {
        /* 静默：登出失败不阻塞前端清理 */
      }
    }
  },

  refreshMe: () => {
    const session = get().session;
    if (loadingUser?.session === session) return loadingUser.request;
    const request = api.me().then((me) => {
      if (get().session !== session) return;
      set({ user: me });
      persist({ user: me, refreshToken: get().refreshToken });
    }).catch(() => {}).finally(() => {
      if (loadingUser?.session === session) loadingUser = null;
    });
    loadingUser = { session, request };
    return request;
  },
}));

// 把 store 注入到 api client（一次性配置）
configureApi({
  getSession: () => useAuth.getState().session,
  getAccessToken: () => useAuth.getState().accessToken,
  getRefreshToken: () => useAuth.getState().refreshToken,
  onTokensRefreshed: (a, r) => useAuth.getState().patchTokens(a, r),
  onAuthLost: () => { void useAuth.getState().logout(false); },
});
