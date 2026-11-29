# HelloTime Pro · Electron 桌面壳

把既有 Angular 前端（`frontends/angular`）**薄封装**进 **Electron** 桌面壳，不复制、不修改前端代码。属于 M6「桌面 APP」五壳之一（见 `docs/03-roadmap.md` M6）。壳层行为以 [`spec/desktop/shell.md`](../../spec/desktop/shell.md) 为准；壳自有窗口页面用规范资源 `spec/desktop/windows`，注入片段与出图库在本目录 `inject/`、`third_party/`（各壳自持一份）。

## 壳哲学（对照 Tauri）

| 维度 | **Electron（本实现）** | Tauri |
|---|---|---|
| 渲染引擎 | **自带一份 Chromium** | 系统 WebView |
| 壳层语言 | **Node.js** | Rust |
| 包体积 | ~100–200 MB | ~3–10 MB |
| 渲染一致性 | 强（引擎自带） | 依系统 WebView 而异 |
| 壳窗口 ↔ 壳 | **IPC**（preload `contextBridge` + `ipcRenderer.invoke` / `ipcMain.handle`） | `#[tauri::command]` + `invoke` |
| 注入主窗口 | `executeJavaScript`，**直接拿到返回值** | `eval` 无返回值，结果经 invoke 回传 |
| 内嵌前端 | **Angular** | React |

Electron 是业界事实标准（VS Code / Slack / Discord）；壳语言与 `backends/nest`（Node）呼应。

## 架构

- **薄封装**：`./run` 在端口 **7190** 拉起 Angular 的 dev server（`ng serve`），主窗口原样加载它；前端源码零改动、也不依赖壳。主窗口只挂一个极小的 preload（`main-preload.cjs`），暴露页面内按钮要用的 `__helloShellOpenExport`。`/api`、`/static` 代理到 `:9080`，代理配置由壳生成到自己目录的 `.proxy.conf.json`，不改写前端目录里的文件。
- **壳层功能**：壳自有窗口页面用 `spec/desktop/windows`（`loadFile` 直接加载），注入片段在 `inject/`；Electron 这一侧的桥是 `main.cjs`（主进程）+ `shell-preload.cjs`（只挂在壳自有窗口上，暴露 `window.shellBridge`）+ `main-preload.cjs`（主窗口，只暴露 `__helloShellOpenExport`）。

## 壳层功能

**胶囊 → 导出胶囊…（⌘E / Ctrl+E）**

1. 弹出导出对话框（macOS 上以 sheet 贴在主窗口）。胶囊码预填：主窗口在胶囊页或封存回执页 → 用页面上的码；否则剪贴板是 8 位码或含 `/capsules/<code>` 的链接 → 用剪贴板；都没有则留空手输。
2. 选格式：JSON / Markdown / 卡片图 PNG。
3. 导出时主窗口先导航到该胶囊页，再注入脚本：JSON / Markdown 在页面里 `fetch('/api/v1/capsules/<code>')`（公开接口，不涉鉴权），PNG 用 html-to-image 把详情卡片转成图。
4. 原生保存框（默认在「下载」目录）→ Node `fs` 写文件。查无此胶囊、超时等错误留在对话框里提示。
5. 若主窗口在创建页且有未封存内容，对话框先提示，按钮变成「离开并导出」。

**页面内入口**：胶囊详情页「复制胶囊码」旁多一个「导出胶囊」按钮，点击打开导出对话框。按钮的 class 照抄「复制胶囊码」按钮，随皮肤与明暗自动变化；前端重新渲染把它冲掉时由 `MutationObserver` 补回（契约 3.4）。本壳的做法：主窗口挂一个只暴露 `window.__helloShellOpenExport` 的极小 preload（`main-preload.cjs`，`ipcRenderer.send`）；每次 `did-finish-load` 后用 `executeJavaScript` 注入按钮脚本。

**关于本壳**（macOS 在应用菜单，其他平台在「帮助」）：只展示壳层信息——Electron / Chromium / Node / V8 版本、桥接方式、内嵌前端与版本、当前地址、平台。前端与后端技术栈看被内嵌前端自己的关于页。

**应用图标与名称**（契约 3.6）：图标 `spec/desktop/icon.png`，应用名 `HelloTime Pro -- Electron`。本壳做法：`app.setName` + macOS `app.dock.setIcon` + 窗口 `icon`。开发模式下进程是 `node_modules` 里的 `Electron.app`，系统层面的进程名与「关于 Electron」等位置改不掉，打包后才彻底。

## 运行

```bash
./scripts/hello switch fastapi     # 先把 :9080 指向某后端
./scripts/hello start electron     # 或：cd desktop/electron && ./run
./scripts/hello stop electron
```

首次运行会 `npm install`（含下载 Electron 二进制）并安装内嵌前端依赖；Angular 首次编译较慢，`./run` 最多等 60s。

## 构建 / 测试

```bash
./build      # npm install + 语法检查（node --check）
./test       # 壳层自测：真的打开窗口，自动导出一枚演示胶囊的三种格式并校验（需 :9080 后端 + 演示数据）
```

### 生产打包（未做）

出 `.app` / `.dmg` / `.exe` 需引入 `electron-builder`，把 `frontends/angular` 的构建产物随包分发；打包后页面不再有 dev server 的代理，壳需自己把 `/api/*` 转发到后端（如 `protocol.handle`），见路线图 M6。

## 验证记录

- 2026-11-27：`./build` 通过；`./test`（fastapi + PostgreSQL，演示胶囊 EXAM1225）PASS——预填、三种格式导出、导航后回读预填、查无此胶囊全部符合预期，PNG 目视检查卡片完整。
