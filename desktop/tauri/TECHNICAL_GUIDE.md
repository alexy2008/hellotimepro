# HelloTime Pro Tauri 桌面端技术手册与代码导读

本文面向熟悉 Web 前端、但没系统接触过 **Tauri 桌面壳** 的读者。读完后你应能回答：

- Tauri 的「Rust 主机 + 系统 WebView + command」模型各是什么。
- 这个桌面端怎么**薄封装**现有的 React 前端，而不复制、不修改它。
- 主窗口 `eval` 拿不到返回值时，壳怎么从页面里取数据。
- 它和 `desktop/electron` 的关键差异。

> 重要前提：**本桌面端不含任何业务 UI**。主窗口里就是 `frontends/react-ts` 那套前端——页面、状态、组件的导读请看 `frontends/react-ts/TECHNICAL_GUIDE.md`。本文只讲壳。

## 1. 定位

M6「桌面 APP」五壳之一：Electron → angular、Tauri → react-ts、Wails → vue3-ts、pywebview → solid、Deno desktop → svelte。壳层功能（导出胶囊、页面内入口、关于本壳）的契约是 `spec/desktop/shell.md`，壳自有窗口页面统一用 `spec/desktop/windows`，差异只落在壳层代码。

Tauri 的特色是**借系统 WebView**：不打包浏览器引擎，包体 ~3–10MB；代价是渲染依各平台 WebView 而异——本实现的卡片图在 WKWebView 下就暴露过一个 Chromium 下看不到的裁切问题（见第 5 节）。

## 2. Tauri 模型（最少必要）

- **Rust 主机**：`src-tauri/`，编译成原生二进制。`main.rs` 只调 `app_lib::run()`，逻辑都在 `lib.rs`。
- **WebView**：每个窗口一个系统 WebView。
- **command**：Rust 函数标 `#[tauri::command]` 并在 `generate_handler!` 注册，页面用 `invoke("名字", 参数)` 调用，参数与返回值经 JSON 序列化。
- **capabilities**：Tauri 默认拒绝；哪个窗口、哪个来源能用哪些权限，都在 `capabilities/*.json` 声明。

本实现有三个窗口：

| 窗口（label） | 加载什么 | 桥 |
|---|---|---|
| `main` | React Vite dev server（`http://localhost:7191`） | 无业务桥；只供注入片段回传结果 |
| `export` | `shell://localhost/export.html`（Windows 上是 `http://shell.localhost/`） | `initialization_script` 注入 `shell-bridge.js` |
| `about` | `shell://localhost/about.html` | 同上 |

## 3. 壳窗口的页面从哪来：自定义协议

壳窗口的 HTML 不在 React 的 dev server 上。Electron 可以直接 `loadFile`，Tauri 的窗口 URL 则要么是应用自己的（dev 时就是 `devUrl`），要么是外部 URL。这里用 `register_uri_scheme_protocol("shell", …)` 注册一个自定义协议，按路径从 `include_bytes!` 嵌入的 `spec/desktop/windows/*` 里返回内容——文件在编译期进了二进制，运行时不依赖仓库目录。

自定义协议来源对 Tauri 来说不是「本地」页面，所以 `capabilities/shell-windows.json` 用 `remote.urls` 显式放行这两个窗口的来源，`invoke` 才能用。

## 4. 主窗口 `eval` 没有返回值：用 invoke 回传

`WebviewWindow::eval` 只负责执行，不返回结果。`run_in_page()` 的做法：

```text
Rust：id = 自增；pending[id] = oneshot 发送端
      main.eval("(...片段...)(参数)，跑完调 __TAURI__.core.invoke('page_result', { id, ok, value })")
      等 oneshot 接收端（带超时）
页面：片段 Promise 结束 → invoke('page_result') → Rust 的 page_result command 按 id 取出发送端，送回结果
```

`page_result` 只接受 `main` 窗口的调用。这需要 `tauri.conf.json` 开 `withGlobalTauri`（页面上才有 `window.__TAURI__`）以及主窗口的 `core:default` 能力。被内嵌的 React 前端看得到 `window.__TAURI__`，但它不使用，源码也不知道它的存在。

