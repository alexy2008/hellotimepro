# 原生桌面端设计（M6 第二组）

> 状态：**已确认（2026-11-29）**，清理（§8）已完成；**SwiftUI、WinUI 3 与 Qt / PySide 均已落地（更新至 2026-12-01）**，Flutter「时砂」与 **JavaFX「旋光」（2026-12-02）**均已落地 macOS 版，Windows / Linux 延后。本文取代此前的管理控制台方案（已放弃并删除，原因见 §0，原文见 git 历史）。
> 桌面端分两组：**Web 壳**（electron / tauri / wails / pywebview / deno-desktop，已完成，内嵌现有前端）与本文的**原生端**（swiftui / winui3 / qt-pyside / flutter / javafx）。

## 0. 为什么是这个方案

项目的价值在于「同一个小需求，用很多技术栈各写一遍」。管理控制台做下来规模超过业务应用本身（51 个接口、10 个页面、5 端对齐），对比价值被稀释；把管理接口写进 10 个后端又代价太大。最终决定：

- **原生端就做时间胶囊应用本身**，后端零改动，只用 2.0 业务接口。
- M5 的原生端被废弃，问题在「把网页原样画一遍」。这次反过来：**功能与 Web 对齐，界面按各平台最强的表现手段重新设计**。
- 教学对比轴：
  1. **Web 壳 vs 原生**：同一后端，套壳的网页与原生应用各自能做到什么；
  2. **四种原生 UI 范式之间**：SwiftUI（声明式）、WinUI 3（XAML + Composition）、Qt Quick（QML 场景图）、JavaFX（FXML + CSS 场景图，自带 3D，2026-12-01 新增）；
  3. **原生 vs Flutter**：贴合平台的原生体验 vs 自绘引擎带来的多端一致。

## 1. 原则

1. **后端零改动**：只调 `spec/api/openapi.yaml` 的 2.0 接口，客户端连 `:9080`，`hello switch` 换后端照样能用。
2. **功能对齐 `frontends/react-ts` 与 Web 壳层契约 `spec/desktop/shell.md`**（见 §2）：不少功能、不自造业务功能与业务规则（例如侧栏「下一颗胶囊」提示、「最近打开」、草稿保存都不做）。**体现原生能力的部分要做**，这正是原生端的看点：菜单栏托盘、原生菜单与快捷键、令牌存系统密钥库、原生保存框导出。
3. **不做两套皮肤**：每端一套自己的视觉，明暗跟随系统。业务端的「时笺 / 琥珀」皮肤不搬过来。
4. **原生感 ≠ 平淡**：不是用系统控件拼一个「像系统自带应用」的界面。要用平台最强的表现手段做出特色：材质（毛玻璃、Mica / Acrylic）、关键时刻的动效（§3）、自己设计的控件（§4）。
5. **Flutter 不追求原生一致**：展示它自己的特点——一套自绘界面在 macOS / Windows / Linux 三个桌面平台上表现一致，Flutter 风格的动效与绘制（§6）。手机端暂不纳入。
6. 动效都要尊重系统的「减少动态效果」设置：开启时降级为淡入淡出，信息不丢。

## 2. 功能对齐清单

以 React 参考前端与 2.0 契约为准，每端 README 逐项标明完成情况。

| 编号 | 功能 | 接口 |
|---|---|---|
| F1 | 首页与广场：标语、快速输码、「最受期待的一枚」；最新 / 最热排序，全部 / 封存中 / 已开启筛选（带计数），标题或昵称搜索（字面量匹配），分页 | `GET /plaza/capsules` |
| F2 | 广场概览（总数、封存中、已开启、最远开启年份） | `GET /plaza/stats` |
| F3 | 胶囊详情：未到期显示倒计时，到期显示全文；收藏 / 取消收藏；复制 code | `GET /capsules/{code}`、`/me/favorites` |
| F4 | 凭 8 位 code 开启 | `GET /capsules/{code}` |
| F5 | 创建胶囊：标题、内容、开启时间（此刻 + 60 秒 ～ 10 个日历年）、是否进广场；提交后显示回执（code） | `POST /capsules` |
| F6 | AI 代笔：由标题生成内容与开启时间建议；推荐主题 | `POST /capsule-suggestion`、`GET /capsule-recommendations` |
| F7 | 我的胶囊：列表、分页、删除（二次确认） | `GET /me/capsules`、`DELETE /me/capsules/{id}` |
| F8 | 我的收藏：列表、分页、取消收藏后从实际条数续页 | `GET /me/favorites` |
| F9 | 个人统计 | `GET /me/stats` |
| F10 | 个人资料：昵称、头像（`spec/avatars/v2`）、修改密码 | `GET/PATCH /me`、`POST /me/password`、`GET /avatars` |
| F11 | 注册、登录、退出；访问令牌过期时单飞刷新并重放请求 | `/auth/*` |
| F12 | 关于页；常驻的后端连接标记与前后端技术栈（Web 在页脚，原生端在侧栏底部）；明暗切换 | `GET /health` |
| F13 | 导出胶囊：JSON / Markdown / 卡片图 PNG，码从当前胶囊页、刚封存的回执或剪贴板预填（照 `spec/desktop/shell.md` §3.2–3.3，原生端直接调接口取数） | `GET /capsules/{code}` |
| F14 | 原生能力：「胶囊」菜单（写一枚 / 开启胶囊 / 导出胶囊）与快捷键；菜单栏托盘（连接状态、我创建 / 收藏的即将开启的胶囊、快捷入口）；本机开关（系统通知已于 2026-11-29 裁掉） | 无（本地） |

业务规则与错误状态（昵称冲突、页码越界、404 与可重试错误的区分、轮询在 404 时停止等）照 `docs/05-upgrade-2.0.md` 第 2 节的前端复核清单处理。

## 3. 招牌时刻（每端都要做，表现手法各自发挥）

这几处是时间胶囊的情感核心，规定「要传达什么、有哪几拍」，不规定长什么样：

| 时刻 | 传达 | 节拍（参考） |
|---|---|---|
| **封存** | 把信封进胶囊、交给时间 | 信纸收拢 → 装入胶囊 → 封口 / 上锁 → 回执（code 与开启时间）浮现；约 1.5–2.5 秒 |
| **倒计时** | 时间在流逝，有期待感 | 天 / 时 / 分 / 秒实时跳动，数字切换有过渡；临近到期（如 1 小时内）节奏加快或有明显变化；到期瞬间自动进入「开启」 |
| **开启** | 打开一封来自过去的信 | 解封 → 胶囊打开 → 信件展开、文字逐行显现；约 1.5–3 秒，可点击跳过 |
| **收藏** | 轻快的确认 | 心形的弹性缩放 / 粒子，计数同步变化 |

## 4. 自己设计的控件

