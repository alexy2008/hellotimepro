# HelloTime Pro · 五个桌面 APP 壳全面对比

> 对比对象：M6「桌面 APP」的 5 个 Web 薄壳，**5/5 已落地并通过壳层自测**（2026-11-27）：
> **Electron**（内嵌 Angular）· **Tauri**（内嵌 React）· **Wails**（内嵌 Vue）·
> **pywebview**（内嵌 Solid）· **Deno desktop**（内嵌 Svelte，实验性）。
> 姊妹篇：Web 前端对比见 [`frontend-comparison.md`](frontend-comparison.md)；移动端对比见
> [`mobile-comparison.md`](mobile-comparison.md)；各壳深度导读见其 `README.md` / `TECHNICAL_GUIDE.md`；
> 壳层契约见 [`spec/desktop/shell.md`](../spec/desktop/shell.md)，壳自有窗口的规范页面见 [`spec/desktop/windows/`](../spec/desktop/windows/)。
>
> M5 时期用原生 UI 复刻 Web 界面的四个桌面端（swiftui / flutter / qt-pyside / winui3）已于
> 2026-11-27 废弃，见文末「附：废弃的 M5 原生端」。

---

## 0. 这篇文章怎么读

五个壳**一行业务 UI 都没写，也不改被内嵌前端一行代码**。窗口里就是本项目现成的五个 Web 前端，
每个壳嵌一个；壳只做三件事：开窗口、装原生菜单、提供网页做不到的能力。为了让对比有分量，
五壳做的是**同一组壳层功能**：

- **导出胶囊**：对话框预填胶囊码（当前胶囊页 → 剪贴板 → 留空），选 JSON / Markdown / 卡片图 PNG，
  主窗口导航到该胶囊页，壳往页面里注入脚本取数据或出图，弹原生保存框写文件。
- **页面内入口**：在胶囊详情页「复制胶囊码」旁注入一个「导出胶囊」按钮，样式照抄前端按钮、随皮肤变化。
- **关于本壳**：只展示壳这一层的技术信息（前端与后端技术栈由前端自己的关于页展示）。

功能的行为、导出文件格式、桥接口与自测协议写在契约 `spec/desktop/shell.md` 里；导出对话框与关于窗的页面作为规范资源放在 `spec/desktop/windows/`，五壳原样使用，每个壳只需实现一个 `window.shellBridge`。这和五个前端共用 `spec/styles` 是同一个规矩：要对比的各自实现，不对比的统一。往主窗口注入的几个小片段（探测、取数、出图、页面内按钮，约 140 行）和出图库则由各壳**自持一份**（`inject/`、`third_party/`），内容相同，接受这点重复以换取每个壳目录自成一体。
于是**界面完全一样，差异全部落在壳层代码**——这就是本文的对比对象。

- 想快速选型：看 §1 一览 与 §12「该读哪一个」。
- 想理解共同骨架：看 §2。
- 想看真正拉开差距的地方：§4（桥怎么注入）、§5（注入后结果怎么拿回来）、§6（原生能力缺口）、§7（往不属于自己的页面里长期驻留一个按钮）。

---

## 1. 五壳一览

