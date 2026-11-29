// ============================================================
// HelloTime Pro · Electron 主进程
//
// Electron 的壳哲学：**自带一份 Chromium** 渲染内嵌的 Web 前端，
// 壳层用 **Node.js** 编写，壳自有窗口与主进程通过 **IPC**（contextBridge + ipcRenderer.invoke）通信。
// 对照 desktop/tauri（系统 WebView + Rust 壳 + command）。
//
// 薄封装：主窗口原样加载 frontends/angular 的 dev server（由 ./run 拉起，端口 7190），
// 不改它一行代码。主窗口只挂一个极小的 preload（main-preload.cjs），暴露页面内「导出胶囊」按钮
// 要用的 window.__helloShellOpenExport（契约 5.1），前端代码不调用它。
//
// 壳层功能（契约 spec/desktop/shell.md；壳自有窗口页面用 spec/desktop/windows，注入片段在本目录 inject/）：
//   · 胶囊 → 导出胶囊…（⌘E）：对话框预填码 → 主窗口导航到该胶囊页 → 注入脚本在页面里
//     取数据或把卡片转成 PNG → 原生保存框 → Node fs 写文件
//   · 页面内入口：胶囊详情页「复制胶囊码」旁注入「导出胶囊」按钮（样式照抄前端按钮，随皮肤变化）
//   · 关于本壳：只展示壳层技术信息
// 主窗口注入用 webContents.executeJavaScript，它能直接拿到脚本的返回值（含 Promise）。
// ============================================================
const { app, BrowserWindow, Menu, dialog, ipcMain, clipboard } = require("electron");
const fs = require("node:fs");
const fsp = require("node:fs/promises");
const path = require("node:path");

// 应用名与图标（契约 3.6）。开发模式下进程仍是 node_modules 里的 Electron.app，
// 系统层面的进程名与「关于 Electron」等少数位置改不掉，只有打包后才彻底
const APP_NAME = "HelloTime Pro -- Electron";
const APP_ICON = path.join(__dirname, "..", "..", "spec", "desktop", "icon.png");
app.setName(APP_NAME);

// 渲染层 URL：内嵌 Angular 前端的 dev server（./run 注入，默认 7190）。
const RENDERER_URL = process.env.RENDERER_URL || "http://localhost:7190";
const WINDOWS = path.join(__dirname, "..", "..", "spec", "desktop", "windows");
const FRONTEND_DIR = path.join(__dirname, "..", "..", "frontends", "angular");

// 自测模式（./test 使用）：自动导出这枚胶囊的三种格式，直接写到 OUT 目录，不弹保存框。
const SELFTEST_CODE = process.env.HELLO_SELFTEST_CODE || "";
const SELFTEST_OUT = process.env.HELLO_SELFTEST_OUT || "";

const read = (...p) => fs.readFileSync(path.join(__dirname, ...p), "utf-8");
const INJECT = {
  probe: read("inject", "probe.js"),
  fetchCapsule: read("inject", "fetch-capsule.js"),
  renderCard: read("inject", "render-card.js"),
  exportButton: read("inject", "export-button.js"),
  checkEntry: read("inject", "check-entry.js"),
  htmlToImage: read("third_party", "html-to-image.js"),
};

let mainWindow = null;
let exportWindow = null;
let aboutWindow = null;

// ---- 主窗口注入 ------------------------------------------------
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function withTimeout(promise, ms) {
  return Promise.race([promise, sleep(ms).then(() => Promise.reject(new Error("timeout")))]);
}

/** 在主窗口页面里执行一个注入片段（函数表达式），返回其结果。 */
function runInPage(snippet, args = {}, timeoutMs = 15000) {
  const js = `(${snippet})(${JSON.stringify(args)})`;
  return withTimeout(mainWindow.webContents.executeJavaScript(js, true), timeoutMs);
}

async function probe() {
  try {
    return await runInPage(INJECT.probe, {}, 2000);
  } catch {
    return null; // 页面正在加载，脚本上下文还没就绪
  }
}

/** 把主窗口带到 /capsules/<code>，等页面给出结论。 */
async function navigateToCapsule(code) {
  const target = `/capsules/${code}`;
  const first = await probe();
  if (!first || first.detailCode !== code) {
    const origin = first ? first.origin : new URL(mainWindow.webContents.getURL() || RENDERER_URL).origin;
    // 整页加载：不依赖各前端路由的内部实现；登录态由前端用自己的 refresh token 恢复。
    await mainWindow.loadURL(origin + target).catch(() => {});
  }
  const deadline = Date.now() + 20000;
  while (Date.now() < deadline) {
    const p = await probe();
    if (p && p.detailCode === code) return "ok";
    if (p && p.notFound && p.path === target) return "notfound";
    await sleep(300);
  }
  return "timeout";
}