- **开启时间选择器**：不用系统的日期时间选择器。要直观表达「多久以后」：比如时间刻度尺 / 时间轴，加上与 Web 相同的快捷项（1 分钟后、明早 9 点、一周后、一个月后、一年后、五年后、十年后），实时显示开启时间与沉睡时长；边界照契约（≥ 此刻 + 60 秒，≤ 此刻 + 10 个日历年）。
- **8 位 code 输入**：分格输入，整码粘贴自动填满（2.0 前端复核踩过的坑），输错有反馈。
- **倒计时**：上面「倒计时」时刻的组件，各页共用。
- **胶囊卡片**：广场 / 我的列表里的卡片，未开启与已开启有明确不同的视觉（封存感 vs 展开感）。

## 5. 原生端各自的表现手段

| | SwiftUI（macOS） | WinUI 3（Windows） | Qt / PySide（QML，Linux 为主） |
|---|---|---|---|
| 材质 | `.ultraThinMaterial` 等毛玻璃、窗口透明标题栏、侧栏 vibrancy | Mica（窗口）、Acrylic（浮层） | `MultiEffect` 模糊 / `ShaderEffect`；软件渲染也不降级 |
| 动效 | `keyframeAnimator` / `phaseAnimator`、`matchedGeometryEffect`、`TimelineView` + `Canvas`、Metal 着色器（`.layerEffect`） | Composition API（表达式动画、隐式动画）、Connected Animation、可选 Lottie | `Behavior` / `States` / `Transitions`、`ParticleSystem`、`ShaderEffect` |
| 导航结构 | `NavigationSplitView` 侧栏 + 工具栏 | `NavigationView` + `TitleBar` 自定义 | 自绘侧栏 + `StackView` |
| 原生能力 | `MenuBarExtra` 菜单栏托盘、`.commands` 菜单与快捷键、令牌存钥匙串、`NSSavePanel` 导出、`ImageRenderer` 出卡片图、`Settings` 场景（⌘,）、触控板触感反馈 | 托盘图标、键盘加速键、令牌存凭据保险箱（PasswordVault）、文件保存选择器导出 | `QSystemTrayIcon` 托盘、`Shortcut`、令牌存系统密钥链（keyring）、`FileDialog` 导出 |

每端开工前先出一页「视觉方案」（关键画面草图 + 招牌时刻的做法），确认后再实现。

### 5.1 Qt / PySide 的平台定位

- **以 Linux 为主要目标**，macOS、Windows 上也能运行，但不是重点。
- **开发在 mac 上进行**（PySide6 跨平台），**Linux 效果在 Windows 主机的 WSL2 里验证**：Windows 11 自带 WSLg 可以直接显示 Linux 窗口；Windows 10 用 GWSL 之类的 X 服务器。
- WSL 里的 Linux 桌面服务不完整，以下几项必须能降级：
  - 托盘（依赖状态栏宿主）→ 不可用时不显示托盘图标；
  - 系统密钥链（Secret Service，如 gnome-keyring）→ 不可用时令牌存应用数据目录的本地文件；
  - 模糊、着色器、粒子等效果**不降级**：软件渲染（llvmpipe）下也完整保留（2026-11-29 定）。
- **可行性已验证（2026-11-29，结论：可行）**。环境：Windows 11（build 26300）、WSL 3.0.5、WSLg 1.0.79、Ubuntu 24.04、16 核 / 15 GB、显卡 Radeon RX 550。
  - **不需要 GWSL**：WSLg 自带 Wayland / X 显示，Linux 窗口直接出现在 Windows 桌面。
  - **PySide6 6.12 用 uv 装在用户目录即可**（不需要 sudo）。Wayland 插件开箱可用；X11 插件缺 `libxcb-cursor0`、`libxkbcommon-x11-0` 等 8 个库，用 `apt-get download` + `dpkg -x` 免 sudo 补齐后也能用（正式用时让有 sudo 的人 `apt install` 一次更省事）。
  - **渲染走软件（llvmpipe）**：带模糊（`MultiEffect`）+ 粒子 + 动画的测试窗口约 40 fps，中文显示、模糊、粒子、半透明叠加都正确。Mesa 的 d3d12 驱动能识别显卡（离屏 OpenGL 上下文报告 `D3D12 (Radeon RX550)`），但一旦渲染到窗口就崩溃或卡死（Wayland、X11、单线程渲染循环都一样）；Vulkan（dozen）驱动包未取到。实测软件渲染下这些效果都能跑，所以不为软件渲染减配：粒子、模糊、着色器与 GPU 渲染时一致（2026-11-29 定）。
  - **桌面服务全部缺失**：没有托盘宿主（StatusNotifierWatcher）、通知服务（org.freedesktop.Notifications）、密钥链（Secret Service）、门户（xdg-desktop-portal）——按上面的降级方案处理，实现时用这套环境验证降级路径。
  - 试跑环境留在 WSL 的 `~/hellotime-qt-probe`（PySide6 虚拟环境与补齐的 X11 库）与 `~/.local/bin/uv`，开发 Qt 端时直接复用。

### 5.2 SwiftUI 视觉方案「霜与光」（第三稿已确认并实现，2026-11-29）

可交互原型：`desktop/swiftui/prototype/index.html`。预览方式：`launch.json` 的 `prototype-v2-merged`（仓库根目录起静态服务 :5530），打开 `/desktop/swiftui/prototype/`。网页只能近似 Liquid Glass 和 Metal 着色器的效果，每屏下方写明真正实现时用的 API。目标系统 macOS 26+（本机 macOS 27 / Xcode 27），可以直接用 Liquid Glass。原型窗口上方模拟了 macOS 菜单栏（含托盘图标）；原型里的通知横幅已随功能裁掉，以实现为准；顶部按钮可切换登录态、后端在线 / 离线、减少动态效果。

**核心意象**：封存的胶囊是结霜的玻璃，开启是化霜透光。材质本身就承载业务含义，不只是装饰：
- **霜**（冷青）表示封存中；
- **光**（暖橙）表示已开启。

全应用只有这两个语义色，其余交给系统材质与文字层级。明暗默认跟随系统，侧栏底部可手动切换。

**信纸也是玻璃，不是实色纸**：写信页是一块「霜」玻璃（冷青色调、淡横线），写完封进去正好接上「结霜」；开启后的信是一块「光」玻璃（暖橙色调、顶部透光）。两者都透出窗口背景，明暗模式下都不会出现大块白色或黑色。