| | electron | tauri | wails | pywebview | deno-desktop |
|---|---|---|---|---|---|
| 内嵌前端（端口） | angular（7190） | react-ts（7191） | vue3-ts（7193） | solid（7194） | svelte（7195） |
| 渲染引擎 | **自带 Chromium** | 系统 WebView | 系统 WebView | 系统 WebView | 系统 WebView，`--backend cef` 换自带 Chromium |
| 壳语言 | Node.js | Rust | Go | Python | TypeScript（Deno） |
| 呼应的后端 | nest | axum | gin | fastapi | — |
| 框架版本 | Electron 33.4 | Tauri 2.11 | Wails v3.1.0 | pywebview 6.2.1 | Deno 2.9.8（实验性） |
| 壳窗口 ↔ 壳 | IPC | command（IPC） | 同源 HTTP（Wails 运行时） | js_api | bindings |
| 注入主窗口能否直接等 Promise | ✅ | ❌ 经桥回传 | ❌ 经桥回传 | ✅（带回调） | ❌ 经桥回传 |
| 菜单快捷键 | ✅ | ✅ | ✅ | ❌ | ✅ |
| 原生保存框 / 剪贴板 | ✅ / ✅ | 插件 / 插件 | ✅ / ✅ | ✅ / ❌ | ❌ / ❌ |
| 壳层代码 | 354 行 | 508 行 | 654 行 | 392 行 | 448 行 |
| 本机体积参考 | Electron 运行时 242 MB | debug 二进制 35 MB | 二进制 15 MB | 不打包 | `.app` 65 MB |

体积一行口径不同，只作量级参考：Electron 是 `node_modules/electron/dist` 的运行时大小；Tauri 是
未优化的 debug 构建；Wails 是 dev 用二进制；Deno 是 webview 后端打出的 `.app`；五壳都还没做正式安装包。

---

## 2. 共同骨架：薄封装 + 统一的壳层契约

```text
            ┌──────────── 主窗口 ────────────┐        ┌──── 壳自有窗口 ────┐
            │  被内嵌前端（dev server 或反代）  │        │ export / about.html │
            │  /api → :9080（前端自己的代理）    │        │ window.shellBridge  │
            └──────────────▲─────────────────┘        └─────────┬──────────┘
                           │ 注入片段（probe / fetch / render）      │ 桥（各壳不同）
                           │                                        ▼
                           └──────────────── 壳（各自语言）◄─────────┘
                                   导航主窗口、取回结果、原生保存框、写文件
```

几条五壳共守的约定（契约第 2、3 节）：

1. **前端零改动、不依赖壳**。M5 时 React / Svelte 为壳加的感知代码已删除；主窗口里壳只放一个「打开导出对话框」的通道，供壳自己注入的页面内按钮使用（§7）。
2. **只靠 spec 钩子读页面**。注入片段只读 `spec/ui/testids.md` 规定的 `capsule-detail` / `sealed-receipt` /
   `detail-not-found` / `create-title` 等，与 UI 冒烟测试看前端的视角相同——把前端当黑盒。
3. **壳层不发网络请求**。主窗口导航到胶囊页后，页面同源 `fetch('/api/v1/capsules/<code>')`（公开接口，
   不涉鉴权）即可；所以 Tauri 不需要 reqwest，各壳也都不用管后端地址。
4. **整页导航**。壳把主窗口加载到 `<前端源>/capsules/<code>`，不去推各前端路由的内部 API；登录态由前端
   用自己的 refresh token 恢复。若主窗口停在创建页且有未封存内容，对话框先提醒再导航。
5. **不做「导出我的全部胶囊」**。access token 只在前端内存里，壳自行 refresh 会轮换令牌把用户登出。

---

## 3. 渲染引擎：自带，还是借

| 路线 | 壳 | 得到 | 付出 |
|---|---|---|---|
| 自带 Chromium | Electron | 所有平台渲染一致，DevTools 完整 | 运行时两百多 MB |
| 借系统 WebView | Tauri、Wails、pywebview、Deno desktop（默认） | 体积小，跟随系统更新 | 各平台引擎不同（macOS WKWebView / Windows WebView2 / Linux WebKitGTK），要分别验证 |
| 一参切换 | Deno desktop | `--backend webview` 与 `--backend cef` 用同一份代码 | 实验性，CEF 后端本项目未测 |

「借系统 WebView」的代价在本项目里真实出现过：卡片图在 Chromium（Electron）下正常，到了 WKWebView
下就整体右移被裁（§9）。四个 WebKit 系壳的卡片图里，作者头像与昵称也略有重叠，Chromium 下没有。

