// ============================================================
// HelloTime Pro · Deno desktop 壳层（TypeScript，Deno 2.9 `deno desktop`，实验性）
//
// Deno desktop 的壳哲学：运行时就是 Deno，壳层用 TypeScript 写；默认借系统 WebView（webview 后端，
// macOS 上是 WKWebView），一个参数 `--backend cef` 就换成自带 Chromium——同一份代码在
// 「Tauri 式」与「Electron 式」两种引擎路线间切换，这是五壳里独有的。
// 网页调壳走 bindings：壳 `win.bind(name, async fn)`，页面 `bindings.name(...)` 返回 Promise。
//
// 薄封装：主窗口原样加载 frontends/svelte 的 Vite dev server（./run 拉起，端口 7195），
// 不改前端一行代码。启动时运行时会把窗口指向本进程 Deno.serve 的根路径，由它 302 到前端；
// 除此之外 Deno.serve 只供给壳自有窗口（导出对话框 / 关于本壳）的页面。
//
// 与另外几个壳的关键差异（教学点）：
//  1. executeJs 在 webview 后端只能同步取值（返回 { ok, value } 信封），遇到 Promise 报「不支持的类型」；
//     所以注入片段的异步结果经主窗口上绑定的 bindings.pageResult 回传，按 id 配对等待（同 Tauri 的思路）。
//  2. bindings 在任何来源的页面里、页面脚本运行前就已就位——壳窗口的桥只是一层薄包装。
//  3. 2.9 没有原生文件对话框与剪贴板 API：保存框在 macOS 上借 osascript 弹系统 NSSavePanel，
//     其他平台直接存到「下载」目录；剪贴板借系统命令读取。实验性 API 的缺口直接写在代码里。
//  4. `deno desktop` 只打包不运行：./run 先打出 .app 再启动它；权限在打包时烘焙进二进制。
// ============================================================

const RENDERER_URL = Deno.env.get("RENDERER_URL") ?? "http://localhost:7195";
const SELFTEST_CODE = Deno.env.get("HELLO_SELFTEST_CODE") ?? "";
const SELFTEST_OUT = Deno.env.get("HELLO_SELFTEST_OUT") ?? "";
const NOT_FOUND_CODE = "00000000";
const debug = (...a: unknown[]) => Deno.env.get("HELLO_DEBUG") && console.log("[debug]", ...a);

// 资源：打包时用 --include 嵌进二进制（注入片段在本目录 inject/、third_party/；壳窗口页面在 spec/desktop/windows），
// 运行时按相对模块的路径读取
const local = (p: string) => Deno.readTextFileSync(new URL(`./${p}`, import.meta.url));
const windowFile = (name: string) => Deno.readTextFileSync(new URL(`../../spec/desktop/windows/${name}`, import.meta.url));
const INJECT = {
  probe: local("inject/probe.js"),
  fetchCapsule: local("inject/fetch-capsule.js"),
  renderCard: local("inject/render-card.js"),
  htmlToImage: local("third_party/html-to-image.js"),
  exportButton: local("inject/export-button.js"),
  checkEntry: local("inject/check-entry.js"),
};
const BRIDGE_JS = Deno.readTextFileSync(new URL("./shell-bridge.js", import.meta.url));
const FRONTEND_PACKAGE = new URL("../../frontends/svelte/package.json", import.meta.url);

// ---- Deno.serve：壳窗口页面 -------------------------------------------------
const MIME: Record<string, string> = {
  html: "text/html; charset=utf-8",
  js: "text/javascript; charset=utf-8",
  css: "text/css; charset=utf-8",
};
Deno.serve((req) => {
  const { pathname } = new URL(req.url);
  // 启动窗口：运行时在 Deno.serve 就绪后会把它导航到本服务的根路径（会覆盖更早的 navigate），
  // 所以在这里 302 到被内嵌前端
  if (pathname === "/") return Response.redirect(RENDERER_URL, 302);
  if (pathname === "/shell-bridge.js") return new Response(BRIDGE_JS, { headers: { "content-type": MIME.js } });
  const name = pathname.slice(1);
  if (!/^[a-z-]+\.(html|js|css)$/.test(name)) return new Response("not found", { status: 404 });
  let body: string;
  try {
    body = windowFile(name);
  } catch {
    return new Response("not found", { status: 404 });
  }
  if (name.endsWith(".html")) {
    // 桥脚本插在 </head> 前，先于页面脚本定义 shellBridge
    body = body.replace("</head>", '<script src="shell-bridge.js"></script></head>');
  }
  return new Response(body, { headers: { "content-type": MIME[name.split(".").pop()!] } });
});
const serveBase = () => "http://" + (Deno.env.get("DENO_SERVE_ADDRESS") ?? "tcp:127.0.0.1:0").replace(/^tcp:/, "");