async function prepare({ code, format }) {
  if (!mainWindow) return { status: "error", message: "主窗口已关闭" };
  const nav = await navigateToCapsule(code);
  if (nav !== "ok") return { status: nav };
  try {
    if (format === "png") {
      const hasLib = await runInPage("() => !!window.htmlToImage");
      if (!hasLib) await mainWindow.webContents.executeJavaScript(INJECT.htmlToImage, true);
      const dataUrl = await runInPage(INJECT.renderCard, { code }, 30000);
      return { status: "ok", dataUrl };
    }
    const res = await runInPage(INJECT.fetchCapsule, { code });
    if (res.status === 404) return { status: "notfound" };
    if (res.status === 200 && res.body && res.body.success) return { status: "ok", capsule: res.body.data };
    return { status: "error", message: (res.body && res.body.message) || `HTTP ${res.status}` };
  } catch (e) {
    return { status: "error", message: String((e && e.message) || e) };
  }
}

async function save(sender, { fileName, encoding, content }) {
  const data = encoding === "base64" ? Buffer.from(content, "base64") : content;
  let filePath;
  if (SELFTEST_OUT) {
    filePath = path.join(SELFTEST_OUT, fileName);
  } else {
    const ext = path.extname(fileName).slice(1);
    const { canceled, filePath: chosen } = await dialog.showSaveDialog(BrowserWindow.fromWebContents(sender), {
      title: "保存导出的胶囊",
      defaultPath: path.join(app.getPath("downloads"), fileName),
      filters: [{ name: ext.toUpperCase(), extensions: [ext] }],
    });
    if (canceled || !chosen) return { ok: false, canceled: true };
    filePath = chosen;
  }
  try {
    await fsp.writeFile(filePath, data);
    return { ok: true, path: filePath };
  } catch (e) {
    return { ok: false, error: String((e && e.message) || e) };
  }
}

async function prefill() {
  const p = mainWindow ? await probe() : null;
  return {
    pageCode: p ? p.detailCode || p.receiptCode : null,
    clipboardText: clipboard.readText(),
    draft: !!(p && p.draft),
  };
}

function frontendVersion() {
  try {
    return JSON.parse(fs.readFileSync(path.join(FRONTEND_DIR, "package.json"), "utf-8")).version;
  } catch {
    return "?";
  }
}

function aboutInfo() {
  const v = process.versions;
  return {
    title: "关于本壳 · Electron",
    rows: [
      { label: "桌面壳", value: `Electron ${v.electron}` },
      { label: "渲染引擎", value: `自带 Chromium ${v.chrome}` },
      { label: "壳语言", value: `JavaScript · Node.js ${v.node}（V8 ${v.v8}）` },
      { label: "桥接方式", value: "contextBridge + ipcRenderer.invoke（IPC）；主窗口注入用 executeJavaScript" },
      { label: "内嵌前端", value: `frontends/angular（${frontendVersion()}）` },
      { label: "当前地址", value: mainWindow ? mainWindow.webContents.getURL() : "—" },
      { label: "平台", value: `${process.platform} ${process.arch}` },
    ],
  };
}

// ---- IPC：只接受壳自有窗口的调用 --------------------------------
function fromShellWindow(event) {
  const w = BrowserWindow.fromWebContents(event.sender);
  return w && (w === exportWindow || w === aboutWindow);
}

function handle(channel, fn) {
  ipcMain.handle(channel, (event, arg) => {
    if (!fromShellWindow(event)) throw new Error("拒绝：非壳自有窗口");
    return fn(event, arg);
  });
}

handle("shell:prefill", () => prefill());
handle("shell:prepare", (_e, arg) => prepare(arg));
handle("shell:save", (e, arg) => save(e.sender, arg));
handle("shell:about-info", () => aboutInfo());
handle("shell:close", (e) => BrowserWindow.fromWebContents(e.sender).close());
handle("shell:selftest-entry", async () => {
  const before = pageEntryClicks;
  const r = await runInPage(INJECT.checkEntry, {}, 5000);
  const deadline = Date.now() + 2000;
  while (pageEntryClicks === before && Date.now() < deadline) await sleep(100);
  return { ...r, clicked: pageEntryClicks > before };
});

// ---- 主窗口通道（契约 5.1）：页面内「导出胶囊」按钮 → 打开导出对话框 -------------
// 主窗口的 preload 只暴露这一个无参函数；这里校验调用确实来自主窗口。
let pageEntryClicks = 0;
ipcMain.on("shell:page-open-export", (event) => {
  if (!mainWindow || BrowserWindow.fromWebContents(event.sender) !== mainWindow) return;
  pageEntryClicks++;
  openExport();
});
handle("shell:selftest-done", async (_e, report) => {
  report.about = aboutInfo();
  const ok =
    !report.error &&
    report.steps.filter((s) => s.step.startsWith("export-") && s.step !== "export-missing").every((s) => s.status === "saved") &&
    report.steps.some((s) => s.step === "prefill-after" && s.pageCode === report.code) &&
    report.steps.some((s) => s.step === "entry" && s.present && s.sameClass && s.clicked) &&
    report.steps.every((s) => s.step !== "export-missing" || s.status === "notfound");
  report.ok = ok;
  await fsp.writeFile(path.join(SELFTEST_OUT, "report.json"), JSON.stringify(report, null, 2));
  console.log(`[selftest] ${ok ? "PASS" : "FAIL"} → ${path.join(SELFTEST_OUT, "report.json")}`);
  app.exit(ok ? 0 : 1);
});