| 画面 | 内容（与 react-ts / Web 壳一致） | 原生做法 |
|---|---|---|
| 窗口 / 导航 | 侧栏：首页、胶囊广场、写一枚、开启胶囊、关于；登录后加我创建的、我收藏的、账号设置。侧栏底部：未登录显示登录 / 注册，已登录显示头像昵称与退出；最下面是连接标记 +「SwiftUI × 后端名」。 | `NavigationSplitView`，侧栏是浮在窗口里的玻璃面板；背景是缓慢流动的 `MeshGradient`。 |
| 首页 | 标语与写一枚入口、快速输码、此刻时钟、「广场上最受期待的一枚」、四格概览、「广场上的新胶囊」三张卡片（去胶囊广场看全部）。 | 同下方卡片。 |
| 胶囊广场 | 独立菜单：搜索（标题或昵称）、筛选（带计数）、排序在窗口工具栏；卡片网格与分页；后端不可用、搜不到各有空态。 | 未开启卡片是霜面（材质 + Metal 噪声着色器，悬停随光标发亮），显示倒计时与进度条；已开启卡片清透、暖色描边、显示摘要。 |
| 胶囊详情 | 未开启：倒计时与「归零会自己打开」；已开启：整封信。收藏、复制胶囊码、**导出胶囊**；未进广场的有「仅凭码可见」提示。 | 进度环围着胶囊，数字向下滚动；最后 1 小时环变暖并呼吸，霜变薄；归零自动开启。 |
| 开启 | — | 四拍约 3 秒，可点击跳过：环闪光收起 → 化霜、落水滴 → 盖子弹开 → 「光」玻璃信展开，正文逐行由模糊变清晰（`TextRenderer`）。 |
| 开启胶囊 | 8 位码输入、错误提示；登录后列出「我封存过的胶囊」。 | 8 块玻璃格在一个 `GlassEffectContainer` 里，找到后融成一条再进详情。 |
| 写一枚 | 标题、正文、AI 代笔、灵感推荐、开启时间、发布到广场、三条封存规则；未登录弹「登录后才能写胶囊」。 | 「霜」玻璃信纸；自绘时间刻度尺（对数刻度、整刻度磁吸 + 触控板轻震），快捷项同 Web，自绘日历加时分滚轮微调。 |
| 封存 | 回执：胶囊码、标题、开启时间、沉睡时长、属性；复制 / 查看 / 再写一枚。 | 约 2.5 秒：信纸折起飞进胶囊 → 盖子合上 → 霜铺满 → 火漆印 → 回执。 |
| 导出胶囊 | 对话框：胶囊码（从当前胶囊页 / 回执 / 剪贴板预填并注明来源）、格式 JSON / Markdown / 卡片图 PNG；写信页有未封存内容时提示「离开并导出」。文件格式照 `spec/desktop/shell.md` §3.3。 | 入口：详情页按钮、「胶囊」菜单 `⌘E`、托盘。直接调 `GET /capsules/{code}`，PNG 用 `ImageRenderer`，保存用 `NSSavePanel`（默认「下载」目录）。 |
| 菜单 / 托盘 | 应用菜单：关于、设置 `⌘,`；「胶囊」菜单：写一枚 `⌘N`、开启胶囊 `⌘O`、导出胶囊 `⌘E`。托盘：连接状态、我创建 / 收藏的即将开启的胶囊（倒计时）、快捷入口。 | `.commands`、`MenuBarExtra(.window)`。 |
| 我创建的 / 我收藏的 | 共用页头（头像、昵称、邮箱、三项统计）；列表带徽章、点码复制、删除二次确认 / 取消收藏后从实际条数续页。 | 原生 `List`（右键菜单、⌫ 删除），`.confirmationDialog` 确认。 |
| 账号设置 | 邮箱只读、昵称（冲突就地提示）、头像十选一、修改密码；「本机」开关：在菜单栏显示图标。 | 同一页面也挂在 `Settings` 场景上（⌘,）；本机开关存 `@AppStorage`。 |
| 登录 / 注册 | 文案与字段同 Web（注册含头像十选一）。 | 窗口上的 sheet；令牌存钥匙串，单飞刷新用 `actor`。 |
| 关于 | 标语、此刻运行的技术栈（前端 desktop/swiftui，后端来自 `/health`）、它能做什么、四条原则、源码与许可；「两套皮肤」一条改为「昼夜两色」。应用菜单「关于 HelloTime Pro」打开此页。 | 后端离线时连接标记变红、后端卡片显示离线。 |
| 收藏 | — | 心形弹性缩放 + 一圈小粒子，计数滚动；未登录弹「登录后才能收藏」。 |

「减少动态效果」打开时，所有招牌时刻都退为淡入淡出，信息不丢。

### 5.3 WinUI 3 视觉方案「破晓」（第一稿已确认并实现，2026-11-29）

已落地为 `desktop/winui3`（功能、验证记录见该目录 README，实现细节见 TECHNICAL_GUIDE）；实现时与下表不同的几处已在表中注明。

可交互原型：`desktop/winui3/prototype/index.html`。预览方式同上（`prototype-v2-merged`，打开 `/desktop/winui3/prototype/`）。原型模拟了 Win11 窗口（自绘标题栏 + 系统三键）和任务栏：右键应用图标出跳转列表，右下角通知区域图标出托盘浮层。每屏下方写明 WinUI 3 的真实做法。顶部按钮可切换登录态、后端在线 / 离线、明暗、减少动态效果。

**功能与文案同 SwiftUI 版（§5.2），风格不复刻。**

**核心意象**：封存的胶囊是夜色里的一扇窗，太阳藏在地平线下。时间走过越多，地平线越亮、太阳越高。时间到了，日出、推窗，读到那封晨光里的信。

全应用只有两个语义色：
- **夜**（深蓝）表示封存中；
- **晨**（暖金）表示已开启。

按钮、开关、选中态等交互控件一律用系统强调色，这是 Win11 应用的惯例。信笺同样不用实色纸：写信页是带淡蓝夜色的卡片，开启后的信是暖金 Acrylic。

