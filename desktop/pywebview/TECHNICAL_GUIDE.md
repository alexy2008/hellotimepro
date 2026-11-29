# HelloTime Pro pywebview 桌面端技术手册与代码导读

本文面向熟悉 Web 前端、但没接触过 **pywebview** 的读者。读完后你应能回答：

- pywebview 的「Python 主进程 + 系统 WebView + js_api」模型是什么。
- 主窗口的注入结果怎么拿回 Python。
- pywebview 有哪些默认行为必须改，才能做到「薄封装不改变前端体验」。

> 重要前提：**本桌面端不含任何业务 UI**。主窗口里就是 `frontends/solid`，其导读见 `frontends/solid/TECHNICAL_GUIDE.md`。本文只讲壳。

## 1. 定位

M6「桌面 APP」五壳之一：Electron → angular、Tauri → react-ts、Wails → vue3-ts、**pywebview → solid**、Deno desktop → svelte。壳层功能的契约是 `spec/desktop/shell.md`；壳自有窗口页面统一用 `spec/desktop/windows`，注入片段各壳自持一份（`inject/`），各壳实现 `window.shellBridge`。

pywebview 是五壳里代码最少、概念最直白的一个：一个 Python 进程，`webview.create_window()` 开窗，`webview.start()` 进 GUI 循环；整个壳就是 `app.py` 一个文件。

## 2. pywebview 模型（最少必要）

- **create_window**：`webview.create_window(title, url, js_api=对象, ...)`。`webview.start(func, args, menu=..., private_mode=...)` 进 GUI 循环，`func` 在另一个线程里执行。
- **js_api**：传入的 Python 对象的公开方法会挂到 `window.pywebview.api`，页面调用返回 Promise；方法在 Python 的工作线程里运行。挂载在 `pywebviewready` 事件之后才完成，所以桥要先等这个事件。属性要加下划线，否则 pywebview 会试图把它也暴露出去。
- **evaluate_js**：Python 往页面里执行脚本。不带回调时同步返回值，但**遇到 Promise 不会等**；带回调时，若结果是 Promise，会在落定后调用回调。
- **菜单**：`webview.menu.Menu / MenuAction / MenuSeparator`；标题为 `__app__` 的菜单会并入 macOS 应用菜单；默认带编辑菜单；**不支持快捷键**。

## 3. 主窗口注入与结果回传

```python
script = f"Promise.resolve(({snippet})({args})).then(v => ({{ok:true, value:v}}), e => ({{ok:false, error:...}}))"
main_window.evaluate_js(script, callback=on_result)   # on_result 在落定后被调用
done.wait(timeout)                                    # threading.Event
```

把结果包成**永远 resolve 的信封**：pywebview 的回调路径里，reject 的错误也会被当作结果传回，不包一层就分不清。

## 4. 壳窗口的页面与桥

壳窗口的 URL 是 `app.py` 自起的 `http://127.0.0.1:<随机端口>/export.html`。`ShellPageHandler`（继承 `SimpleHTTPRequestHandler`）供给 `spec/desktop/windows`，并在 HTML 的 `</head>` 前插 `<script src="shell-bridge.js">`。`shell-bridge.js` 先等 `pywebviewready`，再把桥方法映射到 `window.pywebview.api.<snake_case 方法>`。

为什么不用 pywebview 自带的 `http_server=True`：它只能原样供给文件，没有地方插桥脚本。

## 5. 必须改掉的默认行为

| 默认 | 问题 | 本壳 |
|---|---|---|
| `private_mode=True` | localStorage 不落盘，前端登录态、皮肤设置每次启动丢失 | `webview.start(..., private_mode=False)` |
| `text_select=False` | 页面文字不能选中，和浏览器里的前端行为不一致 | 每个窗口 `text_select=True` |

## 6. 目录与运行

```text
desktop/pywebview/
├── pyproject.toml / uv.lock   # pywebview==6.2.1（macOS 上连带 pyobjc）
├── run / build / test         # 启动 / uv sync + py_compile / 壳层自测
├── app.py                     # 全部壳逻辑
└── shell-bridge.js            # 壳窗口的 shellBridge（等 pywebviewready 后调 js_api）
```

## 7. 与 Electron 的对照

| 维度 | pywebview（本实现） | Electron |
|---|---|---|
| 渲染引擎 | 系统 WebView | 自带 Chromium |
| 壳窗口的桥 | 按窗口挂 js_api；主窗口只挂一个方法的 `MainApi` | 壳窗口挂 `shell-preload`；主窗口只挂暴露一个函数的 `main-preload` |
| 注入主窗口取值 | `evaluate_js` + 回调等 Promise | `executeJavaScript` 直接返回 |
| 菜单快捷键 | 不支持 | 支持 |
| 剪贴板 | 无 API，借 pyobjc / 系统命令 | `clipboard.readText()` |

## 8. 验证

- `./build`：`uv sync` + `py_compile` + `node --check shell-bridge.js`。
- `./test`：真的打开窗口，自动跑「预填 → 三种格式导出 → 回读预填 → 查无此胶囊」并校验产物。
- 鼠标点击与原生保存框不在自测范围内，需人工点一次确认。