---

## 4. 壳窗口的页面从哪来，桥怎么注入

五壳的壳窗口用的是同一份 `spec/desktop/windows/*.html`，但「把页面送进窗口」和「让页面先拿到
`window.shellBridge`」各有各的办法：

| 壳 | 页面来源 | 桥的注入方式 | 桥的底层 |
|---|---|---|---|
| Electron | `loadFile` 直接读仓库文件 | preload + `contextBridge` | `ipcRenderer.invoke` → `ipcMain.handle` |
| Tauri | 自定义协议 `shell://`，`include_bytes!` 编译期嵌入 | `initialization_script` | `invoke` → `#[tauri::command]` |
| Wails | 自写资源服务器 handler，`go:embed` 嵌入（构建时先拷贝） | handler 往 HTML 插 `<script>` | `Call.ByName` → `/wails/runtime` → Go Service 方法 |
| pywebview | 自起 127.0.0.1 标准库 HTTP 服务，直读仓库 | 服务往 HTML 插 `<script>` | 等 `pywebviewready` 后调 `window.pywebview.api` |
| Deno desktop | `Deno.serve`，打包时 `--include` 嵌入 | `Deno.serve` 往 HTML 插 `<script>` | `bindings.<名>()` → `win.bind` |

值得注意的两点：

- **「能不能引用仓库外的文件」由语言工具链决定**。Rust 的 `include_bytes!`、Deno 的 `--include` 可以直接
  引用 `../../spec/desktop/windows`；Go 的 `go:embed` 拒绝软链（`cannot embed irregular file`）也拒绝 `..` 路径
  （`invalid pattern syntax`），Wails 只能在 `./build` 里把 `spec/desktop/windows` 同步进模块目录（gitignored）。
  拷的是每次构建时的现成文件，源头仍只有 spec 一份。各壳自持的 `inject/`、`third_party/` 在壳目录内，不受影响——
  只是 Wails 那份不能叫 `vendor/`（Go 模块里它会触发依赖 vendoring 模式，编译失败），五壳统一改叫 `third_party/`。
- **「只接受壳窗口调用」的实现**。Electron 校验 IPC 来源窗口；Tauri / Wails 校验窗口 label / name，
  Tauri 另需 capabilities 按远程来源放行 `shell://`；pywebview 和 Deno desktop 的桥按窗口挂载，
  主窗口只挂一个只能「打开导出对话框」的方法，由构造保证。

---

## 5. 注入主窗口：结果怎么拿回来

导出时壳要在**主窗口**（被内嵌前端）里跑三个片段：探测当前页（probe）、取胶囊数据（fetch，异步）、
把卡片转 PNG（render，异步）。分歧在「执行脚本的 API 能不能把 Promise 的结果交回来」：

| 壳 | 执行 API | 能否等 Promise | 本项目做法 |
|---|---|---|---|
| Electron | `webContents.executeJavaScript` | ✅ | 直接 `await` |
| pywebview | `evaluate_js(script, callback)` | ✅（必须带回调） | 回调里 `threading.Event.set()`；结果包成永不 reject 的信封 |
| Tauri | `WebviewWindow::eval` | ❌ 无返回值 | 片段跑完调 `invoke("page_result")`，Rust 用 oneshot 按 id 等待 |
| Wails | `WebviewWindow.ExecJS` | ❌ 无返回值 | 片段跑完 `import('/wails/runtime.js')` 后 `Call.ByName(PageResult)`，Go 用 channel 等待 |
| Deno desktop | `BrowserWindow.executeJs` | ❌ 只能同步取值 | 片段跑完调 `bindings.pageResult(...)`，TS 用 Map + Promise 等待 |

三个「回传」式的壳，都需要**主窗口的页面里也能调到壳**——这又把它们推向不同的地方：

