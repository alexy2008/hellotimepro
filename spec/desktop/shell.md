# 桌面 APP 壳层契约（M6）

> 适用于 `desktop/` 下的「桌面 APP」Web 薄壳：electron、tauri、wails、pywebview、deno-desktop，以及今后新增的壳。
> 每个壳都 MUST 满足本文。壳可以用自己的语言和框架任意实现，但对用户的行为、对被内嵌前端的约束、对外的文件格式一律以本文为准。
>
> 改动本文件或 `spec/desktop/windows/` 等同于改契约：先改这里，再改各壳，最后五壳的 `./test` 全部重跑。
>
> 与其他 spec 的关系：被内嵌前端只认 `spec/api/openapi.yaml` 与 `spec/ui/testids.md`；本文只约束「壳」这一层，**不给前端增加任何义务**。

---

## 1. 定位与登记

1. 每个壳内嵌**一个**现有前端，不复制、不修改它的任何文件。五壳与前端一一对应：

   | 壳 | 内嵌前端 | 端口（被内嵌前端 dev server） |
   |---|---|---|
   | electron | `frontends/angular` | 7190 |
   | tauri | `frontends/react-ts` | 7191 |
   | wails | `frontends/vue3-ts` | 7193 |
   | pywebview | `frontends/solid` | 7194 |
   | deno-desktop | `frontends/svelte` | 7195 |

   端口取 7190–7199 段，7192 已被 `mobile/react-native` 占用。新增壳在此表登记。
2. 每个壳在 `scripts/hello` 的 `DESKTOP` 表登记，`hello start <壳>` 以「探被内嵌前端端口」判就绪。
3. 每个壳目录 MUST 提供 `./run`、`./build`、`./test`、`README.md`、`TECHNICAL_GUIDE.md`。

## 2. 对被内嵌前端的约束

1. **不改前端文件**：包括前端自己的 `./run` 会改写的生成文件（如 `frontends/angular/proxy.conf.local.json`）。壳需要不同配置时，生成到壳自己的目录。
2. **前端不依赖壳**：前端源码不为壳做任何事，不向前端传递「我在壳里」的环境变量。壳为实现本文功能而注入到主窗口的东西（框架运行时、结果回传通道、第 3.4 节的页面内入口）前端代码不调用、也不依赖；前端独立运行时一切照旧。
   壳 MAY 往主窗口页面里**追加**界面，但只能是第 3.4 节规定的页面内入口：只挂在第 4 节列出的钩子旁边，只沿用页面上已有元素的类名（不自带颜色、字号等样式），不删改、不移动前端自己的任何节点。
3. **只靠 spec 钩子读页面**：读主窗口页面状态时，只使用 `spec/ui/testids.md` 规定的 `data-testid` 与状态属性（第 4 节列出），不读类名、文案、DOM 层级。
4. **不替前端管会话**：壳不读写前端的令牌，不调用 `/auth/*`。凡需要鉴权的数据一律不做（例：「导出我的全部胶囊」）。

## 3. 壳层功能

### 3.1 原生菜单

| 菜单项 | 位置 | 快捷键 |
|---|---|---|
| 导出胶囊… | 「胶囊」菜单 | `CmdOrCtrl+E`（框架不支持快捷键时 MAY 省略，并在 README 注明） |
| 关于本壳 | macOS：应用菜单；其他平台：「帮助」菜单 | — |
| 编辑（撤销 / 重做 / 剪切 / 复制 / 粘贴 / 全选） | 顶层 | 系统默认 |

macOS 上没有编辑菜单时 WebView 输入框里 ⌘C / ⌘V 不生效，所以编辑菜单 MUST 存在；菜单按窗口设置的框架，壳自有窗口也要设。

### 3.2 导出胶囊

1. **对话框**：壳自有窗口，含胶囊码输入框、格式单选（JSON / Markdown / 卡片图 PNG，默认 JSON）、「导出」「取消」。输入时转大写、去掉非字母数字、最多 8 位；仅当匹配 `^[A-Z0-9]{8}$`（`spec/api/openapi.yaml` 的 `CapsuleCode`）时允许导出。
2. **预填**，按优先级取第一个命中的：
   1. 主窗口当前页的 `[data-testid=capsule-detail]` 或 `[data-testid=sealed-receipt]` 的 `data-code`；
   2. 剪贴板文本：去首尾空白后是 8 位字母数字（转大写），或含 `/capsules/<8位码>` 的链接（取出该码）；
   3. 留空。
   命中 1 或 2 时，对话框说明来源。
