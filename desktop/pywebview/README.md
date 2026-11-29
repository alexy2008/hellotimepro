# HelloTime Pro · pywebview 桌面壳

把既有 Solid 前端（`frontends/solid`）**薄封装**进 **pywebview** 桌面壳，不复制、不修改前端代码。属于 M6「桌面 APP」五壳之一（见 `docs/03-roadmap.md` M6）。壳层行为以 [`spec/desktop/shell.md`](../../spec/desktop/shell.md) 为准；壳自有窗口页面用规范资源 `spec/desktop/windows`，注入片段与出图库在本目录 `inject/`、`third_party/`（各壳自持一份）。

## 壳哲学

| 维度 | **pywebview（本实现）** |
|---|---|
| 渲染引擎 | **系统 WebView**（macOS WKWebView / Win WebView2 / Linux WebKitGTK 或 Qt） |
| 壳层语言 | **Python**（呼应 `backends/fastapi`） |
| 壳窗口 ↔ 壳 | **js_api**：把 Python 对象挂给窗口，页面里 `window.pywebview.api.<方法>()` 返回 Promise |
| 注入主窗口 | `evaluate_js` 带回调时会等 Promise 落定，Python 用 `threading.Event` 等回调 |
| 版本 | pywebview 6.2.1，Python 3.11+（uv 管理） |

## 架构

- **薄封装**：`./run` 在端口 **7194** 拉起 Solid 的 Vite dev server，主窗口直接加载它，只挂一个只有 `open_export` 方法的 js_api（`MainApi`，页面内按钮用）。
- **壳窗口页面**：`app.py` 起一个 `127.0.0.1` 随机端口的标准库 HTTP 服务，直接读仓库里的 `spec/desktop/windows`，在 HTML 里插入桥脚本 `shell-bridge.js`。Python 不编译，没有 `go:embed` 那样的限制，也不需要拷贝。
- **js_api 按窗口挂**：只有导出对话框和关于本壳两个窗口挂了 `ShellApi`，主窗口只有 `MainApi.open_export`——「只接受壳窗口调用」「主窗口只能打开导出框」都由构造保证。

## 壳层功能

与其他四壳一致（壳自有窗口页面统一用 `spec/desktop/windows`）：

- **胶囊 → 导出胶囊…**：预填码（当前胶囊页 → 剪贴板 → 留空）→ 选 JSON / Markdown / 卡片图 PNG → 主窗口导航到该胶囊页 → 注入脚本在页面里取数据或出图 → pywebview 原生保存框 → Python 写文件。
- **页面内入口**：胶囊详情页「复制胶囊码」旁多一个「导出胶囊」按钮，点击打开导出对话框。按钮的 class 照抄「复制胶囊码」按钮，随皮肤与明暗自动变化；前端重新渲染把它冲掉时由 `MutationObserver` 补回（契约 3.4）。本壳的做法：主窗口挂一个**只有 `open_export` 一个方法**的 js_api（`MainApi`）；每次 `events.loaded` 时 `evaluate_js` 注入通道函数与按钮。
- **关于本壳**：pywebview / Python 版本、WebView、桥接方式、内嵌前端与版本、当前地址、平台。

与其他壳的差异（都是 pywebview 本身的能力边界）：

- **没有菜单快捷键**：`MenuAction` 不支持 accelerator，⌘E 做不了，只能点菜单。
- **没有剪贴板 API**：macOS 用 pyobjc 的 `NSPasteboard`（pywebview 在 macOS 上本就依赖 pyobjc），Windows / Linux 走系统命令。
- **默认无痕**：pywebview 默认 `private_mode=True`，localStorage 不落盘，前端的登录态与皮肤设置每次启动都会丢；本壳显式关掉。
- **默认禁止选中文字**：`text_select` 默认 False，本壳显式打开，保持前端在浏览器里的行为。
- macOS 应用菜单名显示为 Python（未打包成 .app，没有自己的 bundle 名）。

**应用图标与名称**（契约 3.6）：图标 `spec/desktop/icon.png`，应用名 `HelloTime Pro -- pywebview`。本壳做法：`webview.start(icon=…)`（文档说只支持 GTK/QT，但 cocoa 实现里同样会设 NSApp 应用图标）；菜单栏名在 GUI 启动前改写主 bundle 的 `CFBundleName`，未打包时原本显示「Python」。系统登记的进程名仍是 `python3`。

## 运行

```bash
./scripts/hello switch fastapi     # 先把 :9080 指向某后端
./scripts/hello start pywebview    # 或：cd desktop/pywebview && ./run
./scripts/hello stop pywebview
```

## 构建 / 测试

```bash
./build      # uv sync + py_compile
./test       # 壳层自测：真的打开窗口，自动导出一枚演示胶囊的三种格式并校验（需 :9080 后端 + 演示数据）
```

### 生产打包（未做）

出独立 `.app` / `.exe` 需 PyInstaller 等工具，并把 `spec/desktop/windows`、本目录的 `inject/`、`third_party/` 与被内嵌前端的构建产物一并带上；打包后页面不再有 Vite 代理，壳需自己把 `/api/*` 转发到后端。见路线图 M6。

## 验证记录

- 2026-11-27：`./build` 通过；`./test`（fastapi + PostgreSQL，演示胶囊 EXAM1225）PASS，PNG 目视检查完整。