| 画面 | Win11 做法 |
|---|---|
| 窗口 / 导航 | 窗口底 Mica，浮层 / 菜单 / 对话框 Acrylic，内容区是 Win11 设置页那种圆角浅层。自绘标题栏（`ExtendsContentIntoTitleBar`）保留系统三键与贴靠布局。`NavigationView` 左侧模式，汉堡按钮收成 48px 图标窄栏，悬停出 ToolTip、不拦点击；去掉默认竖条指示器。窄窗口时 `AdaptiveTrigger` 改排布、减列。 |
| 首页 | 左侧标语、写一枚 / 逛广场、快速输码、此刻时钟；右侧一扇夜窗，底部 Acrylic 条是「广场上最受期待的一枚」。下方四格概览与「广场上的新胶囊」。 |
| 胶囊广场 | 搜索 `AutoSuggestBox`、筛选 `SelectorBar`（带计数）、排序 `ComboBox`，都在工作区头部。卡片顶部一条小天幕：未开启是夜空 + 地平线下的太阳（高度 = 封存进度），3 小时内到期开始泛白、倒计时变暖；已开启是日出后的晨光。悬停时一团径向高光跟随光标（原拟 Composition `PointLight`）。自写的自适应网格面板 + Composition 进场错开动画。 |
| 胶囊详情 | 顶部 `BreadcrumbBar`。左侧夜窗（十字窗棂分两扇）里是倒计时，数字上下滑入；最后 1 小时天幕转黎明。右侧 `SettingsCard` 列表：封存于、开启时间、沉睡时长、胶囊码（复制），下面是收藏与导出。 |
| 开启 | 约 3 秒，可点击跳过：太阳越过地平线 → 光芒旋转扩散（楔形光芒 + Composition 旋转淡入，未用 `SpotLight`）→ 两扇窗以 Y 轴向外推开（透视 3D）→ 晨光信笺浮出，正文逐行显现。 |
| 开启胶囊 | 8 个 Fluent 输入格（底边强调线），整码粘贴填满；找到后合拢成一条再进详情（实现为格子合拢 + 详情页 `DrillIn` 过渡，未用 `ConnectedAnimation`）；输错 `InfoBar` + 抖动。登录后列出「我封存过的胶囊」。 |
| 写一枚 | 开启时间用自绘**地平线拨盘**：太阳沿半圆弧从左地平线（1 分钟后）经天顶滑到右地平线（10 年后），对数刻度，弧线从黄昏渐变到深夜。整刻度磁吸并有 `ElementSoundPlayer` 轻响，支持方向键 / 滚轮；快捷项同 Web，另有日历浮层与时分微调。`ToggleSwitch` 控制是否发布到广场。 |
| 封存 | 约 3 秒：信笺落进窗里 → 两扇窗合上 → 太阳落下、天幕入夜 → 锁扣上 → 回执 `ContentDialog`。 |
| 导出胶囊 | `ContentDialog`：胶囊码预填并注明来源，格式用单选按钮（JSON / Markdown / 卡片图 PNG），`FileSavePicker` 保存；入口为详情页、`Ctrl+E`、跳转列表、托盘。 |
| 任务栏 / 托盘 | 跳转列表（`JumpList`）：写一枚、开启胶囊、导出胶囊。通知区域图标（H.NotifyIcon.WinUI）：连接状态、即将开启的胶囊（倒计时）、快捷入口。快捷键 `Ctrl+N` / `Ctrl+O` / `Ctrl+E`（`KeyboardAccelerator`）。不发系统通知。 |
| 我创建的 / 我收藏的 | 页头 `PersonPicture` + 三项统计；`ListView`，右键 `MenuFlyout`、`Delete` 键删除，`ContentDialog` 确认，行折叠退场，从实际条数续页。 |
| 账号设置 | Win11 设置页风格的 `SettingsCard` / `SettingsExpander`：邮箱只读、昵称、头像十选一、修改密码；「本机」开关：在通知区域显示图标。 |
| 登录 / 注册 / 关于 | 登录、注册是 `ContentDialog`，令牌存 `PasswordVault`。关于页内容同 SwiftUI 版（技术栈小标题、正文不截断）。 |
| 收藏 | 心形 Composition 缩放（先缩后弹）+ 一圈小点散开（`AnimatedIcon` 只有系统自带动画源，没有心形）；未登录弹「登录后才能收藏」。 |

字体用 Segoe UI Variable（数字用 Display 字重）。「减少动态效果」打开时同样退为淡入淡出。

### 5.4 Qt / PySide 视觉方案「花期」（已实现，2026-12-01）

可交互原型：`desktop/qt-pyside/prototype/index.html`。预览方式同上（`prototype-v2-merged`，打开 `/desktop/qt-pyside/prototype/`）。原型模拟了三种 Linux 桌面，顶部按钮切换：
- **Ubuntu · GNOME**：顶栏 + 左侧 Dock，托盘图标在顶栏右侧；
- **KDE Plasma**：底部面板，Breeze 标题栏；
- **WSLg**：没有桌面外壳，演示降级路径。

右键启动器图标出 `.desktop` 快捷操作，点托盘图标出托盘菜单。另外可切换强调色、明暗、窄窗口（自适应）、登录态、后端在线 / 离线、减少动态效果。每屏下方写明 Qt Quick 的真实做法。

**功能与文案同 SwiftUI 版（§5.2），风格不复刻。**

**界面语言**：参照 GNOME HIG（libadwaita），这是 Linux 上最通行的现代应用规范。Qt Quick 用 `Basic` 样式打底，自写一套 HeaderBar、侧栏、圆角列表（boxed list）、胶囊按钮、Toast 组件。在 KDE Plasma 下改用服务端装饰（Breeze 标题栏）和 KDE 的强调色。字体取系统字体：Ubuntu Sans、Adwaita Sans 或 Noto Sans。

**核心意象**：信是一颗种子，开启时间就是它的花期。
- 封存：把信折成种子，埋进土里（时间胶囊本来就是埋进土里的东西）；
- 时间流逝：时间走过越多，芽在土里长得越高；
- 开启：到期破土、开花，信从花下展开。

全应用只有两个语义色，取自 GNOME 调色板：
- **土**（棕）表示封存中；
- **芽**（绿）表示已开启。

交互控件用系统强调色：经 xdg-desktop-portal 读取，Ubuntu 是橙、KDE 是 Breeze 蓝，读不到时用 Adwaita 蓝。信纸同样不用实色纸：写信页是一张淡土色的「种子纸」（纸纤维 + 种子点），开启后的信是淡绿色卡片。

