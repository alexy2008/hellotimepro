# HelloTime Pro · Tauri 桌面壳

把既有 React 前端（`frontends/react-ts`）**薄封装**进 **Tauri** 桌面壳，不复制、不修改前端代码。属于 M6「桌面 APP」五壳之一（见 `docs/03-roadmap.md` M6）。壳层行为以 [`spec/desktop/shell.md`](../../spec/desktop/shell.md) 为准；壳自有窗口页面用规范资源 `spec/desktop/windows`，注入片段与出图库在本目录 `inject/`、`third_party/`（各壳自持一份）。

## 壳哲学（对照 Electron）

| 维度 | **Tauri（本实现）** | Electron |
|---|---|---|
| 渲染引擎 | **系统 WebView**（macOS WKWebView / Win WebView2 / Linux WebKitGTK） | 自带 Chromium |
| 壳层语言 | **Rust** | Node.js |
| 包体积 | ~3–10 MB | ~100–200 MB |
| 渲染一致性 | 依系统 WebView 而异 | 强（引擎自带） |
| 壳窗口 ↔ 壳 | **`#[tauri::command]` + `invoke`** | IPC + preload |
| 注入主窗口 | `eval` 无返回值，**结果经 invoke 回传** | `executeJavaScript` 直接返回 |
| 内嵌前端 | **React** | Angular |

呼应 `backends/axum`（Rust）。

## 架构

- **薄封装**：`./run` 在端口 **7191** 拉起 React 的 Vite dev server，`tauri dev` 加载它（`tauri.conf.json` 的 `devUrl`）；前端自带的 `/api → :9080` 代理原样复用。前端不感知壳。
- **壳层**：`src-tauri/src/lib.rs`（Rust）建菜单、注册 command、供给壳窗口页面、向主窗口注入脚本；壳窗口的桥适配层是 `shell-bridge.js`。壳自有窗口页面在 `spec/desktop/windows`，注入片段在本目录 `inject/`，编译期用 `include_str!` / `include_bytes!` 嵌进二进制。
- **权限**：`capabilities/default.json`（主窗口：`core:default`）+ `capabilities/shell-windows.json`（导出 / 关于窗口，页面来自 `shell://` 自定义协议，按远程来源放行）。`tauri.conf.json` 开了 `withGlobalTauri`，注入片段才能用 `window.__TAURI__.core.invoke` 回传结果。

## 壳层功能

与 Electron 完全一致（壳自有窗口页面统一用 `spec/desktop/windows`）：

- **胶囊 → 导出胶囊…（⌘E / Ctrl+E）**：预填码（当前胶囊页 → 剪贴板 → 留空）→ 选 JSON / Markdown / 卡片图 PNG → 主窗口导航到该胶囊页 → 注入脚本在页面里取数据或出图 → 原生保存框（`tauri-plugin-dialog`）→ Rust `std::fs` 写文件。剪贴板经 `tauri-plugin-clipboard-manager` 在 Rust 侧读取。
- **页面内入口**：胶囊详情页「复制胶囊码」旁多一个「导出胶囊」按钮，点击打开导出对话框。按钮的 class 照抄「复制胶囊码」按钮，随皮肤与明暗自动变化；前端重新渲染把它冲掉时由 `MutationObserver` 补回（契约 3.4）。本壳的做法：`Builder::on_page_load` 在主窗口每次加载完成时 `eval` 注入：通道函数调 `invoke("page_open_export")`（只接受 label 为 main 的窗口），再安装按钮。
- **关于本壳**（macOS 在应用菜单，其他平台在「帮助」）：Tauri 版本、WebView 版本、Rust 版本（编译期由 `build.rs` 取 `rustc --version`）、桥接方式、内嵌前端与版本、当前地址、平台。

壳层不发任何网络请求：需要的数据都在主窗口页面里同源取，所以 Rust 侧不必引入 reqwest。

**应用图标与名称**（契约 3.6）：图标 `spec/desktop/icon.png`，应用名 `HelloTime Pro -- Tauri`。本壳做法：`tauri.conf.json` 的 `productName` 与窗口标题、应用菜单标题；图标集由 `npx tauri icon ../../spec/desktop/icon.png` 生成，替换了脚手架默认的 Tauri 图标。

## 运行

```bash
./scripts/hello switch fastapi   # 先把 :9080 指向某后端
./scripts/hello start tauri      # 或：cd desktop/tauri && ./run
./scripts/hello stop tauri
```

> **首次运行会编译 Rust（拉 ~400 crate，数分钟）**；之后增量编译很快。`hello` 探的是内嵌前端端口 7191，Vite 一就绪即报 ready，此时 Rust 可能仍在编译、窗口稍后才出现。

## 构建 / 测试

```bash
./build      # cargo check（Rust 编译校验，不出安装包）
./test       # 壳层自测：真的打开窗口，自动导出一枚演示胶囊的三种格式并校验（需 :9080 后端 + 演示数据）
```

### 生产打包（未做）

`npx tauri build` 出 `.app` / `.dmg` / `.exe`，需先构建 `frontends/react-ts`（`frontendDist` 已指向其 `dist`）；打包后页面不再有 Vite 代理，壳需自己把 `/api/*` 转发到后端，见路线图 M6。

## 验证记录

- 2026-11-27：`./build` 通过；`./test`（fastapi + PostgreSQL，演示胶囊 EXAM1225）PASS——预填、三种格式导出、导航后回读预填、查无此胶囊全部符合预期，PNG 目视检查卡片完整（WKWebView 下发现并修掉了居中外边距导致的裁切）。