- **Tauri**：`tauri.conf.json` 开 `withGlobalTauri`，页面上有 `window.__TAURI__`；主窗口加 `core:default` 能力。
- **Wails**：运行时调用走同源 HTTP，主窗口页面必须与 Wails 资源服务器同源，并且加载过 Wails 运行时——
  而且 `ExecJS` **要等页面发出 `wails:runtime:ready` 才会执行**（之前的全部排队）。所以 Wails 的主窗口不能直接
  加载 Vite，而是经壳的资源服务器反代，反代时往 HTML 里插一行 `/wails/runtime.js`。这是五壳里改动最深的一处。
- **Deno desktop**：`bindings` 在任何来源的页面、页面脚本运行前就已就位，主窗口 `bind("pageResult")` 即可。

---

## 6. 原生能力与缺口

| 能力 | electron | tauri | wails | pywebview | deno-desktop |
|---|---|---|---|---|---|
| 保存框 | `dialog.showSaveDialog` | `tauri-plugin-dialog` | `app.Dialog.SaveFile()` | `create_file_dialog(SAVE)` | ❌ 无 API：macOS 借 `osascript` 弹 NSSavePanel，其他平台直接存「下载」 |
| 读剪贴板 | `clipboard.readText()` | `tauri-plugin-clipboard-manager` | `app.Clipboard.Text()` | ❌ 无 API：macOS 用 pyobjc `NSPasteboard`，其他平台系统命令 | ❌ 无 API：`pbpaste` / PowerShell / `wl-paste` |
| 菜单快捷键 ⌘E | ✅ | ✅ | ✅ | ❌（`MenuAction` 无快捷键参数） | ✅ |
| macOS 编辑菜单 | 需手动加 `editMenu`，否则输入框 ⌘V 失效 | 需手动加 | 需手动加 `EditMenu` 角色 | 默认自带 | 需手动加；且菜单按窗口设置，壳窗口也要设 |
| 写文件 | Node `fs` | `std::fs` | `os.WriteFile` | `Path.write_bytes` | `Deno.writeFile` |
| 应用图标（契约 3.6） | `app.dock.setIcon` | `tauri icon` 生成图标集 | `Options.Icon`（需先拷进模块） | `webview.start(icon=)` | 打包 `--icon` |
| 应用名 `HelloTime Pro -- 壳名` | `app.setName`，开发时进程名仍是 Electron | `productName` | `Options.Name` | 启动前改写 bundle 的 `CFBundleName`，进程名仍是 python3 | `.app` 名即应用名 |

越成熟的框架缺口越少：Electron、Wails 原生就有；Tauri 有官方插件；pywebview 与 Deno desktop 要借平台 API
或系统命令补。Deno desktop 补洞需要 `--allow-run`，而且权限是打包时烘焙进二进制的。

---

## 7. 页面内入口：往不属于自己的 SPA 里驻留一个按钮

壳在胶囊详情页「复制胶囊码」旁边插一个「导出胶囊」按钮（契约 3.4），点击打开导出对话框。前端源码一行不动，
按钮却要看起来像前端自己的、并且在前端反复重新渲染时活下来。注入脚本 `inject/export-button.js`
五壳各持一份（内容相同），三件事：

1. **样式不自带，照抄邻居**：按钮的 `class` 复制自 `copy-code` 按钮，图标 `<svg>` 的 `class` 复制自它的图标。
   五个前端都按 2.0 原型用 `btn btn--ghost` 与 `.ic`，皮肤规则在 `spec/styles` 里按 `:root[data-skin]` 区分——
   所以按钮在时笺 / 琥珀、亮 / 暗之间自动切换，壳里没有一个颜色值。
2. **被冲掉就补回**：切换胶囊、到点开启、切换皮肤都会让前端重渲染这块 DOM。脚本用 `MutationObserver` 观察整页，
   下一帧检查按钮是否还紧跟在 `copy-code` 之后，不在就补回；按钮带 `data-shell="export"`，不占用任何 testid。