| 画面 | Linux / Qt Quick 做法 |
|---|---|
| 窗口 / 导航 | 左右两栏（libadwaita `NavigationSplitView` 形态）：侧栏与内容各有一条与底色融为一体的 header bar，主菜单 ☰（F10）在侧栏头部，侧栏开关（F9，整栏收起 / 展开，存 `~/.config/hellotime-pro/prefs.json`）在内容头部。GNOME / WSLg 用客户端装饰（`FramelessWindowHint` + `startSystemMove/Resize`），按钮布局读系统设置；KDE 用服务端装饰。窗口窄于 600px 时侧栏收进覆盖层，底部换成视图切换条。 |
| 主菜单 | 明暗三选一（跟随系统 / 浅 / 深）、写一枚、开启胶囊、导出胶囊、账号设置 `Ctrl+,`、键盘快捷键 `Ctrl+?`（快捷键一览窗口）、关于、退出。 |
| 首页 | 左侧标语、写一枚 / 逛广场（胶囊按钮）、快速输码、此刻时钟；右侧一块土层剖面卡片，底部一行是「广场上最受期待的一枚」。下方四格概览与「广场上的新胶囊」。 |
| 胶囊广场 | 可收起的搜索栏（头部放大镜或 `Ctrl+F`）、筛选切换组（带计数）、排序下拉。卡片顶部是一条土层剖面：封存中是土里的种子和嫩芽（芽高 = 封存进度），3 小时内到期地面开裂、透出光；已开启是破土后的叶与花。悬停时芽轻轻摇摆。`GridView` + 进场错开动画；后端不可用、搜不到用状态页（大图标 + 标题 + 说明 + 重试）。 |
| 胶囊详情 | 头部：返回、复制胶囊码、导出。左侧大剖面，倒计时浮在天上，数字上下滚动；最后 1 小时芽尖逼近地面、地面裂开透光、芽摆得更快。右侧圆角列表：封存于 / 开启时间 / 沉睡时长 / 胶囊码，下面是收藏与导出。 |
| 开启 | 约 3 秒，可点击跳过：地面裂开、碎土飞起（`ParticleSystem`）→ 芽破土、两片叶展开 → 花苞绽开、花粉飘散 → 信从花下展开，正文逐行显现。土层、芽和花用 `QtQuick.Shapes` 绘制；软件渲染时也不减粒子与特效。花摇曳时只摆地上部分，转轴在破土点，与土下的茎和根不断开。 |
| 开启胶囊 | 状态页布局，8 个分格输入，整码粘贴填满；找到后格子合拢成一条再进详情；输错时格子左右抖一下（GNOME 登录框那种），下面出红字。登录后列出「我封存过的胶囊」。 |
| 写一枚 | 开启时间用自绘**土层深度尺**：地面 = 1 分钟后，越往下越久，最底的岩层 = 10 年后，对数刻度（锚点同前两端）。拖动种子往下埋：埋得越深，睡得越久。整刻度磁吸；方向键 / 滚轮 / PageUp / PageDown 可调；快捷项同 Web，另有月历 + 时分加减框的 popover。「发布到胶囊广场」是开关行。 |
| 封存 | 约 3 秒：信纸折小成一颗种子 → 落进土里，埋到选定的深度 → 碎土落下 → 地面插上一块写着胶囊码的小木牌 → 回执对话框（码逐位定格）。 |
| 导出胶囊 | 对话框：胶囊码预填并注明来源，格式是三选一的列表行（JSON / Markdown / 卡片图 PNG）。保存走 QML `FileDialog` → xdg-desktop-portal 的 FileChooser（GNOME 是 GTK 选择器，KDE 是 KDE 的），默认 XDG「下载」目录；入口有详情页、`Ctrl+E`、启动器快捷操作、托盘。 |
| 托盘 / 启动器 | 托盘：`QSystemTrayIcon`，在 Linux 上走 StatusNotifierItem + DBusMenu。菜单由桌面画，自动跟随桌面主题，内容是连接状态、即将开启的胶囊（倒计时）和快捷入口；图标用单色符号图标。启动器右键：`.desktop` 的 `Actions=`（写一枚 / 开启胶囊 / 导出胶囊）。单实例：QtDBus 注册 `io.hellotime.Pro`，实现 `org.freedesktop.Application`，再次启动的进程调用 `ActivateAction` 后退出。不发系统通知。 |
| 我创建的 / 我收藏的 | 页头头像 + 三项统计；圆角列表，行首小图标（土里的种子 = 封存中，开了花 = 已开启）。右键菜单（复制胶囊码 / 导出 / 删除）、`Delete` 键删除，警告对话框确认（删除键红色），行收起退场，从实际条数续页。 |
| 账号设置 | GNOME 首选项页风格（居中窄栏 + 分组圆角列表）：邮箱只读、昵称输入行（冲突就地提示）、头像十选一、修改密码。「本机」三行都按实际环境显示：系统托盘图标开关（没有托盘宿主时变灰并说明原因）、登录凭据存在哪、当前渲染方式。 |
| 登录 / 注册 / 关于 | 登录、注册是对话框；令牌经 `keyring` 存 Secret Service（GNOME 密钥环 / KWallet）。关于页内容同 SwiftUI 版，主菜单「关于 HelloTime Pro」打开此页。 |
| 收藏 | 心形先缩后弹 + 一圈花瓣散开，计数同步变化；未登录弹「登录后才能收藏」。 |

**明暗、强调色与降级**：
- **明暗**：用 `Qt.styleHints.colorScheme`（Qt 6.5+，读门户的 `color-scheme`）。
- **强调色**：QtDBus 读门户的 `org.freedesktop.appearance accent-color`。
- **减少动态效果**：读 GNOME 的 `enable-animations` 或 KDE 的 `AnimationDurationFactor`，`HT_MOTION` 可覆盖。打开时所有招牌时刻都退为淡入淡出。
- **WSLg 降级**（照 §5.1）：
  - 没有托盘宿主，就不显示托盘图标；
  - 没有 Secret Service，令牌存 `~/.local/share/hellotime-pro/auth.json`（权限 0600）；
  - 没有门户，用 Qt 自带的文件对话框。
- **软件渲染不降级**：WSLg 的 llvmpipe 下粒子、着色器与动效和 GPU 渲染时完全一样。

**实现与原型的差异**

- 应用标识沿用 SwiftUI / WinUI 3 的共用图标。关于页沿用两端的前后端双栏、技术栈图标行、功能网格和四条原则，页首保留「花期」插画。

- 网络事件循环使用已确认的 qasync 0.28.0。QtAsyncio 的 `create_connection()` 尚未实现，同一客户端在 qasync 下请求 health 返回 200。
- 植株通过分组旋转摇曳。地下茎与地上茎共享破土点；土粒使用平铺纹理，裂缝暖光使用 Qt Quick MultiEffect。
- 展信以正文换行为单位依次出现；长段落自动折行后的各行一起显现。页面历史由 Python 管理，QML 通过 Loader 切换页面。
- macOS Metal 与 WSLg llvmpipe 均跑过明暗和实际写入巡检。WSLg 缺少完整桌面门户和托盘宿主，系统菜单、门户及交互动效仍需在对应桌面目视验收。详见[验证记录](../desktop/qt-pyside/README.md)。

## 6. 跨平台的两端：Flutter 与 JavaFX

### 6.0 Flutter：桌面三端一致

- **只做桌面三端**：macOS、Windows、Linux。手机端暂不纳入（手机端以后可能采用和 Web 一样的双皮肤，另行讨论）。
- **单独建工程 `desktop/flutter`**，不与 `mobile/flutter/app` 共用：两边以后的设计方向可能不同，共用会把设计绑在一起，桌面升 2.0 时也会牵动仍停在 1.x 的手机端。
- **一套自绘设计**：三个平台外观、动效完全一致，这正是要展示的 Flutter 特点；只在窗口标题栏、菜单这类系统集成处按平台接入。
- **Flutter 特色**：`CustomPainter` 绘制胶囊与开启效果、`FragmentProgram` 着色器、`Hero` 页面过渡、隐式 / 显式动画组合。
- **构建**：Flutter 不能交叉编译桌面程序——macOS 在本机构建；Windows 在远端 Windows 主机构建；Linux 在该主机的 WSL2 里构建并运行（与 Qt 的 Linux 验证共用环境）。

### 6.1 Flutter 视觉方案「时砂」（macOS 已实现，2026-12-01）

可交互原型：`desktop/flutter/prototype/index.html`。预览方式同上（`prototype-v2-merged`，打开 `/desktop/flutter/prototype/`）。顶部可在 macOS / Windows / Linux 之间切换，**内容区不变**，只有标题栏、菜单、托盘随平台变化：
- **macOS**：红绿灯，系统菜单栏，菜单栏托盘；
- **Windows**：自绘标题栏，窗内菜单条，三键，通知区域托盘；
- **Linux**：自绘标题栏，窗内菜单条，GNOME 式圆形按钮，顶栏托盘。

另外可切换明暗、窄窗口、登录态、后端在线 / 离线、减少动态效果。每屏下方写明 Flutter 的真实做法。

