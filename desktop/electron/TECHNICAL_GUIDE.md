# HelloTime Pro Electron 桌面端技术手册与代码导读

本文面向熟悉 Web 前端、但没系统接触过 **Electron 桌面壳** 的读者。读完后你应能回答：

- Electron 的「主进程 / 渲染进程 / preload」三件套各是什么。
- 这个桌面端怎么**薄封装**现有的 Angular 前端，而不复制、不修改它。
- 壳层功能（导出胶囊、关于本壳）怎么在不碰前端代码的前提下读到页面里的数据。
- 它和 `desktop/tauri` 的关键差异。

> 重要前提：**本桌面端不含任何业务 UI**。主窗口里就是 `frontends/angular` 那套前端——页面、状态、组件的导读请看 `frontends/angular/TECHNICAL_GUIDE.md`。本文只讲壳。

## 1. 定位

M6 把桌面端拆成「桌面 APP」（Web 薄壳）与「桌面 Admin」（原生管理员系统）。本实现是桌面 APP 五壳之一：Electron → angular、Tauri → react-ts、Wails → vue3-ts、pywebview → solid、Deno desktop → svelte。五壳的壳层功能界面一致（统一使用 `spec/desktop/windows`），差异只落在壳层代码——这正是对比的意义。

Electron 的特色是**自带引擎**：整份 Chromium 打包进 app，渲染行为跨平台一致、不依赖系统浏览器，代价是包体 ~100–200MB。

## 2. Electron 三件套（最少必要）

- **主进程**：`main.cjs`，Node.js 环境。创建窗口（`BrowserWindow`）、原生菜单、文件对话框、剪贴板，管理生命周期。
- **渲染进程**：每个窗口里的 Chromium 页面，默认沙箱化、无 Node 权限。
- **preload**：在渲染进程页面脚本之前运行，是页面与主进程之间唯一的安全桥。`contextBridge.exposeInMainWorld` 把白名单 API 暴露给页面，内部走 `ipcRenderer.invoke` → 主进程 `ipcMain.handle`。

本实现有三个窗口：

| 窗口 | 加载什么 | preload |
|---|---|---|
| 主窗口 | Angular dev server（`http://localhost:7190`） | `main-preload.cjs`：只暴露 `__helloShellOpenExport` 一个无参函数（页面内按钮用，契约 5.1） |
| 导出对话框 | `spec/desktop/windows/export.html`（`loadFile`） | `shell-preload.cjs` |
| 关于本壳 | `spec/desktop/windows/about.html` | `shell-preload.cjs` |

## 3. 主窗口几乎没有桥，壳怎么读页面？

答案是**注入**：主进程用 `webContents.executeJavaScript(js, true)` 在主窗口页面里执行一段脚本，返回值（包括 Promise 的结果）直接回到主进程。注入片段在本目录 `inject/`，只读 `spec/ui/testids.md` 规定的钩子——与 UI 冒烟测试看前端的视角相同，等于把前端当黑盒。

```text
导出对话框（壳窗口）
  │ shellBridge.prepare({ code, format })          ← shell-preload.cjs 暴露
  ▼ IPC: ipcRenderer.invoke("shell:prepare")
main.cjs
  ├─ probe：executeJavaScript(probe.js) → 当前在哪个胶囊页？
  ├─ 不在 → mainWindow.loadURL(<origin>/capsules/<code>)，轮询 probe 直到出结论
  ├─ JSON/MD → executeJavaScript(fetch-capsule.js) → 页面里 fetch 公开接口
  └─ PNG    → 注入 vendor/html-to-image.js → executeJavaScript(render-card.js) → data URL
  ▼ 返回对话框，对话框格式化内容后再调 shellBridge.save(...)
main.cjs：dialog.showSaveDialog → fs.writeFile
```

为什么不由壳直接请求后端：导出对话框不是前端页面，没有 dev server 的 `/api` 代理；而主窗口导航到胶囊页后，页面同源请求天然可用，壳层就不必发任何网络请求。导航用整页 `loadURL` 而不是推前端路由，不依赖各前端路由的内部实现；登录态由前端用自己的 refresh token 恢复。