// ---- 主窗口与注入 ----------------------------------------------------------------
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const APP_NAME = "HelloTime Pro -- Deno desktop"; // 契约 3.6；图标由打包时 --icon 写进 .app
const main = new Deno.BrowserWindow({ title: APP_NAME, width: 1180, height: 820 });
main.addEventListener("close", () => Deno.exit(0));

/**
 * executeJs 的类型声明说直接返回值，但 2.9.8 的 webview 后端实测返回 { ok, value } 信封
 * （脚本抛错时 ok=false，结果是 Promise 时报「不支持的类型」）。实验性 API 声明与实现不一致，两种形态都认。
 */
async function exec(js: string): Promise<unknown> {
  // 页面加载中时 executeJs 可能迟迟不返回：加超时
  const timeout = sleep(3000).then(() => {
    throw new Error("executeJs 超时");
  });
  const t0 = Date.now();
  const tag = js.slice(0, 60).replace(/\s+/g, " ");
  const r = (await Promise.race([main.executeJs(js), timeout])) as unknown;
  debug("exec", Date.now() - t0, "ms", tag, "→", JSON.stringify(r)?.slice(0, 60));
  if (r && typeof r === "object" && "ok" in r && "value" in r && Object.keys(r).length === 2) {
    const env = r as { ok: boolean; value: unknown };
    if (!env.ok) throw new Error(String(env.value));
    return env.value;
  }
  return r;
}

type Reply = { ok: boolean; value: unknown };
const pending = new Map<number, (r: Reply) => void>();
let nextId = 1;
// 注入片段跑完后经它回传结果；绑定只挂在主窗口上，壳窗口调不到
main.bind("pageResult", async (id: number, ok: boolean, value: unknown) => {
  pending.get(id)?.({ ok, value });
  pending.delete(id);
  return true;
});

/** 在主窗口页面里执行一个注入片段（函数表达式），等待其结果。 */
async function runInPage<T>(snippet: string, args: unknown = {}, timeoutMs = 15000): Promise<T> {
  const id = nextId++;
  const reply = new Promise<Reply>((resolve) => pending.set(id, resolve));
  const js = `(() => {
    const send = (ok, v) => bindings.pageResult(${id}, ok, ok ? v : String((v && v.message) || v));
    try { Promise.resolve((${snippet})(${JSON.stringify(args)})).then((v) => send(true, v), (e) => send(false, e)); }
    catch (e) { send(false, e); }
    return 0;
  })()`;
  try {
    await exec(js);
  } catch {
    pending.delete(id);
    throw new Error("页面未就绪");
  }
  const timer = sleep(timeoutMs).then((): Reply => ({ ok: false, value: "timeout" }));
  const r = await Promise.race([reply, timer]);
  pending.delete(id);
  if (!r.ok) debug("runInPage 失败", id, String(r.value));
  if (!r.ok) throw new Error(String(r.value));
  return r.value as T;
}

type Probe = {
  origin: string;
  path: string;
  detailCode: string | null;
  receiptCode: string | null;
  notFound: boolean;
  draft: boolean;
};
const probe = () =>
  runInPage<Probe>(INJECT.probe, {}, 2000).catch((e) => {
    debug("probe 失败", String(e));
    return null;
  });

/** 把主窗口带到 /capsules/<code>，等页面给出结论。 */
async function navigateToCapsule(code: string): Promise<"ok" | "notfound" | "timeout"> {
  const target = `/capsules/${code}`;
  const first = await probe();
  if (first?.detailCode !== code) {
    // 整页加载：不依赖各前端路由的内部实现；登录态由前端用自己的 refresh token 恢复。
    main.navigate((first?.origin ?? new URL(RENDERER_URL).origin) + target);
    await sleep(300);
  }
  const deadline = Date.now() + 20000;
  while (Date.now() < deadline) {
    const p = await probe();
    if (p?.detailCode === code) return "ok";
    if (p?.notFound && p.path === target) return "notfound";
    await sleep(300);
  }
  return "timeout";
}