**功能与文案同 SwiftUI 版（§5.2），风格不复刻。**

**核心意象**：封存的胶囊是一只正在流沙的沙漏，上半是剩下的时间，下半是已经走过的时间。时间到了，最后一粒落下，沙漏翻转、玻璃散去，沙粒飞起来，排成那封信的字。

**配色与字体**：
- **配色**：一颗「砂色」种子色经 `ColorScheme.fromSeed` 推导出明暗两套。两个语义色：
  - **砂**（primary）表示封存中；
  - **墨**（tertiary，蓝）表示已开启，取「沙化为墨」之意。
- **控件**：按钮、开关、选中态都用这套 primary，**不跟系统强调色**，三端一致优先。
- **字体**：随应用打包（Noto Sans SC + 数字用 Space Grotesk），不依赖系统字体。
- **信纸**：写信页是淡砂色的「沙纸」，开启后的信是淡蓝色卡片，都不用实色纸。
- **材质也自己画**：不依赖 Mica 或毛玻璃，窗口底是一层缓慢漂移的沙雾（`FragmentShader`）加细颗粒，面板用 `BackdropFilter`。

| 画面 | Flutter 做法 |
|---|---|
| 窗口 / 导航 | `window_manager`：macOS 透明标题栏；Windows / Linux 隐藏系统标题栏后自绘，保留拖动与贴靠。可伸缩的 `NavigationRail`（展开 240 / 收起 88，选中项是 M3 胶囊指示器，不用竖条）；`LayoutBuilder` 断点：内容区窄于 900 改单列，窗口窄于 600 换底部 `NavigationBar`。明暗切换用圆形揭开：截一帧旧主题，用 `ClipPath` 从按钮处扩散出新主题。 |
| 菜单 / 快捷键 | 菜单「胶囊」（写一枚 / 开启胶囊 / 导出胶囊）、「视图」、「帮助」：macOS 走 `PlatformMenuBar` 进系统菜单栏，Windows / Linux 是窗内 `MenuBar`。`Shortcuts` + `Actions`，macOS 用 ⌘，其余用 Ctrl。 |
| 首页 | 左侧标语、写一枚 / 逛广场、快速输码、此刻时钟；右侧一只实时流沙的大沙漏（`CustomPainter` + `Ticker`），对应「广场上最受期待的一枚」，点它进详情。下方四格概览与「广场上的新胶囊」。 |
| 胶囊广场 | M3 `SearchBar`、带计数的 `SegmentedButton`、`DropdownMenu` 排序；`SliverGrid` 逐张错开进场。卡片左侧小沙漏：上下沙量 = 剩余 / 已过，3 小时内到期发光；已开启的沙漏摘掉了盖、飘出墨点。悬停时卡片跟着光标 3D 倾斜（`Matrix4` 透视）加高光。点卡片用 `OpenContainer` 容器变换长成详情页。 |
| 胶囊详情 | 左侧大沙漏，流沙是粒子；最后 1 小时流速加快、沙漏泛光呼吸。下面天 / 时 / 分 / 秒每秒刷新，旧数字像沙一样塌落，新数字聚拢（`AnimatedSwitcher`）。右侧圆角列表：封存于 / 开启时间 / 沉睡时长 / 胶囊码，下面是收藏与导出。 |
| 开启 | 约 4 秒，可点击跳过：最后一粒落下 → 沙漏带弹簧回弹翻转（`SpringSimulation`）→ 玻璃散去、沙粒旋起 → 沙粒飞向信的每个字形，边飞边由砂色变成墨色 → 换成真正的文字。落点取自 `TextPainter` 排版后的像素，与最终文字位置重合。 |
| 开启胶囊 | 8 个输入格，整码粘贴时字符依次落进格子；找到后合拢成一条（`AnimatedContainer`），再容器变换进详情；输错时弹簧式抖动、出红字。登录后列出「我封存过的胶囊」。 |
| 写一枚 | 开启时间用自绘**时间螺旋**：圆心是「此刻」，沿阿基米德螺旋往外越久，最外圈是 10 年后；对数刻度，锚点同前三端。拖动那粒沙沿螺旋走，可以甩：松手后按速度滑行（`FrictionSimulation`），停在整刻度附近时被弹簧吸过去。方向键 / 滚轮 / PageUp / PageDown 可调；快捷项是 M3 `FilterChip`，点了沙粒沿螺旋补间过去；旁边的小沙漏装多少沙 = 睡多久。另有月历 + 时分加减。 |
| 封存 | 约 3.5 秒：信纸化成约 900 粒沙 → 沿弧线落进沙漏下半 → 沙漏弹簧翻转，沙从上半开始往下流 → 盖上一枚「封」字印 → 回执（胶囊码逐字落定）。 |
| 导出胶囊 | M3 对话框：胶囊码预填并注明来源，格式用 `SegmentedButton`（JSON / Markdown / 卡片图 PNG）；`file_selector` 调各平台的系统保存框，PNG 用 `RepaintBoundary.toImage`。入口为详情页、⌘/Ctrl+E、胶囊菜单、托盘。 |
| 托盘 | `tray_manager`（macOS 菜单栏 / Windows 通知区域 / Linux AppIndicator），菜单内容是连接状态、即将开启的胶囊（倒计时）和快捷入口；Linux 没有托盘宿主时不显示。不发系统通知。 |
| 我创建的 / 我收藏的 | 页头头像 + 三项统计；列表行首小沙漏，右键 `MenuAnchor`（复制胶囊码 / 导出 / 删除），Delete 键删除；M3 `AlertDialog` 确认，行用 `SizeTransition` 收起退场，从实际条数续页。 |
| 账号设置 / 登录 / 注册 / 关于 | 账号设置：M3 分组卡片，邮箱只读、昵称（冲突就地提示）、头像十选一、修改密码；「本机」是托盘开关和凭据存放位置。登录、注册是 M3 对话框，令牌经 `flutter_secure_storage` 存系统凭据库（钥匙串 / 凭据管理器 / libsecret）。关于页内容同前三端。 |
| 收藏 | 心形先缩后弹 + 一圈沙粒散开，计数同步；未登录弹「登录后才能收藏」。 |

**macOS 实现与设计稿的差异**

- 本轮交付 Apple Silicon macOS 程序。Windows 与 Linux 外壳、远端构建和三端像素对比延后。
- 工程放在 `desktop/flutter/app/`，同级保留三个入口脚本及原型。广场采用按宽度换列的 Wrap，使用与列表共用的卡片容器变换。
- 开启时在字形像素中采样并控制粒子总数；最终字形显示完整正文。命令、凭据实际落点和截图见 [Flutter README](../desktop/flutter/README.md)。

**技术栈**：Dart 3 + Flutter 桌面（Impeller），状态管理用 Riverpod，网络用 dio + `QueuedInterceptor` 做刷新单飞。原生接入：`window_manager`、`tray_manager`、`file_selector`、`flutter_secure_storage`。