3. **出图时排除自己**：卡片图用 html-to-image 的 `filter` 跳过 `data-shell` 节点，导出的图里没有这个按钮。

分歧在两处——**什么时候注入**（每次整页加载后都要重装观察者）和**点击怎么通知壳**（主窗口要有一条只能
「打开导出对话框」的通道，契约 5.1）：

| 壳 | 注入时机 | 主窗口通道 |
|---|---|---|
| Electron | `did-finish-load` 后 `executeJavaScript` | 主窗口新增极小 preload，只暴露一个函数，`ipcRenderer.send` |
| Tauri | `Builder::on_page_load`（Finished）后 `eval` | `invoke("page_open_export")`，命令里校验 label 为 main |
| Wails | 反代 HTML 时与运行时一起插入 `/__shell/page-entry.js` | `Call.ByName("main.ShellService.OpenExportFromPage")`，校验 name 为 main |
| pywebview | `events.loaded` 时 `evaluate_js` | 主窗口挂只有 `open_export` 一个方法的 js_api |
| Deno desktop | `load` 事件时 `executeJs`，导出导航后再补装一次 | `bind("openExport")` |

原来 Electron 和 pywebview 的主窗口完全没有桥；为了这个按钮，各开了一条最窄的口子。

验证上，自测协议多了一步 `entry`：壳在主窗口确认按钮存在、类名与 `copy-code` 相同，模拟点击并确认通道被调用。
另在浏览器里对 React 前端目视检查过时笺 / 琥珀、亮 / 暗四种组合，以及切换皮肤、SPA 内跳到另一枚胶囊后按钮被补回且唯一。

## 8. 默认行为陷阱

薄封装的目标是「前端在壳里和在浏览器里一样」。以下默认行为会破坏这一点，都已显式改掉：

| 壳 | 默认行为 | 后果 | 处理 |
|---|---|---|---|
| pywebview | `private_mode=True` | localStorage 不落盘，登录态与皮肤每次启动都丢 | `webview.start(private_mode=False)` |
| pywebview | `text_select=False` | 页面文字不能选中 | 每个窗口 `text_select=True` |
| Electron / Tauri / Wails / Deno | macOS 上没有编辑菜单 | 输入框里 ⌘C / ⌘V 无效 | 手动加编辑菜单 |
| Deno desktop | 启动窗口在 `Deno.serve` 就绪后被导航到本地服务 | 覆盖掉更早的 `navigate` | 根路径 302 到前端 |
| Electron（Angular） | 前端自己的 `./run` 会改写 `proxy.conf.local.json` | 前端目录出现改动 | 壳把代理配置生成到自己目录，`--proxy-config` 指过去 |

---

## 9. 卡片图：同一个库，五种引擎

卡片图用 html-to-image 把 `[data-testid=capsule-detail]` 克隆进 SVG 再栅格化，五壳各自的
`inject/render-card.js` 内容相同（契约 7.3 记录了下面这些坑）。踩过三个坑：

1. **正文空白**：克隆里的 CSS 入场动画从第一帧重播，2.0 皮肤信纸展开、逐段淡入的第一帧是透明的。
   出图期间临时插入 `animation:none; transition:none`，出完移除。
2. **邮戳黑块**：琥珀皮肤的邮戳是内联 SVG，`fill/stroke` 来自皮肤类选择器，克隆后丢失。出图期间把计算值
   写成内联样式再还原。
3. **右侧被裁（只在 WKWebView 下出现）**：React 的 `.wrap--narrow` 靠 `margin: auto` 居中，克隆时被固化成像素
   外边距，整体右移出画布。给克隆根节点传 `style: { margin: "0" }`。

第 3 条是「借系统 WebView」的直接代价：Electron 一个壳测过就以为没问题，换到 Tauri 才现形。

---

## 10. 构建、运行与产物

