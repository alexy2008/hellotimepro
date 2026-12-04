const { test, beforeEach } = require("node:test");
const assert = require("node:assert/strict");

const storage = new Map();
const actions = [];
let transport;
global.wx = {
  getStorageSync: (key) => storage.get(key),
  setStorageSync: (key, value) => storage.set(key, value),
  removeStorageSync: (key) => storage.delete(key),
  setBackgroundColor() {},
  setNavigationBarColor() {},
  hideKeyboard() {},
  showModal: (options) => actions.push(["modal", options]),
  navigateTo: (options) => actions.push(["navigate", options.url]),
  switchTab: (options) => actions.push(["tab", options.url]),
  request: (...args) => transport(...args),
};
global.getCurrentPages = () => [];
const { api } = require("../utils/api");
const { useAuth } = require("../stores/auth");
const { useTheme } = require("../stores/theme");
const { usePlaza } = require("../stores/plaza");
const { useCapsule } = require("../stores/capsule");
const { addCalendarYears, validNickname, validPassword, timeRange, localTimestamp } = require("../utils/rules");
const { openCreate } = require("../utils/navigation");
const { receive } = require("../utils/handoff");
const { isoToLocalInput } = require("../utils/format");
const flush = () => new Promise((resolve) => setImmediate(resolve));

function register(file, kind) {
  let definition;
  global[kind] = (value) => { definition = value; };
  const path = require.resolve(file);
  delete require.cache[path];
  require(path);
  return definition;
}
function mount(file, query = {}) {
  const options = register(file, "Page");
  const page = {
    ...options, data: structuredClone(options.data),
    setData(patch) { Object.assign(this.data, patch); },
  };
  page.onLoad(query);
  page.onShow();
  return page;
}
function codeInput() {
  const options = register("../components/code-input/index", "Component");
  return {
    ...options.methods,
    data: structuredClone(options.data),
    setData(patch) { Object.assign(this.data, patch); },
  };
}

function success(request, data, statusCode = 200) {
  request.success({ statusCode, data: { success: true, data } });
}
function fail(request, statusCode, errorCode) {
  request.success({ statusCode, data: { success: false, errorCode, message: errorCode } });
}
const login = (id = "A") => useAuth.getState().setTokens({ user: { id }, accessToken: id, refreshToken: `refresh-${id}` });
const cap = (id, code = "AB12CD34") => ({ id: String(id), code, title: `胶囊 ${id}`, isOpened: false });

beforeEach(async () => {
  await useAuth.getState().logout(false);
  useTheme.getState().update({ skin: "paper", mode: "light", reduced: false });
  storage.clear();
  actions.length = 0;
  transport = (r) => { throw new Error(`意外请求 ${r.url}`); };
});

test("UTC 日历年回退闰日，昵称与密码按契约校验", () => {
  assert.equal(new Date(addCalendarYears(Date.parse("2024-02-29T09:34:22Z"), 10)).toISOString(), "2034-02-28T09:34:22.000Z");
  assert.equal(localTimestamp("2026-02-30T11:30"), NaN);
  assert.equal(validNickname("𠮷时_1"), true);
  assert.equal(validNickname("时☀"), false);
  assert.equal(validPassword("A1".repeat(64)), true);
  assert.equal(validPassword("A1".repeat(65)), false);
});

test("四套主题独立恢复，匿名创建先确认，目标传入登录页", () => {
  useTheme.getState().update({ skin: "amber", mode: "dark", reduced: true });
  useTheme.getState().update({ skin: "paper" });
  assert.equal(useTheme.getState().mode, "dark");
  storage.set("hellotime.appearance", { skin: "amber", mode: "light", reduced: true });
  useTheme.getState().hydrate();
  assert.equal(useTheme.getState().skin, "amber");
  assert.equal(useTheme.getState().mode, "light");
  assert.equal(useTheme.getState().reduced, true);
  openCreate();
  assert.equal(actions.length, 1);
  const modal = actions[0][1];
  modal.success({ confirm: false });
  assert.equal(actions.length, 1);
  modal.success({ confirm: true });
  assert.deepEqual(actions[1], ["navigate", "/pages/login/index?target=create"]);
});

test("半码保留、整码覆盖、输入变化使旧响应失效，详情消费交接一次", async () => {
  const requests = [];
  transport = (r) => requests.push(r);
  const instance = codeInput();
  assert.equal(instance.input({ detail: { value: "ab-1" } }), "AB1");
  useTheme.getState().update({ skin: "amber" });
  assert.equal(instance.data.code, "AB1");
  instance.input({ detail: { value: "ab12 cd34" } });
  await flush();
  instance.input({ detail: { value: "ZX98 YT76" } });
  await flush();
  success(requests[0], cap(1));
  success(requests[1], cap(2, "ZX98YT76"));
  await flush();
  assert.deepEqual(actions, [["navigate", "/pages/capsule/index?code=ZX98YT76"]]);
  assert.equal(receive("ZX98YT76").id, "2");
  assert.equal(receive("ZX98YT76"), null);
});

test("刷新令牌并发单飞，换号后丢弃失效的旧会话响应", async () => {
  const requests = [];
  transport = (r) => requests.push(r);
  useAuth.setState({ user: { id: "A" }, accessToken: null, refreshToken: "previous" });
  const stats = api.meStats();
  const mine = api.myCapsules();
  const results = Promise.allSettled([stats, mine]);
  await flush();
  assert.equal(requests.length, 1);
  assert.match(requests[0].url, /\/auth\/refresh$/);
  login("B");
  success(requests[0], { accessToken: "obsolete", refreshToken: "obsolete" });
  const settled = await results;
  assert(settled.every((entry) => entry.status === "rejected" && entry.reason.errorCode === "SESSION_CHANGED"));
  assert.equal(useAuth.getState().accessToken, "B");
  assert.equal(requests.length, 1);
});