## 4. 目录与运行

```text
desktop/electron/
├── package.json        # electron 依赖 + lint 脚本
├── run / build / test  # 启动 / 语法检查 / 壳层自测
├── main.cjs            # 主进程：窗口、菜单、注入、IPC handler、自测
└── shell-preload.cjs   # 壳窗口的 preload：暴露 window.shellBridge
```

`./run` 流程：① 没装就 `npm install` 并装内嵌前端依赖；② 把代理配置写到壳目录的 `.proxy.conf.json`，以 `ng serve --port 7190 --proxy-config <它>` 拉起 Angular（前端自己的 `./run` 会改写 `frontends/angular/proxy.conf.local.json`，这里刻意绕开，保证前端目录零改动）；③ 每轮先确认 dev server 进程存活再 `curl` 探测，最多 60s；④ 前台 `npx electron .`，关窗后 `trap` 连带清理 dev server。

## 5. 代码导读（main.cjs）

- `runInPage(snippet, args)`：拼 `(${snippet})(${JSON})` 交给 `executeJavaScript`，加超时。
- `navigateToCapsule(code)`：先 probe，码不一致就 `loadURL`，再每 300ms probe 一次，20s 超时。
- `prepare / save / prefill / aboutInfo`：分别对应桥的方法；`save` 在自测模式下直接写到 `HELLO_SELFTEST_OUT`。
- `handle(channel, fn)`：所有 IPC 只接受导出 / 关于两个壳窗口的调用（`BrowserWindow.fromWebContents(event.sender)` 校验）。
- `buildMenu()`：macOS 自建应用菜单（放「关于本壳」），加「胶囊 → 导出胶囊…」和 `editMenu`——**编辑菜单不能省**，macOS 上没有它，输入框里的 ⌘C / ⌘V 不生效。

## 6. 与 Tauri 的对照

| 维度 | Electron（本实现） | Tauri |
|---|---|---|
| 渲染引擎 | 自带 Chromium（~100–200MB） | 系统 WebView（~3–10MB） |
| 壳语言 | Node.js | Rust |
| 内嵌前端 | Angular（`frontends/angular`，7190） | React（`frontends/react-ts`，7191） |
| 壳窗口页面来源 | `loadFile` 直接读 `spec/desktop/windows` | 自定义协议 `shell://`，`include_bytes!` 编译期嵌入 |
| 壳窗口的桥 | preload + `contextBridge` | `initialization_script` 注入适配层，包装 `invoke` |
| 注入主窗口取值 | `executeJavaScript` 直接返回 | `eval` 无返回值，片段调 `invoke("page_result")` 回传，Rust 用 oneshot 按 id 等待 |
| 权限模型 | `contextIsolation` + 沙箱 + 手动校验 IPC 来源 | capabilities 声明（壳窗口按远程来源放行）+ 手动校验窗口标签 |

## 7. 常见改动指南

- **改业务 UI**：不在这里——去 `frontends/angular`。
- **改导出对话框 / 关于窗的界面或文件格式**：这是契约的一部分，改 `spec/desktop/shell.md` 与 `spec/desktop/windows`，五壳同时生效，改完五壳 `./test` 全部重跑。
- **改注入片段**（`inject/`）：本壳自持一份，其余四壳各有一份相同的，SHOULD 同步修改。
- **加一个壳能力**：`main.cjs` 加 `handle("shell:x", …)` → `shell-preload.cjs` 白名单加 `x`；其他壳也要各自实现同名桥方法。

## 8. 验证

- `./build`：语法检查。
- `./test`：真的打开 Electron，自动跑「预填 → 三种格式导出 → 回读预填 → 查无此胶囊」，校验产物（JSON 码一致、Markdown 含标题、PNG 合法且大于 10KB），报告写在输出目录的 `report.json`。
- 鼠标点击与原生保存框不在自测范围内，需人工点一次确认。