| 壳 | `./build` 做什么 | `./run` 做什么 | 首次成本 |
|---|---|---|---|
| electron | 语法检查 | 拉起 `ng serve`（7190）→ `npx electron .` | 下载 Electron；Angular 首次编译较慢（最多等 60s） |
| tauri | `cargo check` | 拉起 Vite（7191）→ `tauri dev` | 编译约 400 个 crate，数分钟 |
| wails | 同步 shared → `go vet` → `go build` | 先 build → 拉起 Vite（7193）→ 运行二进制 | `go.mod` 要求 Go 1.26，本机 1.21 由 `GOTOOLCHAIN=auto` 自动下载 |
| pywebview | `uv sync` + `py_compile` | 拉起 Vite（7194）→ `uv run python app.py` | 安装 pyobjc 等依赖 |
| deno-desktop | `deno desktop` 类型检查并打 `.app` | 先 build（`deno desktop` 只打包不运行）→ 拉起 Vite（7195）→ 运行 `.app` 内的可执行文件 | 下载运行时与 laufey webview 后端 |

五壳都有 `./test`：以 `HELLO_SELFTEST_CODE` / `HELLO_SELFTEST_OUT` 启动，导出对话框以自测模式运行，
依次导出三种格式（壳直接写文件、不弹保存框），回读预填应得到当前胶囊页的码，再试一枚不存在的码应得
notfound，最后校验产物。覆盖除鼠标点击与原生保存框之外的整条链路。

生产打包五壳都还没做。届时要额外解决的共同问题：打包后页面不再经过前端 dev server，**相对路径 `/api` 无处
可去**，每个壳都得自己把 `/api/*` 转发到后端（Electron `protocol.handle`、Tauri 自定义协议、Wails 资源服务器、
pywebview 内置服务、Deno `Deno.serve`）。

---

## 11. 每壳撞过的墙

- **electron**：macOS 上不加编辑菜单，对话框输入框里粘贴不了；Angular 的 dev server 由壳直接拉起，
  绕开前端 `./run` 对代理配置文件的改写。
- **tauri**：壳窗口页面不在前端 dev server 上，只能走自定义协议；自定义协议对 Tauri 来说是远程来源，
  要在 capabilities 里按 URL 放行，`invoke` 才可用；`eval` 无返回值，回传要靠 `withGlobalTauri`。
- **wails**：`go:embed` 拒绝软链与 `..`；`ExecJS` 等运行时就绪才执行，导致第一版自测一直「主页面不可探测」——
  加了请求日志才发现页面从未请求过 `/wails/runtime.js`；窗口对象没有读取当前 URL 的方法，关于窗改用页面探测。
- **pywebview**：`evaluate_js` 不带回调时不等 Promise；回调路径里 reject 的错误也当结果传回，要包信封；
  默认无痕与禁止选中；菜单无快捷键。
- **deno-desktop**（实验性，问题最多）：
  - 官方没有完整类型参考，`deno types` 里也没有桌面 API；靠故意写错类型让 `deno desktop` 的类型检查报出真实签名，
    再写最小样机逐项实测。
  - `executeJs` 实际返回 `{ ok, value }` 信封（与类型声明不符），遇到 Promise 报「不支持的类型」。
  - `--output` 不写扩展名时 macOS 自动补 `.app`，写了会变成 `.app.app`。
  - 注入 20KB 的出图库后立刻发出出图片段，结果经常回传不回来；中间插一次同步检查后稳定通过（原因未查明）。
  - 从 `.app` 启动时没有 UTF-8 区域设置，`pbpaste` 读出的中文是乱码，调用时要显式设置 `LANG`。
  - 主窗口在导出对话框后面时，页面里依赖定时器的片段（出图前的等待、入口检查）经常跑不完，推测是 WebKit 对被遮挡
    页面的定时器节流；导出期间把主窗口带到前台后稳定通过。而且这个 `focus()` 也必须放在绑定调用之外——在绑定调用里
    执行，之后的回传同样会丢，与「绑定未返回时导航」是同一类限制。
  - **最难查的一个**：主窗口若在另一个窗口的绑定调用尚未返回时导航，新页面经 `bindings` 回传的结果送不回来，
    调用方永远等待。同样的导航放在顶层执行则正常。解法是把 `prepare` 拆成 `prepareStart`（立即返回任务号）+
    `preparePoll`（轮询），由桥适配层包回统一的 `prepare()`，规范页面 `export.js` 不用改。