3. **草稿提醒**：主窗口路径为 `/create`、尚无封存回执，且 `create-title` 或 `create-content` 有非空内容时，对话框 MUST 提示导出会离开创建页、未封存内容将丢失，并把按钮改为「离开并导出」。
4. **导航**：若主窗口当前页的 `capsule-detail` 码不等于要导出的码，壳 MUST 以**整页加载**把主窗口带到 `<被内嵌前端的源>/capsules/<code>`（不推前端路由的内部 API），然后反复探测，直到：
   - `capsule-detail` 的 `data-code` 等于该码 → 继续；
   - 出现 `detail-not-found` 且路径为 `/capsules/<code>` → 结果为「查无此胶囊」；
   - 超过 20 秒 → 结果为「超时」。
   导出结束后主窗口停留在该胶囊页。
5. **取数据（JSON / Markdown）**：在主窗口页面里同源请求 `GET /api/v1/capsules/{code}`（契约 `security: []`），取响应信封的 `data`（`CapsuleDetail`）。404 视为查无此胶囊。**壳自身 MUST NOT 发起网络请求。**
6. **出图（PNG）**：在主窗口页面里把 `[data-testid=capsule-detail]` 节点渲染为 PNG（像素比 2，背景取 `body` 的背景色）。不得使用系统截屏（macOS 需要屏幕录制权限）。出图期间可以临时改动页面样式，结束后 MUST 还原。目标是胶囊码与标题清晰可读，不要求像素级还原。
7. **保存**：弹原生保存框，默认目录为用户的「下载」目录，默认文件名 `capsule-<code>.json` / `.md` / `.png`；框架没有原生保存框时 MAY 借系统命令弹出，或直接存入「下载」目录（重名追加 ` (n)`），并在 README 注明。成功后对话框显示保存路径；用户取消不算错误。
8. **错误**：格式错误、查无此胶囊、超时、其他错误都留在对话框内提示，不关闭对话框。

### 3.3 导出文件格式

**JSON**（UTF-8，2 空格缩进，末尾换行）：

```json
{
  "exportedAt": "<ISO 8601 导出时刻>",
  "exportedBy": "<壳名，见第 5 节 name>",
  "capsule": { "...": "GET /api/v1/capsules/{code} 返回的 CapsuleDetail，原样不改" }
}
```

**Markdown**（UTF-8）：

```markdown
# <title>

- 胶囊码：`<code>`
- 创建者：<creator.nickname>
- 创建时间：<本地时间>（<ISO>）
- 开启时间：<本地时间>（<ISO>）
- 状态：已开启 | 未开启
- 公开到广场：是 | 否
- 收藏数：<favoriteCount>

---

<content；content 为 null 时写「（未到开启时间，正文尚未解封。）」>

> 由 HelloTime Pro · <壳名> 桌面壳导出于 <本地时间>（<ISO>）
```

本地时间格式为 `zh-CN`、24 小时制。

**PNG**：第 3.2 节第 6 条渲染的结果。

### 3.4 页面内入口：「导出胶囊」按钮

1. **位置**：主窗口处于胶囊详情页时，在 `[data-testid=capsule-detail]` 内的 `[data-testid=copy-code]` 按钮之后插入一个「导出胶囊」按钮，与「复制胶囊码」「分享链接」同排。封存回执（`sealed-receipt`）里不插。
2. **样式**：按钮的 `class` 与 `copy-code` 按钮相同；图标 `<svg>` 的 `class` 与 `copy-code` 里的图标相同，路径用描边（`stroke="currentColor"` 由皮肤类提供）。由此按钮随皮肤（`paper` / `amber`）与明暗自动变化，壳不写任何颜色。
3. **标记**：按钮带 `data-shell="export"`，MUST NOT 使用任何 `data-testid`（避免与 UI 冒烟钩子冲突），在页面上唯一。
4. **驻留**：前端重新渲染（切换胶囊、到点开启、切换皮肤）可能移除按钮，壳 MUST 持续观察页面并在缺失时补回；每次主窗口整页加载后重新安装观察。找不到 `copy-code` 时不插，不做兜底位置。
5. **点击**：经主窗口通道（第 5.1 节）通知壳打开导出对话框；对话框照第 3.2 节预填，此时会取到当前胶囊页的码。导出对话框已打开时只把它带到前台。

### 3.5 关于本壳

壳自有窗口，标题「关于本壳 · <壳名>」，以「标签：值」列表展示，**只**含壳这一层：

| 标签 | 内容 |
|---|---|
| 桌面壳 | 框架名与版本 |
| 渲染引擎 | 自带 / 系统 WebView 及具体引擎（能取到时带版本） |
| 壳语言 | 语言与运行时版本 |
| 桥接方式 | 壳窗口与主窗口各用什么机制通信 |
| 内嵌前端 | 前端目录与其 `package.json` 版本 |
| 当前地址 | 主窗口当前 URL |
| 平台 | 操作系统与架构 |