// ---- 平台缺口：剪贴板与保存框借系统命令 ------------------------------------------
async function sh(cmd: string, args: string[]): Promise<{ code: number; out: string }> {
  try {
    // 从 .app 启动时环境里没有 UTF-8 区域设置，pbpaste 会按旧编码输出中文，读出来是乱码：显式指定 UTF-8
    const env = { LANG: "en_US.UTF-8", LC_ALL: "en_US.UTF-8" };
    const r = await new Deno.Command(cmd, { args, env, stdout: "piped", stderr: "null" }).output();
    return { code: r.code, out: new TextDecoder().decode(r.stdout) };
  } catch {
    return { code: -1, out: "" };
  }
}

async function readClipboard(): Promise<string> {
  if (Deno.build.os === "darwin") return (await sh("pbpaste", [])).out;
  if (Deno.build.os === "windows") return (await sh("powershell", ["-NoProfile", "-Command", "Get-Clipboard"])).out;
  return (await sh("sh", ["-c", "wl-paste -n 2>/dev/null || xclip -selection clipboard -o"])).out;
}

const downloads = () => `${Deno.env.get("HOME") ?? Deno.env.get("USERPROFILE") ?? "."}/Downloads`;

/** 返回用户选的保存路径；null 表示取消。 */
async function chooseSavePath(fileName: string): Promise<string | null> {
  if (Deno.build.os === "darwin") {
    // AppleScript 的 choose file name 弹的就是系统 NSSavePanel；取消时 osascript 以非 0 退出
    const script = `POSIX path of (choose file name with prompt "保存导出的胶囊" default name "${fileName}" default location (POSIX file "${downloads()}"))`;
    const r = await sh("osascript", ["-e", script]);
    return r.code === 0 ? r.out.trim() : null;
  }
  // 其他平台：2.9 尚无原生文件对话框，直接存到「下载」目录（重名则加序号）
  const dot = fileName.lastIndexOf(".");
  for (let i = 0; ; i++) {
    const name = i === 0 ? fileName : `${fileName.slice(0, dot)} (${i})${fileName.slice(dot)}`;
    const path = `${downloads()}/${name}`;
    try {
      await Deno.stat(path);
    } catch {
      return path;
    }
  }
}

// ---- 主窗口通道（契约 5.1）与页面内入口（契约 3.4） ------------------------------------
let pageEntryClicks = 0;
// 绑定立即返回、把开窗排到绑定调用之外（同 prepareStart 的理由，避免绑定未返回时触发其他窗口操作）
main.bind("openExport", async () => {
  pageEntryClicks++;
  setTimeout(() => openExport(), 0);
  return true;
});

/** 定义通道函数 + 安装「导出胶囊」按钮；脚本自身幂等，重复调用无害。 */
async function installPageEntry() {
  try {
    await exec(`window.__helloShellOpenExport = () => bindings.openExport(); (${INJECT.exportButton})(); 0`);
  } catch (e) {
    debug("安装页面内入口失败", String(e));
  }
}
// 每次整页加载后安装（SPA 路由切换由脚本里的 MutationObserver 接管）
main.addEventListener("load", () => void installPageEntry());

// ---- 壳窗口的绑定 -------------------------------------------------------------------
function frontendVersion(): string {
  try {
    return JSON.parse(Deno.readTextFileSync(FRONTEND_PACKAGE)).version ?? "?";
  } catch {
    return "?";
  }
}

async function aboutInfo() {
  const p = await probe();
  const engine = { darwin: "WKWebView", windows: "WebView2", linux: "WebKitGTK" }[Deno.build.os as string] ?? "系统 WebView";
  const rows: [string, string][] = [
    ["桌面壳", `Deno desktop（deno ${Deno.version.deno}，实验性）`],
    ["渲染引擎", `webview 后端 · ${engine}（--backend cef 可换自带 Chromium）`],
    ["壳语言", `TypeScript ${Deno.version.typescript} · V8 ${Deno.version.v8}`],
    ["桥接方式", "win.bind + 页面 bindings.<名>()；主窗口注入用 executeJs，异步结果经 bindings.pageResult 回传"],
    ["内嵌前端", `frontends/svelte（${frontendVersion()}）`],
    ["当前地址", p ? p.origin + p.path : "—"],
    ["平台", `${Deno.build.os} ${Deno.build.arch}`],
  ];
  return { title: "关于本壳 · Deno desktop", rows: rows.map(([label, value]) => ({ label, value })) };
}