test("新的广场查询失败时清掉旧结果，统计使用相同搜索词", async () => {
  const requests = [];
  transport = (r) => requests.push(r);
  usePlaza.getState().change({ q: "old" });
  const old = usePlaza.getState().fetch();
  await flush();
  usePlaza.getState().change({ q: "新%" });
  const latest = usePlaza.getState().fetch();
  await flush();
  const newCalls = requests.filter((r) => new URL(r.url).searchParams.get("q") === "新%");
  assert.equal(newCalls.length, 2);
  newCalls.forEach((r) => fail(r, 500, "INTERNAL_ERROR"));
  requests.filter((r) => new URL(r.url).searchParams.get("q") === "old").forEach((r) => success(r, { items: [cap(1)], pagination: { total: 1 }, counts: { all: 1 } }));
  await Promise.all([old, latest]);
  assert.deepEqual(usePlaza.getState().items, []);
  assert.equal(usePlaza.getState().counts, null);
  assert.equal(usePlaza.getState().error, "INTERNAL_ERROR");
});

test("删除后读取前移边界，更新六项统计并清空旧账号列表", async () => {
  login();
  let rows = Array.from({ length: 34 }, (_, i) => cap(i + 1));
  transport = (r) => {
    const url = new URL(r.url);
    if (r.method === "DELETE") {
      rows = rows.filter((item) => item.id !== url.pathname.split("/").pop());
      r.success({ statusCode: 204 });
    } else if (url.pathname.endsWith("/stats")) success(r, { created: rows.length, opened: 0, unopened: rows.length, inPlaza: 0, favoritesReceived: 0, favoritesGiven: 0 });
    else {
      const page = Number(url.searchParams.get("page"));
      const data = url.pathname.endsWith("/capsules") ? rows : [];
      success(r, { items: data.slice((page - 1) * 15, page * 15), pagination: { total: data.length, totalPages: Math.ceil(data.length / 15) } });
    }
  };
  await useCapsule.getState().load("mine");
  await useCapsule.getState().load("mine", { append: true });
  assert.equal(useCapsule.getState().mine.items.length, 30);
  await useCapsule.getState().remove("12");
  assert.equal(useCapsule.getState().mine.items.length, 30);
  assert.equal(useCapsule.getState().mine.items[29].id, "31");
  assert.equal(useCapsule.getState().stats.created, 33);
  login("B");
  assert.deepEqual(useCapsule.getState().mine.items, []);
  assert.equal(useCapsule.getState().stats, null);
});

test("AI 在手动编辑后不覆盖，提交中换肤保留新草稿且只封存一次", async () => {
  login();
  const requests = [];
  transport = (r) => {
    if (r.url.endsWith("/capsule-recommendations?count=4&locale=zh-CN")) success(r, { items: [] });
    else requests.push(r);
  };
  const page = mount("../pages/create/index");
  page.setTitle({ detail: { value: "旧稿" } });
  const generating = page.runAI();
  await flush();
  page.setContent({ detail: { value: "手动正文" } });
  success(requests[0], { content: "迟到的代笔" });
  await generating;
  assert.equal(page.data.content, "手动正文");
  page.setTime({ detail: { value: isoToLocalInput(new Date(timeRange().min + 60000).toISOString()) } });
  const pending = page.submit();
  await page.submit();
  useTheme.getState().update({ skin: "amber" });
  page.setTitle({ detail: { value: "新稿" } });
  await flush();
  assert.equal(requests.length, 2);
  assert.equal(requests[1].data.title, "旧稿");
  success(requests[1], { ...cap(1), openAt: requests[1].data.openAt }, 201);
  await pending;
  assert.equal(page.data.skin, "amber");
  assert.equal(page.data.title, "新稿");
  assert.equal(storage.get("hellotime.draft.A").title, "新稿");
  assert.equal(page.data.receipt.code, "AB12CD34");
  login("B");
  assert.equal(page.data.title, "");
  assert.equal(page.data.receipt, null);
  page.onUnload();
});

test("详情以服务端为准，恢复后可开启，404 清理胶囊与轮询", async () => {
  const requests = [];
  transport = (r) => requests.push(r);
  const page = mount("../pages/capsule/index", { code: "AB12CD34" });
  await flush();
  const expired = { ...cap(8), openAt: new Date(Date.now() - 1000).toISOString() };
  success(requests[0], { ...expired, content: "服务端未确认时不显示" });
  await flush();
  assert.equal(page.data.cap.content, null);
  assert.equal(page.data.stage, "sealed");
  await flush();
  success(requests[1], { ...expired, content: null });
  await flush();
  page.onHide();
  page.onShow();
  await flush();
  success(requests[2], { ...expired, isOpened: true, content: "开启的正文" });
  await flush();
  assert.equal(page.data.stage, "opening");
  assert.equal(page.data.cap.content, "开启的正文");
  page.onHide();
  assert.equal(page.data.stage, "opened");
  page.onShow();
  await flush();
  fail(requests[3], 404, "NOT_FOUND");
  await flush();
  assert.equal(page.data.cap, null);
  assert.match(page.data.error, /查无此码/);
  page.onUnload();
});