不展示后端连接状态，不展示前端或后端技术栈（那是被内嵌前端关于页的职责）。

### 3.6 应用图标与名称

1. **图标**：MUST 使用 `spec/desktop/icon.png`（1024×1024，由 `spec/assets/logo.svg` 用 `rsvg-convert -w 1024 -h 1024` 生成，logo 改了要重新生成）。macOS 上体现为程序坞与 ⌘Tab 里的图标。
2. **应用名**：`HelloTime Pro -- <壳名>`，壳名即第 5 节的 `name`：

   | 壳 | 应用名 |
   |---|---|
   | electron | `HelloTime Pro -- Electron` |
   | tauri | `HelloTime Pro -- Tauri` |
   | wails | `HelloTime Pro -- Wails` |
   | pywebview | `HelloTime Pro -- pywebview` |
   | deno-desktop | `HelloTime Pro -- Deno desktop` |

   用于：应用菜单标题（macOS 第一个菜单）、主窗口标题、框架能设置的应用名字段与产物名。
3. 开发模式下宿主进程不是壳自己的（如 Electron 跑的是 `Electron.app`、pywebview 跑的是 `python`）时，系统层面的进程名与部分菜单项可能仍显示宿主名；壳 MUST 尽力设置，做不到的在 README 注明。

## 4. 主窗口可依赖的钩子

均来自 `spec/ui/testids.md`，壳不得依赖此外的任何东西：

| 钩子 | 用途 |
|---|---|
| `[data-testid=capsule-detail][data-code]` | 当前是否在某枚胶囊的详情页；出图节点 |
| `[data-testid=sealed-receipt][data-code]` | 刚封存完的回执，用于预填 |
| `[data-testid=detail-not-found]` | 查无此胶囊 |
| `[data-testid=create-title]`、`[data-testid=create-content]` | 创建页草稿判断 |
| `[data-testid=copy-code]`（在 `capsule-detail` 内） | 页面内入口的挂载点与样式来源（第 3.4 节） |
| `location.pathname` | 与上表配合判断所在页面 |

## 5. 壳自有窗口的桥：`window.shellBridge`

壳自有窗口（导出对话框、关于本壳）的页面只认 `window.shellBridge`，它 MUST 在页面脚本运行前可用。所有方法返回 Promise。

```ts
interface ShellBridge {
  name: string; // 壳名，如 "Electron"、"Deno desktop"；写入导出文件
  prefill(): Promise<{ pageCode: string | null; clipboardText: string | null; draft: boolean }>;
  prepare(req: { code: string; format: "json" | "md" | "png" }): Promise<
    | { status: "ok"; capsule?: CapsuleDetail; dataUrl?: string } // json/md 给 capsule，png 给 data:image/png;base64 URL
    | { status: "notfound" | "timeout" }
    | { status: "error"; message: string }
  >;
  save(file: { fileName: string; encoding: "utf8" | "base64"; content: string }): Promise<
    { ok: true; path: string } | { ok: false; canceled?: true; error?: string }
  >;
  aboutInfo(): Promise<{ title: string; rows: { label: string; value: string }[] }>;
  close(): Promise<unknown>; // 关闭调用方窗口
  selftestEntry(): Promise<{ present: boolean; sameClass: boolean; clicked: boolean }>; // 仅自测模式，见第 6 节
  selftestDone(report: SelftestReport): Promise<unknown>; // 仅自测模式
}
```

1. `prepare` 负责第 3.2 节的第 4–6 条（导航、取数据、出图）；预填解析、码格式校验、JSON / Markdown 的生成由对话框页面完成，壳不重复实现。
2. 桥方法 MUST 只接受壳自有窗口的调用；主窗口（被内嵌前端）不得调到它们。
3. 壳若需要在主窗口里回传异步结果（执行脚本的 API 不能等待 Promise 时），回传通道只能被壳的注入片段使用，并只接受主窗口的调用。

### 5.1 主窗口通道

为第 3.4 节的按钮，壳在主窗口页面里定义 `window.__helloShellOpenExport(): void`，调用后壳打开（或前置）导出对话框。它是主窗口能调到壳的**唯一**业务方法：只做这一件事、不接收数据、不返回数据；壳端 MUST 校验调用来自主窗口。各壳用自己的机制实现（preload、invoke、运行时调用、js_api、bindings），并在每次主窗口整页加载后与按钮注入一起就位。

## 6. 自测协议（`./test`）

每个壳的 `./test` MUST 实现以下协议，作为该壳的验收：