**动效**：「减少动态效果」读 `MediaQuery.disableAnimations`（三端都映射到系统设置），打开时所有招牌时刻退为淡入淡出。软件渲染下（如 WSLg）不降级，粒子与着色器与 GPU 渲染时一致。

### 6.2 JavaFX：JVM 桌面（2026-12-01 新增）

**定位**：
- **JVM 生态的桌面端**：Java 21+ 与 OpenJFX，一份代码在 macOS / Windows / Linux 上运行，用 jpackage 打成各平台安装包。
- **与 Flutter 的对照**：两者都是三端一致，Flutter 靠自绘引擎；JavaFX 靠场景图 + CSS 样式表，窗口用系统原生装饰。
- **独有看点**：框架**自带 3D 场景图**（`SubScene`、`PerspectiveCamera`、`PhongMaterial`、光源）。这一端的胶囊做成真正可转动的 3D 物件，其他四端都做不到这一点。
- **开发与验证**：在本机 macOS 上进行（已有 JDK 21 / 26 与 Gradle 8.10）；Windows / Linux 视需要后补。

### 6.3 JavaFX 视觉方案「旋光」（macOS 已实现，2026-12-02）

已落地为 `desktop/javafx`（工程结构、命令与验证记录见 [`desktop/javafx/README.md`](../desktop/javafx/README.md) 与 [`TECHNICAL_GUIDE.md`](../desktop/javafx/TECHNICAL_GUIDE.md)）。

可交互原型：`desktop/javafx/prototype/index.html`。预览方式同上（`prototype-v2-merged`，打开 `/desktop/javafx/prototype/`）。网页用 WebGL 光线步进近似 JavaFX 的 3D 渲染。顶部可切换：
- **macOS / Windows / Linux**：只有系统标题栏、菜单栏、托盘和对话框按钮顺序会变；
- 明暗、窄窗口、登录态、后端在线 / 离线、减少动态效果。

每屏下方写明 JavaFX 的真实做法。

**功能与文案同 SwiftUI 版（§5.2），风格不复刻。**

**核心意象**：封存的胶囊是一枚旋紧的钛金属胶囊，接缝处有一圈光环，时间走过多少就亮多少。时间到了，两半反向旋开，霞光涌出，卷着的信展开。

两个语义色：
- **钛**（冷钢蓝）表示封存中；
- **霞**（珊瑚色）表示已开启。

按钮、选中态用系统强调色，经 `Platform.getPreferences().getAccentColor()` 读取。写信页是「钛箔」（冷钢蓝拉丝底纹），开启后的信是淡霞色卡片，都不用实色纸。整体像产品棚拍：深石墨或浅灰的影棚底，胶囊下方有投影。

| 画面 | JavaFX 做法 |
|---|---|
| 窗口 / 导航 | 系统原生装饰（`StageStyle.DECORATED`）。导航在左侧，与其他原生端一致：`BorderPane` 的 left 是一列 `ToggleButton`（同一个 `ToggleGroup`），依次是首页、胶囊广场、写一枚、开启胶囊；登录后加「我的」分组（我创建的、我收藏的、账号设置）；最后是关于。选中项是浅色块 + 强调色图标，不用竖条。底部是明暗切换、头像（点开有账号设置 / 退出登录）、连接标记「JavaFX × 后端名」。左上角按钮把导航收成 64px 图标窄栏（宽度用 `Timeline` 过渡，状态存 `java.util.prefs`），窄栏时悬停出 `Tooltip`；窗口很窄时自动收起。全部外观在 CSS 样式表里，明暗是两份样式表，跟随 `Platform.getPreferences().getColorScheme()`（JavaFX 22+），也可手动切换。 |
| 菜单 / 快捷键 / 对话框 | macOS 用 `MenuBar.setUseSystemMenuBar(true)` 进系统菜单栏，Windows / Linux 是窗内 `MenuBar`。快捷键用 `KeyCombination.SHORTCUT_DOWN`，macOS 自动是 ⌘，其余是 Ctrl。对话框按钮由 `ButtonBar` 按平台排序（Windows「确定」在前，macOS / Linux「取消」在前）。通知用 ControlsFX `NotificationPane`（从顶部滑下）。 |
| 首页 | 左侧标语、写一枚 / 逛广场、快速输码、此刻时钟；右侧一枚真 3D 胶囊在展台上慢慢自转（`SubScene` + `PerspectiveCamera` + `TriangleMesh` + `PhongMaterial` + `PointLight`），对应「广场上最受期待的一枚」。光环是自发光贴图，按进度画进 `WritableImage`。下方四格概览与「广场上的新胶囊」。 |
| 胶囊广场 | 搜索框（带清除按钮）、筛选 `ToggleButton` 组（带计数）、排序 `ComboBox`。卡片像陈列柜：顶部一张胶囊「棚拍」，由同一个 3D 场景按状态 `snapshot()` 成图缓存；已开启的两半分开、透出霞光。悬停时上浮、胶囊图轻转；底部用自带的 `Pagination` 控件。 |
| 胶囊详情 | 左侧是可以用鼠标拖动旋转的 3D 胶囊，松手带惯性；下面是**翻页时钟**，每个数字上半页绕 X 轴翻下（`RotateTransition`）。最后 1 小时光环转暖、呼吸（`Bloom`），自转加快。右侧 `GridPane` 信息表：封存于 / 开启时间 / 沉睡时长 / 胶囊码，下面是收藏与导出。 |
| 开启 | 约 3.5 秒，可点击跳过：胶囊转正、光环合拢 → 两半反向旋开，向两侧滑开 → 霞光涌出（发光的信卷 + `Bloom`）→ 信从中间向上下展开，正文逐行显现。 |
| 开启胶囊 | 8 块金属铭牌式输入格，整码粘贴自动填满；找到后合拢成胶囊形再进详情；输错时左右抖一下、出红字。登录后列出「我封存过的胶囊」。 |
| 写一枚 | 开启时间用自绘**保险箱旋钮**：指针固定在顶部，像拧密码盘一样拧，越往右拧睡得越久，最右是 10 年后；对数刻度，锚点同前几端。每到整刻度「咔」一下停住；方向键 / 滚轮 / PageUp / PageDown / Home / End 可调。快捷项点了旋钮用 `Timeline` 转过去；另有月历 + `Spinner`。「发布到胶囊广场」是 `CheckBox`。 |
| 封存 | 约 3.3 秒：信纸卷成一卷 → 放进张开的胶囊 → 两半合上、反向旋紧 → 接缝光环扫一圈，刻上胶囊码 → 回执（胶囊码在金属铭牌上逐字刻亮）。 |
| 导出胶囊 | `Dialog`：胶囊码预填并注明来源，格式是分段 `ToggleButton`（JSON / Markdown / 卡片图 PNG）；`FileChooser.showSaveDialog` 调系统保存框，PNG 用 `Node.snapshot`。入口为详情页、⌘/Ctrl+E、胶囊菜单、托盘。 |
| 托盘 | `java.awt.SystemTray` + `TrayIcon`（原生菜单），内容是连接状态、即将开启的胶囊（倒计时）和快捷入口；托盘开着时关窗只隐藏（`Platform.setImplicitExit(false)`）。不发系统通知。 |
| 我创建的 / 我收藏的 | 页头头像 + 三项统计；`ListView` + 自定义 `ListCell`，行首是胶囊快照。右键 `ContextMenu`（复制胶囊码 / 导出 / 删除），Delete 键删除，`Alert` 确认，行收起退场，从实际条数续页。 |
| 账号设置 / 登录 / 注册 / 关于 | 账号设置用 `TitledPane` 分组 + `GridPane` 两列表单：邮箱只读、昵称（冲突就地提示）、头像十选一、修改密码。「本机」三行：托盘开关、凭据存放位置（java-keyring → 钥匙串 / 凭据管理器 / Secret Service）、本机偏好（`java.util.prefs`）。登录、注册是 `Dialog`。关于页内容同前几端。 |
| 收藏 | 心形先缩后弹 + 一圈霞色光环扩散；未登录弹「登录后才能收藏」。 |