const jobs = new Map<number, Record<string, unknown> | null>();
let nextJobId = 1;

async function prepare(code: string, format: string): Promise<Record<string, unknown>> {
  debug("prepare", code, format);
  const nav = await navigateToCapsule(code);
  if (nav !== "ok") return { status: nav };
  await installPageEntry(); // load 事件偶有错过时的补装（幂等）
  try {
    if (format === "png") {
      if ((await exec("!!window.htmlToImage")) !== true) {
        await exec(INJECT.htmlToImage + ";0");
        // 实测（2.9.8）：注入这段 20KB 脚本后若立刻发出出图片段，出图结果经常回传不回来（30s 超时）；
        // 中间先做一次同步检查确认库已就位，就稳定通过。原因未查明，按现象处理。
        if ((await exec("typeof window.htmlToImage")) !== "object") throw new Error("出图库注入失败");
      }
      return { status: "ok", dataUrl: await runInPage<string>(INJECT.renderCard, { code }, 30000) };
    }
    const res = await runInPage<{ status: number; body: { success?: boolean; data?: unknown; message?: string } | null }>(
      INJECT.fetchCapsule,
      { code },
    );
    if (res.status === 404) return { status: "notfound" };
    if (res.status === 200 && res.body?.success) return { status: "ok", capsule: res.body.data };
    return { status: "error", message: res.body?.message ?? `HTTP ${res.status}` };
  } catch (e) {
    return { status: "error", message: String((e as Error).message ?? e) };
  }
}

function bindShellApi(win: Deno.BrowserWindow) {
  win.bind("prefill", async () => {
    debug("prefill");
    const p = await probe();
    return { pageCode: p?.detailCode ?? p?.receiptCode ?? null, clipboardText: await readClipboard(), draft: !!p?.draft };
  });
  // prepare 拆成「发起 + 轮询」两个绑定：实测 2.9.8 里，若主窗口在另一个窗口的绑定调用尚未返回时导航，
  // 新页面经 bindings 回传的结果就送不回来（卡死）。所以绑定只负责发起任务、立刻返回任务号，
  // 导航与取数在绑定调用之外进行；shell-bridge.js 把这两步包回统一的 prepare()。
  win.bind("prepareStart", async (code: string, format: string) => {
    const id = nextJobId++;
    jobs.set(id, null);
    // 实测：主窗口在对话框后面时，页面里依赖定时器的片段（出图前的等待、入口检查）经常跑不完，
    // 推测是 WebKit 对被遮挡页面的定时器节流。导出期间把主窗口带到前台（用户也正好看到导出的是哪一枚），
    // 完事再把对话框带回来，之后稳定通过。
    // 注意 focus 也得放在绑定调用之外（与导航同理），否则之后的回传同样会丢。
    setTimeout(async () => {
      main.focus();
      const r = await prepare(code, format);
      jobs.set(id, r);
      if (!win.isClosed()) win.focus();
    }, 0);
    return id;
  });
  win.bind("preparePoll", async (id: number) => {
    const r = jobs.get(id) ?? null;
    if (r) jobs.delete(id);
    return r;
  });
  win.bind("save", async (file: { fileName: string; encoding: string; content: string }) => {
    const data = file.encoding === "base64"
      ? Uint8Array.from(atob(file.content), (c) => c.charCodeAt(0))
      : new TextEncoder().encode(file.content);
    const path = SELFTEST_OUT ? `${SELFTEST_OUT}/${file.fileName}` : await chooseSavePath(file.fileName);
    if (!path) return { ok: false, canceled: true };
    try {
      await Deno.writeFile(path, data);
      return { ok: true, path };
    } catch (e) {
      return { ok: false, error: String(e) };
    }
  });
  win.bind("aboutInfo", async () => aboutInfo());
  win.bind("close", async () => {
    setTimeout(() => win.close(), 0); // 先让本次调用回包，再关自己
    return true;
  });
  win.bind("selftestEntry", async () => {
    const before = pageEntryClicks;
    const r = await runInPage<Record<string, unknown>>(INJECT.checkEntry, {}, 5000);
    const deadline = Date.now() + 2000;
    while (pageEntryClicks === before && Date.now() < deadline) await sleep(100);
    return { ...r, clicked: pageEntryClicks > before };
  });
  win.bind("selftestDone", async (report: Record<string, unknown> & { steps: Record<string, unknown>[] }) => {
    const step = (n: string) => report.steps.find((s) => s.step === n) ?? {};
    const ok = !report.error &&
      ["export-json", "export-md", "export-png"].every((n) => step(n).status === "saved") &&
      step("prefill-after").pageCode === report.code &&
      ["present", "sameClass", "clicked"].every((k) => step("entry")[k] === true) &&
      step("export-missing").status === "notfound";
    const out = `${SELFTEST_OUT}/report.json`;
    await Deno.writeTextFile(out, JSON.stringify({ ...report, about: await aboutInfo(), ok }, null, 2));
    console.log(`[selftest] ${ok ? "PASS" : "FAIL"} → ${out}`);
    setTimeout(() => Deno.exit(ok ? 0 : 1), 200);
    return true;
  });
}