1. 前置：`:9080` 背后有就绪后端与演示数据。`./test` 从 `GET /api/v1/plaza/capsules` 取一枚演示胶囊（优先已开启的），可用 `HELLO_SELFTEST_CODE` 指定。
2. 壳以环境变量 `HELLO_SELFTEST_CODE=<码>`、`HELLO_SELFTEST_OUT=<目录>` 启动；主窗口页面可被探测后，以 `export.html?auto=<码>&missing=00000000` 打开导出对话框。
3. 对话框依次执行：预填（记为 `prefill-before`）→ 导出 JSON / Markdown / PNG（`export-json` / `export-md` / `export-png`）→ 再次预填（`prefill-after`）→ 检查页面内入口（`entry`，调 `shellBridge.selftestEntry()`：壳在主窗口确认按钮存在、类名与 `copy-code` 相同，再模拟点击，并确认主窗口通道被调用）→ 导出 `00000000` 的 JSON（`export-missing`），把报告交给 `shellBridge.selftestDone`。
4. 自测模式下 `save` 直接写入 `HELLO_SELFTEST_OUT`，不弹保存框。
5. 壳在报告上附加 `about`（即 `aboutInfo()` 的结果）与 `ok`，写入 `<OUT>/report.json`，打印 `[selftest] PASS|FAIL → <路径>`，并以 0 / 1 退出。`ok` 为真当且仅当：没有 `error`；三种格式的状态均为 `saved`；`prefill-after.pageCode` 等于该码；`entry` 的 `present`、`sameClass`、`clicked` 均为真；`export-missing.status` 为 `notfound`。
6. `./test` 随后校验产物：JSON 中 `capsule.code` 等于该码；Markdown 含标题；PNG 文件头合法且大于 10 KB。
7. 鼠标点击与原生保存框不在自测范围内；改动壳的交互后需人工点一次确认。

## 7. 规范资源与各壳自持的部分

### 7.1 规范资源：`spec/desktop/windows/`（MUST 原样使用）

壳自有窗口的页面是规范的一部分，五壳 MUST 原样加载，不得各自改写（与五个前端共用 `spec/styles` 同理：
它们不是对比对象，统一才能让差异只落在壳层）：

| 文件 | 内容 |
|---|---|
| `export.html`、`export.js` | 导出对话框：3.2 第 1–3、7、8 条，3.3 的文件生成，第 5 节桥的调用方，第 6 节第 3 条的自测流程 |
| `about.html` | 关于本壳：渲染 `aboutInfo()` 的结果（3.5） |
| `shell-window.css` | 壳自有窗口样式：只用 CSS 系统颜色与 `system-ui`，明暗跟随操作系统，不用 2.0 皮肤 |

壳如何把这些文件送进窗口、如何在页面脚本运行前提供 `window.shellBridge`，由各壳自定。

### 7.2 各壳自持：注入片段与出图库

以下内容属于各壳的实现，**每个壳目录各持一份**（`inject/`、`third_party/`），允许各壳按自身需要调整；
五壳现行版本内容相同，修一处时 SHOULD 同步其余四处：

| 文件 | 对应条款 |
|---|---|
| `inject/probe.js` | 第 4 节：读钩子，返回当前码、回执码、查无此胶囊、草稿 |
| `inject/fetch-capsule.js` | 3.2 第 5 条 |
| `inject/render-card.js` + `third_party/html-to-image.js` | 3.2 第 6 条（html-to-image 1.11.13，MIT） |
| `inject/export-button.js` | 3.4 第 1–4 条 |
| `inject/check-entry.js` | 第 6 节 `entry` 步骤的页面一侧 |

目录名不用 `vendor/`：在 Go 模块里它会触发依赖 vendoring 模式，Wails 编译失败。

注入片段的约定：每个文件是一个函数表达式，壳以 `(片段)(参数 JSON)` 执行，返回值或 Promise。

### 7.3 实现提示（出图）

html-to-image 把节点连同计算样式克隆进 SVG 再栅格化，以下三点已在现行 `render-card.js` 中处理，自行实现时注意：

1. 克隆里的 CSS 动画从第一帧重播，2.0 皮肤入场动画第一帧透明 → 出图期间临时 `animation:none; transition:none`。
2. 内联 SVG（琥珀邮戳）的 `fill/stroke` 来自皮肤类选择器，克隆后丢失 → 出图期间把计算值写成内联样式再还原。
3. 靠 `margin: auto` 居中的根节点（React 的 `.wrap--narrow`）被固化成像素外边距，WKWebView 下整体右移被裁 → 克隆根节点 `margin: 0`。

另：用 `filter` 排除 `data-shell` 节点（3.4 的按钮不进图）。
