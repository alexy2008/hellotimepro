import { ApiError, type Envelope } from "@/types";
import { API_BASE } from "./config";

const BASE = API_BASE;

interface RequestOptions extends Omit<RequestInit, "body"> {
  body?: unknown;
  auth?: boolean;
  // 用于内部重试控制，外部不传
  _retry?: boolean;
}

// 这两个回调由 auth store 注册，避免循环依赖
let getSession: () => number = () => 0;
let getAccessToken: () => string | null = () => null;
let getRefreshToken: () => string | null = () => null;
let onTokensRefreshed: (accessToken: string, refreshToken: string) => void =
  () => {};
let onAuthLost: () => void = () => {};

export function configureApi(opts: {
  getSession: () => number;
  getAccessToken: () => string | null;
  getRefreshToken: () => string | null;
  onTokensRefreshed: (a: string, r: string) => void;
  onAuthLost: () => void;
}) {
  getSession = opts.getSession;
  getAccessToken = opts.getAccessToken;
  getRefreshToken = opts.getRefreshToken;
  onTokensRefreshed = opts.onTokensRefreshed;
  onAuthLost = opts.onAuthLost;
}

let refreshing: { token: string; request: Promise<string | null> } | null = null;

async function tryRefresh(): Promise<string | null> {
  const refreshToken = getRefreshToken();
  if (!refreshToken) return null;

  if (refreshing?.token === refreshToken) return refreshing.request;

  const refresh = (async () => {
    try {
      const res = await fetch(`${BASE}/api/v1/auth/refresh`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ refreshToken }),
      });
      const env = (await res.json()) as Envelope<{
        accessToken: string;
        refreshToken: string;
      }>;
      if (getRefreshToken() !== refreshToken) return null;
      if (!res.ok || !env.success || !env.data) {
        onAuthLost();
        return null;
      }
      onTokensRefreshed(env.data.accessToken, env.data.refreshToken);
      return env.data.accessToken;
    } catch {
      return null;
    } finally {
      if (refreshing?.token === refreshToken) refreshing = null;
    }
  })();

  refreshing = { token: refreshToken, request: refresh };
  return refresh;
}

async function accessTokenForRequest(useAuth: boolean): Promise<string | null> {
  if (!useAuth) return null;
  const accessToken = getAccessToken();
  if (accessToken) return accessToken;
  return tryRefresh();
}

function shouldTryRefresh<T>(
  res: Response,
  env: Envelope<T>,
  useAuth: boolean,
  retry: boolean | undefined,
): boolean {
  return (
    res.status === 401 &&
    env.errorCode === "UNAUTHORIZED" &&
    useAuth &&
    !retry &&
    !!getRefreshToken()
  );
}

async function request<T>(path: string, opts: RequestOptions = {}): Promise<T> {
  const headers: Record<string, string> = {
    Accept: "application/json",
    ...((opts.headers as Record<string, string>) ?? {}),
  };
  if (opts.body !== undefined) headers["Content-Type"] = "application/json";

  const useAuth = opts.auth ?? true;
  const session = getSession();
  const accessToken = await accessTokenForRequest(useAuth);
  if (useAuth && session !== getSession()) throw new ApiError("会话已变更", 401, "UNAUTHORIZED");
  if (accessToken) {
    headers["Authorization"] = `Bearer ${accessToken}`;
  }

  const res = await fetch(`${BASE}${path}`, {
    ...opts,
    headers,
    body: opts.body !== undefined ? JSON.stringify(opts.body) : undefined,
  });

  if (useAuth && session !== getSession()) throw new ApiError("会话已变更", 401, "UNAUTHORIZED");

  if (res.status === 204) {
    return undefined as T;
  }

  let env: Envelope<T> | null = null;
  try {
    env = (await res.json()) as Envelope<T>;
  } catch {
    throw new ApiError("响应解析失败", res.status, "INTERNAL_ERROR");
  }

  if (!res.ok || !env.success) {
    // 401 → 自动 refresh + 重放。覆盖 access token 过期、缺失、无效等恢复场景。
    if (shouldTryRefresh(res, env, useAuth, opts._retry)) {
      const current = getAccessToken();
      const newAt = current && current !== accessToken ? current : await tryRefresh();
      if (newAt && session === getSession()) {
        return request<T>(path, { ...opts, _retry: true });
      }
    }
    throw new ApiError(
      env.message ?? "请求失败",
      res.status,
      env.errorCode,
      env.details,
    );
  }

  return env.data as T;
}