**技术栈（实装）**：
- **语言与界面**：OpenJDK 26.0.1（编译目标 Java 23+，record / sealed / 模式匹配），OpenJFX 25.0.5（FXML + CSS + 3D），ControlsFX 11.2.7；
- **网络**：JDK 自带的 `java.net.http.HttpClient`，用一个共享的 `CompletableFuture` 做刷新单飞；
- **其他**：Jackson 2.21.2 解析 JSON，java-keyring 1.0.4 存凭据（不可用时退回本地 0600 文件），`java.util.prefs` 存本机偏好；
- **构建与测试**：Gradle Wrapper 9.9.3 + `org.openjfx.javafxplugin:0.1.0`，`PACKAGE=1 ./build` 用 jpackage 打包 macOS `.app`，JUnit 5 + JDK 自带 `HttpServer` 桩测逻辑层（22 项）。

**macOS 实现与设计稿的差异**：
- 本轮交付 macOS（Apple Silicon）验证版，代码保持跨平台；Windows / Linux 的窗口、菜单、按钮顺序与托盘路径留待后续实机验证。
- 2.0 头像采用运行时解析 `spec/avatars/v2/*.svg` 构造原生 JavaFX 矢量 `Shape` 的方案，不依赖外部栅格化工具；为遵守「不用紫色」视觉红线，`specter` 头像底色使用冷灰蓝。
- 搜索框采用自写带清除按钮的 `HBox + TextField`（与 CSS 主题及码点限长直接契合），未引入 ControlsFX `CustomTextField`；通知条使用 ControlsFX `NotificationPane`。
- 保险箱旋钮整刻度吸附采用顶部指针轻跳视觉反馈，未附加 `AudioClip` 音效。
- 截图巡检模式为避免触发 macOS 钥匙串授权弹窗并隔离用户配置，使用临时文件与内存偏好；真实菜单栏、托盘、快捷键、拖拽旋转与系统保存框需在本机桌面目视复核。

**动效**：「减少动态效果」读 `Platform.getPreferences().isReducedMotion()`（JavaFX 24+，支持 `HT_MOTION` 覆盖），打开时招牌时刻退为淡入淡出。

## 7. 验证

- 不动后端，所以不跑契约测试；业务数据靠 `./scripts/db reset --seed` 的演示数据。
- 构建与运行环境：SwiftUI、Qt（日常开发）、Flutter（macOS）在本机；WinUI 3、Flutter（Windows）在远端 Windows 主机；Qt 与 Flutter 的 Linux 版在该主机的 WSL2 里。
- 每端：`./build` 编译通过；API 客户端与状态层有单元测试（刷新单飞、分页续页等）；运行时以 `:9080` 后端日志佐证接口调用（项目惯例，不用 computer-use 截图）。
- 视觉与动效由你在本机运行后目视确认。

## 8. 清理（已完成，2026-11-29）

| 内容 | 处理 |
|---|---|
| `admin/`（后端、原型、WinUI 远程构建脚本）、`spec/admin/`、`verify-admin-contract.sh`、`scripts/hellocore`、`docs/06-admin-console.md`、归档的旧管理端设计稿 | ✅ 已删除（git 历史保留）；WinUI 远程构建脚本已挪回 `desktop/winui3` |
| `hello web` | ✅ `scripts/hello` 合回标准库单文件（含文件锁与原子写状态），不再依赖 uv；环境变量覆盖与 `verify-hello-manager.sh` 保留，回归 13 项命令行 + 17 组老接口通过 |
| `CLAUDE.md`、`AGENTS.md`、路线图、需求文档里的管理端内容 | ✅ 已改为指向本文；需求文档恢复为「没有管理员角色」 |

## 9. 实施顺序

1. ✅ 清理（§8），回归测试通过。
2. ✅ **SwiftUI**：原生组的参考实现（2026-11-29 落地，`desktop/swiftui`，`hello start swiftui`，hello-ui 的「桌面原生」分组；功能 F1–F14、验证记录与签名注意事项见该目录 README）。
3. **Flutter「时砂」**：macOS 已实现，可用 `hello start flutter` 运行。Windows / Linux 延后。
4. ✅ **Qt / PySide**「花期」已实现（2026-12-01）。通过 `hello start qt-pyside` 运行，31 项离线单测通过；macOS 与 WSLg 均完成明暗截图和封存、到点开启、导出、删除巡检。
5. ✅ **WinUI 3**：2026-11-29 提前完成（`desktop/winui3`，`hello start winui3`，远端 Windows 主机构建、远程桌面目视；功能 F1–F14，逻辑层 18 项单测在本机跑，截图巡检含写路径自测，见该目录 README）。
6. ✅ **JavaFX「旋光」**（2026-12-02，macOS 已实现）：`desktop/javafx`，`hello start javafx` 运行；OpenJDK 26 + OpenJFX 25 + Gradle Wrapper 9.9.3；22 项离线单测与 `jpackage` `.app` 打包通过，完成明暗两套含写路径截图巡检与 FastAPI 日志核对（Windows / Linux 延后，详见该目录 README）。

## 10. 已定事项与待定

已定（2026-11-29）：
- Qt 以 Linux 为主，mac / Windows 也能运行；Linux 效果在 Windows 主机的 WSL2 里验证。
- Flutter 只做桌面三端，单独建工程；手机端（含是否采用双皮肤）以后再议。
- WinUI 3 的远端 Windows 主机仍可用（2026-11-29 已开机，`ssh` 可连，.NET 8.0.400 SDK）；用户可用远程桌面目视 Windows 端效果。

- WSL2 跑 Qt：已验证可行（§5.1），软件渲染约 40 fps，桌面服务需降级。

待定：
- Flutter Linux 版延后。2026-12-01 预检确认 WSL 有 cmake、ninja 和 pkg-config，缺 clang、GTK3、libsecret 和 AppIndicator 开发包；只找到 Windows SDK。尚未进行 WSL 构建。