const shellWindows = new Map<string, Deno.BrowserWindow>();

function openShellWindow(name: string, title: string, width: number, height: number, query = "") {
  const existing = shellWindows.get(name);
  if (existing && !existing.isClosed()) {
    existing.focus();
    return;
  }
  const win = new Deno.BrowserWindow({ title, width, height, resizable: false });
  bindShellApi(win);
  win.setApplicationMenu(MENU); // 菜单按窗口设置：壳窗口获得焦点时也要有编辑菜单，否则输入框里 ⌘V 失效
  win.addEventListener("menuclick", onMenuClick);
  win.addEventListener("close", () => shellWindows.delete(name));
  debug("open", name, serveBase());
  win.navigate(`${serveBase()}/${name}.html${query ? "?" + query : ""}`);
  shellWindows.set(name, win);
}

const openExport = (query = "") => openShellWindow("export", "导出胶囊", 440, 360, query);
const openAbout = () => openShellWindow("about", "关于本壳", 480, 380);

// ---- 原生菜单 -------------------------------------------------------------------------
const isMac = Deno.build.os === "darwin";
type MenuItem = Parameters<Deno.BrowserWindow["setApplicationMenu"]>[0][number];
const aboutItem: MenuItem = { item: { label: "关于本壳", id: "about", enabled: true } };
const MENU: MenuItem[] = [
  // macOS：第一个子菜单就是应用菜单
  ...(isMac ? [{ submenu: { label: APP_NAME, items: [aboutItem, "separator", { role: { role: "quit" } }] } } as MenuItem] : []),
  {
    submenu: {
      label: "胶囊",
      items: [
        { item: { label: "导出胶囊…", id: "export", accelerator: "CmdOrCtrl+E", enabled: true } },
        "separator",
        { role: { role: "close" } },
      ],
    },
  },
  {
    submenu: {
      label: "编辑",
      items: [
        { role: { role: "undo" } },
        { role: { role: "redo" } },
        "separator",
        { role: { role: "cut" } },
        { role: { role: "copy" } },
        { role: { role: "paste" } },
        { role: { role: "selectAll" } },
      ],
    },
  },
  ...(isMac ? [] : [{ submenu: { label: "帮助", items: [aboutItem] } } as MenuItem]),
];

function onMenuClick(e: Event) {
  const id = (e as CustomEvent<{ id: string }>).detail.id;
  if (id === "export") openExport();
  if (id === "about") openAbout();
}
main.setApplicationMenu(MENU);
main.addEventListener("menuclick", onMenuClick);

// ---- 自测模式（./test 使用）：主页面可探测后，自动打开导出窗口跑完整链路 -----------------
if (SELFTEST_CODE) {
  (async () => {
    const deadline = Date.now() + 90000;
    while (!(await probe())) {
      if (Date.now() > deadline) {
        console.log("[selftest] 主页面 90s 内不可探测");
        Deno.exit(1);
      }
      await sleep(500);
    }
    openExport(`auto=${SELFTEST_CODE}&missing=${NOT_FOUND_CODE}`);
    await sleep(120000);
    console.log("[selftest] 总超时");
    Deno.exit(1);
  })();
}