// ---------- 端点封装 ----------

import type {
  AuthTokens,
  Avatar,
  CapsuleDetail,
  CapsuleRecommendationList,
  CapsuleSuggestion,
  CapsuleSuggestionRequest,
  CreateCapsuleRequest,
  HealthData,
  LoginRequest,
  PaginatedCapsules,
  PlazaQuery,
  PlazaStats,
  MyStats,
  RegisterRequest,
  UpdateProfileRequest,
  ChangePasswordRequest,
  User,
} from "@/types";

export const api = {
  health: () => request<HealthData>("/api/v1/health", { auth: false }),

  suggestCapsule: (body: CapsuleSuggestionRequest) =>
    request<CapsuleSuggestion>("/api/v1/capsule-suggestion", {
      method: "POST",
      body,
      auth: false,
    }),

  capsuleRecommendations: (params: { count?: number; locale?: string } = {}) => {
    const qs = new URLSearchParams();
    if (params.count) qs.set("count", String(params.count));
    if (params.locale) qs.set("locale", params.locale);
    const q = qs.toString();
    return request<CapsuleRecommendationList>(
      `/api/v1/capsule-recommendations${q ? `?${q}` : ""}`,
      { auth: false },
    );
  },

  avatars: () => request<Avatar[]>("/api/v1/avatars", { auth: false }),

  // ---- 鉴权
  register: (body: RegisterRequest) =>
    request<AuthTokens>("/api/v1/auth/register", {
      method: "POST",
      body,
      auth: false,
    }),
  login: (body: LoginRequest) =>
    request<AuthTokens>("/api/v1/auth/login", {
      method: "POST",
      body,
      auth: false,
    }),
  logout: (refreshToken: string | null) =>
    request<void>("/api/v1/auth/logout", {
      method: "POST",
      body: refreshToken ? { refreshToken } : {},
      auth: false,
    }),

  // ---- 当前用户
  me: () => request<User>("/api/v1/me"),
  updateProfile: (body: UpdateProfileRequest) =>
    request<User>("/api/v1/me", { method: "PATCH", body }),
  changePassword: (body: ChangePasswordRequest) =>
    request<void>("/api/v1/me/password", { method: "POST", body }),

  // ---- 胶囊
  createCapsule: (body: CreateCapsuleRequest) =>
    request<CapsuleDetail>("/api/v1/capsules", { method: "POST", body }),
  capsuleByCode: (code: string, signal?: AbortSignal) =>
    request<CapsuleDetail>(`/api/v1/capsules/${encodeURIComponent(code)}`, {
      auth: true, signal,
    }),

  myStats: () => request<MyStats>("/api/v1/me/stats"),
  plazaStats: (q: string) => request<PlazaStats>(
    `/api/v1/plaza/stats${q ? `?q=${encodeURIComponent(q)}` : ""}`, { auth: false },
  ),

  // ---- 广场
  plaza: (q: PlazaQuery = {}) => {
    const params = new URLSearchParams();
    if (q.sort) params.set("sort", q.sort);
    if (q.filter) params.set("filter", q.filter);
    if (q.q) params.set("q", q.q);
    if (q.page) params.set("page", String(q.page));
    if (q.pageSize) params.set("pageSize", String(q.pageSize));
    const qs = params.toString();
    return request<PaginatedCapsules>(
      `/api/v1/plaza/capsules${qs ? `?${qs}` : ""}`,
      { auth: true },
    );
  },

  // ---- 我创建的
  myCapsules: (page = 1, pageSize = 20) =>
    request<PaginatedCapsules>(
      `/api/v1/me/capsules?page=${page}&pageSize=${pageSize}`,
    ),
  deleteMyCapsule: (id: string) =>
    request<void>(`/api/v1/me/capsules/${encodeURIComponent(id)}`, {
      method: "DELETE",
    }),

  // ---- 收藏
  myFavorites: (page = 1, pageSize = 20) =>
    request<PaginatedCapsules>(
      `/api/v1/me/favorites?page=${page}&pageSize=${pageSize}`,
    ),
  favorite: (capsuleId: string) =>
    request<{ capsuleId: string; favoriteCount: number; favoritedAt: string }>(
      "/api/v1/me/favorites",
      { method: "POST", body: { capsuleId } },
    ),
  unfavorite: (capsuleId: string) =>
    request<void>(`/api/v1/me/favorites/${encodeURIComponent(capsuleId)}`, {
      method: "DELETE",
    }),
};