---

## 12. 代码量与「该读哪一个」

| 壳 | 壳层代码 | 构成 |
|---|---|---|
| electron | **354** | main.cjs 327 + main-preload.cjs 8 + shell-preload.cjs 19 |
| pywebview | **392** | app.py 368 + shell-bridge.js 24 |
| deno-desktop | **448** | main.ts 425 + shell-bridge.js 23 |
| tauri | **508** | lib.rs 473 + main.rs 6 + build.rs 12 + shell-bridge.js 17 |
| wails | **654** | main.go 636 + shell-bridge.js 18 |
| spec 规范页面 | 333 | `spec/desktop/windows`（五壳原样使用） |
| 各壳自持的注入片段 | 141 × 5 | `inject/*.js`，五壳各一份、内容相同（不含 `third_party/` 的 html-to-image） |

Wails 最长，主要多在自写的资源服务器与反代；pywebview 最接近「一个脚本就是一个桌面应用」。

| 想了解 | 读 |
|---|---|
| 桌面 Web 壳的业界标准做法、最完整的原生能力 | **electron** |
| 小体积 + 默认最小权限的模型，IPC 与能力声明 | **tauri** |
| 「运行时调用走同源 HTTP」带来的连锁设计 | **wails** |
| 最少概念、最快上手；以及默认行为如何悄悄改变前端体验 | **pywebview** |
| 一份代码切换两种引擎；以及怎么摸清一个文档不全的实验性 API | **deno-desktop** |

---

## 附：废弃的 M5 原生端

M5 时期的四个原生桌面端——**swiftui**（macOS SwiftUI）、**flutter**（Dart 自绘）、**qt-pyside**
（QML + Python）、**winui3**（Windows 原生，远程构建）——用原生 UI 把 Web 界面重画了一遍。M6 认为这
与 Web 实现的对比信息重复、维护成本高（2.0 升级后它们仍停在 1.x），于 2026-11-27 废弃：

- 已从 `scripts/hello` 与 Web 管理界面移除，代码留在 `desktop/` 下备查，各自 README 顶部有废弃说明。
- `desktop/flutter` 的工程仍是 `mobile/flutter`（`flutter-mobile`）的同源代码，移动端照常使用，不能删。
- 原生桌面端将按 M6 规划重写为「桌面 Admin」（原生管理员系统），方案见 `docs/03-roadmap.md` M6，目前暂缓。
- 它们的历史对比（导航与路由、状态驱动、倒计时、键盘与指针、登录态、令牌 codegen 等）可在本文的 git 历史中查阅。

---

### 附：复现本文数据

```bash
# 代码量（§12）
wc -l desktop/electron/main.cjs desktop/electron/main-preload.cjs desktop/electron/shell-preload.cjs
wc -l desktop/tauri/src-tauri/src/*.rs desktop/tauri/src-tauri/build.rs desktop/tauri/shell-bridge.js
wc -l desktop/wails/main.go desktop/wails/shell-bridge.js
wc -l desktop/pywebview/app.py desktop/pywebview/shell-bridge.js
wc -l desktop/deno-desktop/main.ts desktop/deno-desktop/shell-bridge.js

# 壳层自测（需 :9080 背后有就绪后端与演示数据）
cd desktop/<electron|tauri|wails|pywebview|deno-desktop> && ./build && ./test
```
