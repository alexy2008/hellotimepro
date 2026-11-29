# HelloTime Pro Deno desktop 桌面端技术手册与代码导读

本文面向熟悉 Web 前端、但没接触过 **Deno desktop** 的读者。读完后你应能回答：

- `deno desktop` 的「Deno 运行时 + BrowserWindow + bindings」模型是什么。
- 一个实验性 API 的文档、类型声明和实际行为不一致时，怎么摸清它的边界。
- 本壳为了绕开运行时限制做了哪些适配。

> 重要前提：**本桌面端不含任何业务 UI**。主窗口里就是 `frontends/svelte`，其导读见 `frontends/svelte/TECHNICAL_GUIDE.md`。本文只讲壳。

## 1. 定位

M6「桌面 APP」五壳之一：Electron → angular、Tauri → react-ts、Wails → vue3-ts、pywebview → solid、**Deno desktop → svelte**。壳层功能的契约是 `spec/desktop/shell.md`；壳自有窗口页面统一用 `spec/desktop/windows`，注入片段各壳自持一份（`inject/`），各壳实现 `window.shellBridge`。

Deno desktop 是 Deno 2.9（2026-06）引入的实验性功能，本壳在五壳里排最后，作为「前沿观察」。它独有的教学点：同一份代码一个参数就能在系统 WebView（Tauri 式）与自带 Chromium（Electron 式）之间切换。

## 2. 模型（最少必要）

- **`deno desktop main.ts`**：类型检查 + 打包，产出 `.app`（macOS），**不运行**。权限在打包时烘焙。
- **启动窗口**：程序启动时自动开一个窗口，`Deno.serve` 就绪后运行时把它导航到本服务根路径。第一个 `new Deno.BrowserWindow()` 会接管这个窗口，之后每次 `new` 开一个新窗口。
- **BrowserWindow**：`navigate(url)`、`executeJs(code)`、`bind(name, asyncFn)`、`setApplicationMenu(menu)`、`close()`、`focus()`，事件有 `close`、`menuclick` 等。
- **bindings**：`win.bind("x", async (...args) => …)` 后，该窗口里的页面有 `bindings.x(...)`，返回 Promise。绑定按窗口区分；参数与返回值走 JSON。
- **菜单**：按窗口设置；`{ item: { label, id, accelerator, enabled } }`、`{ submenu: { label, items } }`、`"separator"`、`{ role: { role } }`；有 id 的项点击时在该窗口上触发 `menuclick`。macOS 上第一个子菜单就是应用菜单。

## 3. 摸清边界：样机实测

官方文档没有完整的类型参考，`deno types` 里也没有桌面 API。做法是：

1. 故意写错类型（如 `const x: number = win.executeJs`），让 `deno desktop` 的类型检查把真实签名报出来；
2. 写最小样机打包运行，逐项打印结果。

实测结论（2.9.8，webview 后端）：

| 项 | 结果 |
|---|---|
| `executeJs` 返回同步值 | 返回 `{ ok: true, value }` 信封（类型声明写的是直接返回值） |
| `executeJs` 返回 Promise | `{ ok: false, value: "…unsupported type" }`，不会等 |
| 脚本抛错 | `{ ok: false, value: "A JavaScript exception occurred" }` |
| 外部来源页面上的 `bindings` | 有；在 `<head>` 内联脚本里 `typeof bindings === "function"`，即先于页面脚本就位 |
| 在 A 窗口的绑定调用未返回时让主窗口导航 | 新页面之后经 `bindings` 回传的结果送不回来，调用方永远等待 |
| 原生保存框、剪贴板 | 无 API |
| 注入大段脚本后立刻再执行一次（出图片段） | 结果经常回传不回来；中间插一次同步检查后稳定通过 |
| 从 `.app` 启动时调 `pbpaste` | 环境里没有 UTF-8 区域设置，中文输出成乱码 |
| 主窗口被对话框遮住时跑依赖定时器的片段 | 经常跑不完；导出期间把主窗口带到前台后稳定 |
| 在绑定调用里对主窗口 `focus()` | 与在绑定调用里导航一样，之后的回传会丢；要放到绑定调用之外 |

## 4. 主窗口注入与结果回传

```text
TS：id = 自增；pending.set(id, resolve)
    exec("(...片段...)(参数)，跑完调 bindings.pageResult(id, ok, value)；return 0")   // 同步部分立刻返回 0
    Promise.race([等 pageResult, 超时])
页面：片段 Promise 结束 → bindings.pageResult(...) → 主窗口上绑定的 pageResult 按 id resolve
```

`exec()` 兼容两种返回形态，并加 3 秒超时（页面加载中时 `executeJs` 可能迟迟不返回）。

## 5. prepare 为什么拆成两步

导出时要让主窗口导航到胶囊页。若导航发生在导出对话框的 `prepare` 绑定调用**还没返回**的时候，新页面的 `bindings.pageResult` 回传就卡死（第 3 节最后一条）。同样的导航放在绑定调用之外则一切正常。所以：

- `prepareStart(code, format)`：登记任务、`setTimeout` 把真正的工作排到绑定调用之外，立即返回任务号；
- `preparePoll(id)`：有结果就返回，没有返回 null；
- `shell-bridge.js` 的 `prepare()` 每 200ms 轮询一次，对规范的 `export.js` 而言仍是一个返回结果的 Promise——规范资源不用为这个壳改。

## 6. 平台缺口的补法

- **保存框**：macOS 上 `osascript -e 'POSIX path of (choose file name …)'` 弹的就是系统 NSSavePanel，取消时以非 0 退出；其他平台直接存到「下载」目录，重名加序号。
- **剪贴板**：`Deno.Command` 调 `pbpaste` / PowerShell `Get-Clipboard` / `wl-paste`、`xclip`。
- 两者都需要打包时给 `--allow-run`。

## 7. 目录与运行

```text
desktop/deno-desktop/
├── run / build / test   # 启动（先打包）/ 打包 / 壳层自测
├── main.ts              # 全部壳逻辑：Deno.serve、主窗口注入、绑定、菜单、自测
├── shell-bridge.js      # 壳窗口的 shellBridge（包装 bindings，prepare 轮询）
└── bin/                 # 打包产物 HelloTime Pro -- Deno desktop.app（gitignored）
```

打包时 `--include` 嵌入 `../../spec/desktop/windows`、`inject`、`third_party`、`shell-bridge.js` 和 `../../frontends/svelte/package.json`（关于窗显示前端版本），运行时用 `new URL(…, import.meta.url)` 按相对路径读取。`--output "bin/HelloTime Pro -- Deno desktop"` 不写扩展名，macOS 上会自动补 `.app`。

## 8. 验证

- `./build`：类型检查 + 打包。
- `./test`：真的打开窗口，自动跑「预填 → 三种格式导出 → 回读预填 → 查无此胶囊」并校验产物。
- 未覆盖：鼠标点击、osascript 保存面板、CEF 后端、Windows / Linux。
