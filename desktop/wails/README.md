# HelloTime Pro · Wails 桌面壳

把既有 Vue 前端（`frontends/vue3-ts`）**薄封装**进 **Wails v3** 桌面壳，不复制、不修改前端代码。属于 M6「桌面 APP」五壳之一（见 `docs/03-roadmap.md` M6）。壳层行为以 [`spec/desktop/shell.md`](../../spec/desktop/shell.md) 为准；壳自有窗口页面用规范资源 `spec/desktop/windows`，注入片段与出图库在本目录 `inject/`、`third_party/`（各壳自持一份）。

## 壳哲学

| 维度 | **Wails（本实现）** |
|---|---|
| 渲染引擎 | **系统 WebView**（macOS WKWebView / Win WebView2 / Linux WebKitGTK），同 Tauri |
| 壳层语言 | **Go**（呼应 `backends/gin`） |
| 产物 | 单个 Go 二进制，本机 ~15 MB |
| 壳窗口 ↔ 壳 | Wails 运行时 `Call.ByName("main.ShellService.<方法>")` → 绑定在 Service 上的 Go 方法 |
| 注入主窗口 | `ExecJS` 无返回值，片段跑完经 `Call.ByName("…PageResult")` 回传，Go 用 channel 按 id 等待 |
| 版本 | Wails **v3.1.0**（2026-11-01 正式版；v2 只支持单窗口，壳层功能需要多窗口） |

## 架构

所有窗口都从 Wails 的资源服务器加载（macOS 上是 `wails://localhost`），由 `main.go` 的 `assetHandler` 分流：

| 路径 | 去向 |
|---|---|
| `/__shell/*` | 壳自有窗口（导出对话框 / 关于本壳），来自 `spec/desktop/windows` 的拷贝 |
| `/wails/runtime.js` | Wails 运行时（页面调 Go 的入口） |
| 其余 | 反向代理到 Vue 的 Vite dev server（`./run` 拉起，端口 **7193**） |

两个不得不做的处理：

- **规范资源要拷贝**：Go 的 `//go:embed` 拒绝软链（`cannot embed irregular file`）也拒绝 `..` 路径（`invalid pattern syntax`）。`./build` 每次把规范资源 `spec/desktop/windows` 同步到本目录的 `spec-windows/`（gitignored）再编译——拷的是现成文件，源头只有 spec 一份。注入片段与出图库本就在本目录 `inject/`、`third_party/`（不叫 `vendor/`：那会让 Go 进入依赖 vendoring 模式）。
- **反代时往 HTML 里插运行时**：Wails 的 `ExecJS` 要等页面加载了 Wails 运行时、发出 `wails:runtime:ready` 才执行，Vue 页面自己不加载它。所以反代层在返回的 HTML 里插一行 `<script type="module" src="/wails/runtime.js">`——前端源码不动，只是壳在送达页面时加了料。

## 壳层功能

与其他四壳一致（壳自有窗口页面统一用 `spec/desktop/windows`）：

- **胶囊 → 导出胶囊…（⌘E / Ctrl+E）**：预填码（当前胶囊页 → 剪贴板 → 留空）→ 选 JSON / Markdown / 卡片图 PNG → 主窗口导航到该胶囊页 → 注入脚本在页面里取数据或出图 → Wails 原生保存框 → Go `os.WriteFile`。剪贴板用 Wails 的 `app.Clipboard.Text()`。
- **页面内入口**：胶囊详情页「复制胶囊码」旁多一个「导出胶囊」按钮，点击打开导出对话框。按钮的 class 照抄「复制胶囊码」按钮，随皮肤与明暗自动变化；前端重新渲染把它冲掉时由 `MutationObserver` 补回（契约 3.4）。本壳的做法：反代 HTML 时与 Wails 运行时一起插入 `/__shell/page-entry.js`（壳现场生成的模块）：通道函数用 `Call.ByName("main.ShellService.OpenExportFromPage")`（只接受 name 为 main 的窗口），再安装按钮。
- **关于本壳**：Wails / Go 版本、WebView、桥接方式、内嵌前端与版本、当前地址、平台。

**应用图标与名称**（契约 3.6）：图标 `spec/desktop/icon.png`，应用名 `HelloTime Pro -- Wails`。本壳做法：`application.Options` 的 `Name` 与 `Icon`（macOS 上即 NSApp 应用图标）；图标同样受 `go:embed` 限制，`./build` 把 `spec/desktop/icon.png` 拷成 gitignored 的 `spec-icon.png` 再嵌入。

## 运行

```bash
./scripts/hello switch fastapi   # 先把 :9080 指向某后端
./scripts/hello start wails      # 或：cd desktop/wails && ./run
./scripts/hello stop wails
```

本机 Go 1.21 即可：`go.mod` 要求 Go 1.26，首次构建时 Go 工具链自动下载（`GOTOOLCHAIN=auto`）。

## 构建 / 测试

```bash
./build      # 同步 spec/desktop/windows → go vet → go build（bin/hellotime-wails）
./test       # 壳层自测：真的打开窗口，自动导出一枚演示胶囊的三种格式并校验（需 :9080 后端 + 演示数据）
HELLO_DEBUG=1 ./run   # 打印资源服务器收到的每个请求
```

### 生产打包（未做）

需把 `frontends/vue3-ts` 的构建产物同样拷进模块目录并 `go:embed`，资源服务器改为直接供给静态文件并把 `/api/*` 转发到后端；`.app` 打包用 `wails3` CLI。见路线图 M6。

## 验证记录

- 2026-11-27：`./build` 通过；`./test`（fastapi + PostgreSQL，演示胶囊 EXAM1225）PASS，PNG 目视检查完整；`hello start wails` / `hello stop wails` 起停干净。
