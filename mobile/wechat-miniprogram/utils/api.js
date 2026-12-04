const { API_BASE } = require("../config");

const BASE = API_BASE;

// ApiError：把响应包装失败映射成异常，便于上层 try/catch
class ApiError extends Error {
  constructor(message, status, errorCode, details) {
    super(message);
    this.name = "ApiError";
    this.status = status;
    this.errorCode = errorCode;
    this.details = details;
  }
}

// wx.request → Promise（statusCode / data 直出）
function wxRequest({ url, method, header, data, timeout = 15000 }) {
  return new Promise((resolve, reject) => {
    wx.request({
      url,
      method: method || "GET",
      header,
      data,
      timeout,
      // 让后端总走 JSON 分支；空 body 时不设 content-type
      dataType: "json",
      responseType: "text",
      success: resolve,
      fail: () => reject(new ApiError("网络连接失败，请重试", 0, "NETWORK_ERROR")),
    });
  });
}

// 这些回调由 auth store 注册，避免循环依赖
let auth = { current: () => ({}), rotate() {}, lost() {} };
function configureApi(options) { auth = options; }

let refreshing;
function refresh(session) {
  const { epoch, refreshToken } = session;
  if (!refreshToken || epoch !== auth.current().epoch) return Promise.resolve(null);
  if (refreshing && refreshing.epoch === epoch) return refreshing.task;
  const task = wxRequest({
    url: `${BASE}/api/v1/auth/refresh`, method: "POST",
    header: { "Content-Type": "application/json" }, data: { refreshToken },
  }).then(({ statusCode, data }) => {
    if (epoch !== auth.current().epoch) return null;
    if (statusCode === 401) auth.lost();
    if (!data || !data.success) return null;
    auth.rotate(data.data);
    return data.data.accessToken;
  }).finally(() => {
    if (refreshing && refreshing.task === task) refreshing = null;
  });
  refreshing = { epoch, task };
  return task;
}

function assertSession(epoch) {
  if (epoch !== auth.current().epoch) throw new ApiError("会话已变化", 401, "SESSION_CHANGED");
}

async function request(path, opts = {}) {
  const session = auth.current();
  const authenticated = opts.auth !== false;
  const header = { Accept: "application/json" };
  if (opts.body !== undefined) header["Content-Type"] = "application/json";
  const send = (token) => {
    if (token) header.Authorization = `Bearer ${token}`;
    return wxRequest({ url: `${BASE}${path}`, method: opts.method, header, data: opts.body, timeout: opts.timeout });
  };
  let token = authenticated ? session.accessToken || await refresh(session) : null;
  if (authenticated) assertSession(session.epoch);
  let res = await send(token);
  if (authenticated) assertSession(session.epoch);
  if (authenticated && res.statusCode === 401 && res.data && res.data.errorCode === "UNAUTHORIZED" && token) {
    const current = auth.current();
    token = current.accessToken !== token ? current.accessToken : await refresh(current);
    assertSession(session.epoch);
    if (token) res = await send(token);
    assertSession(session.epoch);
  }
  if (res.statusCode === 204) return undefined;
  const env = res.data;
  if (!env || typeof env !== "object") throw new ApiError("响应解析失败", res.statusCode, "INTERNAL_ERROR");
  if (res.statusCode < 200 || res.statusCode >= 300 || !env.success) {
    throw new ApiError(env.message || "请求失败", res.statusCode, env.errorCode, env.details);
  }
  return env.data;
}

// URLSearchParams 在小程序无内置，手搓一个 query 拼接。
function qs(params) {
  const parts = [];
  for (const [k, v] of Object.entries(params)) {
    if (v === undefined || v === null || v === "") continue;
    parts.push(`${encodeURIComponent(k)}=${encodeURIComponent(String(v))}`);
  }
  return parts.length ? `?${parts.join("&")}` : "";
}

// ---------- 端点封装（对齐 react-native/src/api/client.ts） ----------
const api = {
  health: () => request("/api/v1/health", { auth: false }),

  suggestCapsule: (body) =>
    request("/api/v1/capsule-suggestion", { method: "POST", body, auth: false, timeout: 60000 }),

  capsuleRecommendations: (params = {}) =>
    request(
      `/api/v1/capsule-recommendations${qs({
        count: params.count,
        locale: params.locale,
      })}`,
      { auth: false, timeout: 60000 },
    ),

  avatars: () => request("/api/v1/avatars", { auth: false }),

  // ---- 鉴权
  register: (body) =>
    request("/api/v1/auth/register", { method: "POST", body, auth: false }),
  login: (body) =>
    request("/api/v1/auth/login", { method: "POST", body, auth: false }),
  logout: (refreshToken) =>
    request("/api/v1/auth/logout", {
      method: "POST",
      body: refreshToken ? { refreshToken } : {},
      auth: false,
    }),

  // ---- 当前用户
  me: () => request("/api/v1/me"),
  meStats: () => request("/api/v1/me/stats"),
  updateProfile: (body) => request("/api/v1/me", { method: "PATCH", body }),
  changePassword: (body) =>
    request("/api/v1/me/password", { method: "POST", body }),

  // ---- 胶囊
  createCapsule: (body) =>
    request("/api/v1/capsules", { method: "POST", body }),
  capsuleByCode: (code) =>
    request(`/api/v1/capsules/${encodeURIComponent(code)}`, { auth: true }),

  // ---- 广场
  plazaStats: (q) => request(`/api/v1/plaza/stats${qs({ q })}`, { auth: false }),
  plaza: (q = {}) =>
    request(
      `/api/v1/plaza/capsules${qs({
        sort: q.sort,
        filter: q.filter,
        q: q.q,
        page: q.page,
        pageSize: q.pageSize,
      })}`,
      { auth: true },
    ),

  // ---- 我创建的
  myCapsules: (page = 1, pageSize = 20) =>
    request(`/api/v1/me/capsules?page=${page}&pageSize=${pageSize}`),
  deleteMyCapsule: (id) =>
    request(`/api/v1/me/capsules/${encodeURIComponent(id)}`, {
      method: "DELETE",
    }),

  // ---- 收藏
  myFavorites: (page = 1, pageSize = 20) =>
    request(`/api/v1/me/favorites?page=${page}&pageSize=${pageSize}`),
  favorite: (capsuleId) =>
    request("/api/v1/me/favorites", { method: "POST", body: { capsuleId } }),
  unfavorite: (capsuleId) =>
    request(`/api/v1/me/favorites/${encodeURIComponent(capsuleId)}`, {
      method: "DELETE",
    }),
};

module.exports = { api, ApiError, configureApi };