// ---- 壳自有窗口 -------------------------------------------------
function shellWindow(file, opts, query) {
  const win = new BrowserWindow({
    show: false,
    resizable: false,
    minimizable: false,
    maximizable: false,
    fullscreenable: false,
    backgroundColor: undefined,
    ...opts,
    webPreferences: {
      preload: path.join(__dirname, "shell-preload.cjs"),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
    },
  });
  win.setMenuBarVisibility(false);
  win.once("ready-to-show", () => win.show());
  win.loadFile(path.join(WINDOWS, file), query ? { query } : undefined);
  return win;
}

function openExport(query) {
  if (exportWindow) return exportWindow.focus();
  // modal + parent：macOS 上以 sheet 形式贴在主窗口上
  exportWindow = shellWindow("export.html", { width: 440, height: 360, parent: mainWindow, modal: !query, title: "导出胶囊" }, query);
  exportWindow.on("closed", () => (exportWindow = null));
}

function openAbout() {
  if (aboutWindow) return aboutWindow.focus();
  aboutWindow = shellWindow("about.html", { width: 480, height: 380, title: "关于本壳" });
  aboutWindow.on("closed", () => (aboutWindow = null));
}

// ---- 原生应用菜单 -----------------------------------------------
function buildMenu() {
  const isMac = process.platform === "darwin";
  const aboutItem = { label: "关于本壳", click: openAbout };
  const template = [
    ...(isMac
      ? [
          {
            label: app.name,
            submenu: [aboutItem, { type: "separator" }, { role: "services" }, { type: "separator" },
              { role: "hide" }, { role: "hideOthers" }, { role: "unhide" }, { type: "separator" }, { role: "quit" }],
          },
        ]
      : []),
    {
      label: "胶囊",
      submenu: [
        { label: "导出胶囊…", accelerator: "CmdOrCtrl+E", click: () => openExport() },
        { type: "separator" },
        { role: "reload", label: "重新加载" },
        isMac ? { role: "close", label: "关闭窗口" } : { role: "quit", label: "退出" },
      ],
    },
    // 编辑菜单不能省：macOS 上没有它，输入框里的 ⌘C / ⌘V 不生效
    { role: "editMenu" },
    { role: "viewMenu" },
    ...(isMac ? [] : [{ label: "帮助", submenu: [aboutItem] }]),
  ];
  Menu.setApplicationMenu(Menu.buildFromTemplate(template));
}

function createWindow() {
  mainWindow = new BrowserWindow({
    width: 1180,
    height: 820,
    minWidth: 380, // 移动断点也能挤进来对照
    title: APP_NAME,
    icon: APP_ICON, // Windows / Linux 的窗口与任务栏图标
    webPreferences: {
      // 只暴露 window.__helloShellOpenExport 一个函数（契约 5.1），供页面内「导出胶囊」按钮使用
      preload: path.join(__dirname, "main-preload.cjs"),
      contextIsolation: true,
      nodeIntegration: false,
    },
  });
  // 每次整页加载后注入页面内入口（契约 3.4）；SPA 内的路由切换由脚本里的 MutationObserver 接管
  mainWindow.webContents.on("did-finish-load", () => {
    runInPage(INJECT.exportButton, {}, 5000).catch(() => {});
  });
  mainWindow.loadURL(RENDERER_URL);
  mainWindow.on("closed", () => {
    mainWindow = null;
  });
}

app.whenReady().then(() => {
  if (process.platform === "darwin" && app.dock) app.dock.setIcon(APP_ICON);
  buildMenu();
  createWindow();
  if (SELFTEST_CODE) {
    if (!SELFTEST_OUT) {
      console.error("[selftest] 需要 HELLO_SELFTEST_OUT");
      app.exit(2);
    }
    setTimeout(() => {
      console.error("[selftest] 总超时");
      app.exit(1);
    }, 120000);
    mainWindow.webContents.once("did-finish-load", () =>
      openExport({ auto: SELFTEST_CODE, missing: "00000000" }),
    );
  }
  app.on("activate", () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
});

// dev 工具语境：关窗即退出，让 ./run 前台进程结束、连带清理 dev server 子进程。
app.on("window-all-closed", () => {
  app.quit();
});