其余流程与 Electron 相同：probe 当前页 → 不在该胶囊页就 `main.navigate(<origin>/capsules/<code>)` → 每 300ms probe 一次直到出结论 → JSON/MD 在页面里 `fetch` 公开接口，PNG 注入 html-to-image 后出图 → 对话框格式化 → `shell_save` 弹 `tauri-plugin-dialog` 保存框（异步 command 跑在 tokio 线程上，可以 `blocking_save_file`）→ `std::fs::write`。

## 5. 出图在 WKWebView 下的坑

React 的详情根节点 `.wrap--narrow` 靠 `margin: auto` 居中。html-to-image 克隆时把计算出的左外边距固化成像素值，克隆根节点整体右移，超出画布的部分被裁掉。Chromium 下 Angular 的根节点结构不同，没暴露这个问题；WKWebView + React 一跑就现形。`inject/render-card.js` 给克隆根节点传 `style: { margin: "0" }` 解决（五壳各自的 `render-card.js` 都已同步这个修复，契约 7.3 也记了一笔）。这也说明「借系统 WebView」意味着每种引擎都要真跑一遍。

## 6. 目录与运行

```text
desktop/tauri/
├── package.json            # @tauri-apps/cli
├── run / build / test      # 启动 / cargo check / 壳层自测
├── shell-bridge.js         # 壳窗口的 shellBridge 适配层（包装 invoke）
└── src-tauri/
    ├── Cargo.toml          # tauri、dialog / clipboard-manager 插件、tokio(sync,time)、base64
    ├── build.rs            # 编译期取 rustc 版本给关于窗
    ├── tauri.conf.json     # devUrl :7191、frontendDist、withGlobalTauri、主窗口 label=main
    ├── capabilities/       # default.json（主窗口）+ shell-windows.json（壳窗口，远程来源放行）
    └── src/lib.rs          # 菜单、shell:// 协议、注入、command、自测
```

`./run`：装依赖 → 以 `--port 7191 --strictPort` 拉起 React 的 Vite dev server → 确认存活并探测就绪 → `tauri dev`（首次编译 Rust 较慢）→ 关窗后清理 Vite。

## 7. 与 Electron 的对照

| 维度 | Tauri（本实现） | Electron |
|---|---|---|
| 渲染引擎 | 系统 WebView（~3–10MB） | 自带 Chromium（~100–200MB） |
| 壳语言 | Rust | Node.js |
| 内嵌前端 | React（7191） | Angular（7190） |
| 壳窗口页面来源 | 自定义协议 + 编译期嵌入 | `loadFile` |
| 壳窗口的桥 | `initialization_script` + `invoke` | preload + `contextBridge` |
| 注入主窗口取值 | `eval` + `invoke("page_result")` 回传 + oneshot 等待 | `executeJavaScript` 直接返回 |
| 权限 | capabilities 声明 + 校验窗口 label | 沙箱 + 校验 IPC 来源窗口 |

## 8. 常见改动指南

- **改业务 UI**：不在这里——去 `frontends/react-ts`。
- **改导出对话框 / 关于窗**：这是契约的一部分，改 `spec/desktop/shell.md` 与 `spec/desktop/windows`，五壳 `./test` 全部重跑；Tauri 是编译期嵌入，改完需重新编译。新增文件要在 `lib.rs` 的 `shell_asset()` 里登记。
- **改注入片段**（`inject/`）：本壳自持一份，其余四壳各有一份相同的，SHOULD 同步修改。
- **加一个壳能力**：`lib.rs` 写 `#[tauri::command]` 并加进 `generate_handler!` → `shell-bridge.js` 加同名方法；其他壳也要各自实现。

## 9. 验证

- `./build`：`cargo check`。
- `./test`：真的打开 Tauri 窗口，自动跑「预填 → 三种格式导出 → 回读预填 → 查无此胶囊」并校验产物，报告写在输出目录的 `report.json`。
- 鼠标点击与原生保存框不在自测范围内，需人工点一次确认。
