# HelloTime Pro · Deno desktop 桌面壳

把既有 Svelte 前端（`frontends/svelte`）**薄封装**进 **Deno desktop**（Deno 2.9 的 `deno desktop`，**实验性**），不复制、不修改前端代码。属于 M6「桌面 APP」五壳之一（见 `docs/03-roadmap.md` M6）。壳层行为以 [`spec/desktop/shell.md`](../../spec/desktop/shell.md) 为准；壳自有窗口页面用规范资源 `spec/desktop/windows`，注入片段与出图库在本目录 `inject/`、`third_party/`（各壳自持一份）。

## 壳哲学

| 维度 | **Deno desktop（本实现）** |
|---|---|
| 渲染引擎 | 默认 **webview 后端**（系统 WebView，macOS WKWebView）；`ENGINE=cef ./build` 换**自带 Chromium**——五壳里唯一能一参切换两种引擎路线的 |
| 壳层语言 | **TypeScript**，运行时就是 Deno |
| 产物 | `.app`（本机 webview 后端 ~65 MB） |
| 壳窗口 ↔ 壳 | `win.bind(name, async fn)`，页面里 `bindings.name(...)` 返回 Promise；`bindings` 在任何来源的页面、页面脚本运行前就已就位 |
| 注入主窗口 | `executeJs` 只能同步取值，异步结果经主窗口上的 `bindings.pageResult` 回传 |
| 版本 | Deno 2.9.8（`brew install deno`），laufey webview 后端 0.7.0 |

## 架构

- **`deno desktop` 只打包不运行**：`./run` 先 `./build` 打出 `bin/HelloTime Pro -- Deno desktop.app`，再启动里面的可执行文件。权限在打包时烘焙进二进制（`--allow-net/read/write/env/run`），运行时没有权限提示。
- **主窗口**：运行时会在 `Deno.serve` 就绪后把启动窗口导航到本服务根路径（会覆盖更早的 `navigate`），所以根路径 302 到 Svelte 的 Vite dev server（端口 **7195**）。
- **壳窗口页面**：同一个 `Deno.serve` 供给 `spec/desktop/windows`（打包时 `--include ../../spec/desktop/windows` 嵌进二进制），在 HTML 里插入桥脚本 `shell-bridge.js`。

## 壳层功能

与其他四壳一致（壳自有窗口页面统一用 `spec/desktop/windows`）：

- **胶囊 → 导出胶囊…（⌘E / Ctrl+E）**：预填码 → 选 JSON / Markdown / 卡片图 PNG → 主窗口导航到该胶囊页 → 注入脚本在页面里取数据或出图 → 保存 → `Deno.writeFile`。
- **页面内入口**：胶囊详情页「复制胶囊码」旁多一个「导出胶囊」按钮，点击打开导出对话框。按钮的 class 照抄「复制胶囊码」按钮，随皮肤与明暗自动变化；前端重新渲染把它冲掉时由 `MutationObserver` 补回（契约 3.4）。本壳的做法：主窗口 `bind("openExport")`；每次 `load` 事件时 `executeJs` 注入通道函数与按钮（导出时导航完成后再补装一次，脚本幂等）。
- **关于本壳**：Deno / TypeScript / V8 版本、后端与引擎、桥接方式、内嵌前端与版本、当前地址、平台。

## 实验性 API 的缺口（实测于 2.9.8）

| 缺口 | 本壳的处理 |
|---|---|
| 没有原生文件对话框 | macOS 借 `osascript` 的 `choose file name` 弹系统 NSSavePanel；其他平台直接存到「下载」目录（重名加序号） |
| 没有剪贴板 API（Deno 侧） | `pbpaste` / PowerShell `Get-Clipboard` / `wl-paste`、`xclip` |
| `executeJs` 遇到 Promise 报「不支持的类型」；类型声明说直接返回值，实际返回 `{ ok, value }` 信封 | 只同步取值，两种形态都认；异步结果走 `bindings.pageResult` |
| 主窗口若在**另一个窗口的绑定调用尚未返回时**导航，新页面经 `bindings` 回传的结果送不回来（卡死） | `prepare` 拆成 `prepareStart`（立即返回任务号）+ `preparePoll`（轮询），导航与取数在绑定调用之外进行；`shell-bridge.js` 再包回统一的 `prepare()` |
| 页面加载中 `executeJs` 可能迟迟不返回 | 每次调用加 3 秒超时 |
| 注入 20KB 的出图库后立刻发出出图片段，结果经常回传不回来（原因未查明） | 注入后先同步检查 `typeof window.htmlToImage`，再出图 |
| 从 `.app` 启动时没有 UTF-8 区域设置，`pbpaste` 读出的中文是乱码 | 调用系统命令时显式设置 `LANG` / `LC_ALL=en_US.UTF-8` |
| 主窗口在对话框后面时，页面里依赖定时器的片段经常跑不完（推测是 WebKit 对被遮挡页面的定时器节流） | 导出期间先 `main.focus()`，完事再把对话框带回前台；`focus()` 同样要放在绑定调用之外，否则之后的回传会丢 |
| webview 后端没有 DevTools | 调试时 `ENGINE=cef ./build` |

**应用图标与名称**（契约 3.6）：图标 `spec/desktop/icon.png`，应用名 `HelloTime Pro -- Deno desktop`。本壳做法：打包时 `--icon ../../spec/desktop/icon.png`，`--output "bin/HelloTime Pro -- Deno desktop"`——`.app` 名与 `CFBundleName` 即应用名；窗口标题与应用菜单标题同名。

## 运行

```bash
./scripts/hello switch fastapi        # 先把 :9080 指向某后端
./scripts/hello start deno-desktop    # 或：cd desktop/deno-desktop && ./run（别名 deno）
./scripts/hello stop deno-desktop
```

## 构建 / 测试

```bash
./build                 # deno desktop 类型检查并打包 bin/HelloTime-Deno.app
ENGINE=cef ./build      # 换自带 Chromium 后端（首次下载 CEF，约数百 MB）
./test                  # 壳层自测：真的打开窗口，自动导出一枚演示胶囊的三种格式并校验（需 :9080 后端 + 演示数据）
HELLO_DEBUG=1 ./run     # 打印探测、打开窗口、prepare 等调试信息
```

目前 `./run` 只处理 macOS 的 `.app` 结构；Windows / Linux 的产物形态不同，未验证。

## 验证记录

- 2026-11-27：`./build` 通过；`./test`（fastapi + PostgreSQL，演示胶囊 EXAM1225，webview 后端）PASS，PNG 目视检查完整。CEF 后端未测。
