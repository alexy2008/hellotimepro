# HelloTime Pro Wails 桌面端技术手册与代码导读

本文面向熟悉 Web 前端、但没接触过 **Wails** 的读者。读完后你应能回答：

- Wails v3 的「Go 应用 + 资源服务器 + 运行时 + Service 绑定」模型各是什么。
- 为什么这个壳要自己写资源服务器的 handler，并且要反代前端。
- `go:embed` 的限制如何影响「不复制前端代码」。

> 重要前提：**本桌面端不含任何业务 UI**。主窗口里就是 `frontends/vue3-ts`，其导读见 `frontends/vue3-ts/TECHNICAL_GUIDE.md`。本文只讲壳。

## 1. 定位

M6「桌面 APP」五壳之一：Electron → angular、Tauri → react-ts、**Wails → vue3-ts**、pywebview → solid、Deno desktop → svelte。壳层功能的契约是 `spec/desktop/shell.md`；壳自有窗口页面统一用 `spec/desktop/windows`，注入片段各壳自持一份（`inject/`），各壳实现 `window.shellBridge`。

Wails 与 Tauri 同属「借系统 WebView」，差别在壳语言（Go vs Rust）与桥：Tauri 是 IPC 式的 `invoke`，Wails v3 的运行时调用走**同源 HTTP**（页面 `fetch("/wails/runtime")`，由资源服务器的中间件分派到 Go 方法）。这个细节决定了本壳的整体结构。

## 2. Wails v3 模型（最少必要）

- **Application**：`application.New(Options{...})`，`Services` 里注册的 Go 结构体，其导出方法可被页面调用。
- **资源服务器**：每个窗口的页面都由它供给（`Assets.Handler`）；`/wails/runtime`（调用入口）由框架中间件先拦下，其余交给你的 handler。
- **运行时**：`/wails/runtime.js` 是 ES 模块，`Call.ByName("包.结构体.方法", ...参数)` 调 Go，返回 Promise。Go 方法第一个参数若是 `context.Context`，可用 `ctx.Value(application.WindowKey)` 拿到调用方窗口。
- **ExecJS**：Go 往窗口里执行脚本，无返回值，并且**要等页面发出 `wails:runtime:ready` 才执行**——即页面必须加载过运行时。

## 3. 为什么要反代前端

如果主窗口直接加载 `http://localhost:7193`，页面与资源服务器不同源：既拿不到 `/wails/runtime.js`，也调不到 `/wails/runtime`，`ExecJS` 还会因为运行时没就绪而一直排队。所以：

1. 主窗口加载资源服务器的 `/`，handler 用 `httputil.ReverseProxy` 把非壳路径全部转给 Vite（改写 `Host`，否则 Vite 拒绝；去掉 `Accept-Encoding`，方便改写 HTML）。
2. `ModifyResponse` 在 HTML 的 `</head>` 前插 `<script type="module" src="/wails/runtime.js">`，页面一加载就发出 `wails:runtime:ready`。
3. 页面里的 `/api/*` 也经这条反代到 Vite，再由 Vite 代理到 `:9080`，与独立运行时一致。

## 4. 主窗口注入与结果回传

```text
Go：id = 自增；pending[id] = make(chan pageReply, 1)
    main.ExecJS("(...片段...)(参数)，跑完 import('/wails/runtime.js') 后 Call.ByName('main.ShellService.PageResult', id, ok, value)")
    select { case r := <-ch: …  case <-time.After(超时): … }
页面：片段 Promise 结束 → Call.ByName(PageResult) → Go 的 PageResult(ctx, id, ok, value)（只接受 name 为 main 的窗口）
```

其余流程与另外几个壳一致：probe → 不在该胶囊页就 `main.SetURL("/capsules/<code>")`（相对路径，基于资源服务器）→ 轮询 probe → JSON/MD 在页面里 `fetch`，PNG 先 `ExecJS` 注入 html-to-image 再出图。

## 5. 壳窗口的桥

壳窗口加载 `/__shell/export.html`、`/__shell/about.html`。handler 读 `spec-windows/` 里的文件，并在 HTML 的 `</head>` 前插 `<script src="shell-bridge.js">`。`shell-bridge.js` 用动态 `import("/wails/runtime.js")` 拿到运行时，把桥的每个方法映射到 `Call.ByName("main.ShellService.<方法>")`。所有 `ShellService` 方法都先用 `requireShellWindow(ctx)` 校验调用方窗口名是 `export` 或 `about`。

## 6. 目录与运行

```text
desktop/wails/
├── go.mod / go.sum      # module hellotime/desktop-wails，wails v3.1.0，go 1.26
├── run / build / test   # 启动 / 同步+vet+编译 / 壳层自测
├── main.go              # 资源服务器、ShellService、窗口与菜单、自测
├── shell-bridge.js      # 壳窗口的 shellBridge（Call.ByName）
├── inject/ third_party/ # 注入片段与出图库（本壳自持一份，直接 go:embed）
├── spec-windows/        # ./build 从 spec/desktop/windows 同步而来（gitignored）
└── bin/                 # 编译产物（gitignored）
```

`./build` 在 macOS 上设置 `-mmacosx-version-min=11.0`：Wails 的 cgo 目标文件按当前系统版本编译，链接器默认 11.0，不统一会刷屏版本警告。

## 7. 与 Tauri 的对照

| 维度 | Wails（本实现） | Tauri |
|---|---|---|
| 壳语言 | Go | Rust |
| 壳窗口页面来源 | 自写资源服务器 handler，`go:embed` 嵌入同步来的 `spec-windows/` | 自定义协议 `shell://`，`include_bytes!` 直接引用 `../../shared` |
| 调用通道 | 同源 HTTP（`/wails/runtime`） | IPC（`invoke`） |
| 主窗口 | 必须经资源服务器反代，才能同源调运行时 | 直接加载 Vite，`withGlobalTauri` 注入 `__TAURI__` |
| 主窗口结果回传 | `ExecJS` + `Call.ByName(PageResult)` + channel | `eval` + `invoke(page_result)` + oneshot |

## 8. 验证

- `./build`：同步 + `go vet` + `go build`。
- `./test`：真的打开窗口，自动跑「预填 → 三种格式导出 → 回读预填 → 查无此胶囊」并校验产物。
- 鼠标点击与原生保存框不在自测范围内，需人工点一次确认。
