# SwiftUI 原生桌面端 · 技术指南

## 1. 结构

```
desktop/swiftui/
  project.yml           XcodeGen：HelloTimeKit（框架）+ HelloTime（应用）+ HelloTimeKitTests
  HelloTimeKit/         逻辑层：不依赖 SwiftUI，可单测
    Models.swift        2.0 契约模型（字段名逐字照搬 openapi），ISO 8601 解码兼容带 / 不带毫秒
    APIClient.swift     actor：拼 URL、解信封、带令牌、401 单飞刷新并重放
    TokenStores.swift   钥匙串 / 文件两种持久化，按签名方式自动选
    Stores.swift        Session、PlazaStore、MyListStore、CapsuleLoader、HealthMonitor（@Observable）
    CreateModel.swift   写一枚：草稿、上下限、预设、AI 代笔打字机、提交持锁
    Export.swift        导出格式（spec/desktop/shell.md §3.3）+ 保序 JSON 解析器
    Fmt.swift           时间说法（与 react-ts lib/fmt.ts 同一套规则）
  Sources/
    App/                场景与菜单、AppModel（导航 / 拦截 / 轻提示）、Notifier、Exporter、截图巡检
    Design/             配色、玻璃、网格渐变背景、Frost.metal 着色器、胶囊插画、进度环
    Views/              各页面
  Tests/                逻辑层单测（URLProtocol 桩）
  prototype/            视觉方案原型（HTML）
```

## 2. 与 React 参考前端的对应

| react-ts | SwiftUI |
|---|---|
| `api/client.ts`（模块级 `refreshing` Promise 做单飞） | `APIClient`（actor 隔离 + 共享的 `Task`；并发 401 都等同一个刷新任务） |
| `stores/auth.ts`（localStorage） | `Session` + `TokenStore`（钥匙串或应用数据目录） |
| `stores/plaza.ts`、`hooks/usePlazaHome.ts` | `PlazaStore`（请求序号防乱序、到点整页刷新） |
| `hooks/useCapsule.ts` 的 `awaitOpened` | `CapsuleLoader.awaitOpened()`（1s、2s… 最多 5s 一次，取消即停，404 停） |
| `hooks/useAccount.tsx` 的 `useMyList` | `MyListStore`（下一页 = 已显示条数 / 20 + 1，去重合并） |
| `hooks/useCreateCapsule.ts` | `CreateModel` |
| `hooks/useCodeOpen.ts` | `CodeOpener` |

## 3. 视觉与动效的做法

- **Liquid Glass**：
  - 面板用 `.glassEffect(.regular.tint(...), in: .rect(cornerRadius:))`，按钮用 `.buttonStyle(.glass / .glassProminent)`。
  - 侧栏是自己排的一块浮在窗口里的玻璃面板，没有用 `NavigationSplitView`。系统分栏给侧栏设了 140pt 的最小宽度，缩不成图标窄条；压栈的详情页还会被它提到自己的详情列里，挂在外面的窄条会被盖掉。
  - 收起侧栏不是完全隐藏，而是在 236 / 72 之间动画切换成图标窄条。窄条上悬停 250ms 后，用 popover 在右侧浮出名称（popover 能越出面板边界）。工具栏的「收起 / 展开」按钮挂在每个页面上，因为压栈后返回键会占掉导航位。
  - 窗口背景是 `TimelineView` 驱动的 3×3 `MeshGradient`，让玻璃有东西可以折射。
  - 压栈的详情页默认是不透明底色，所以详情页自己也铺一层背景。
- **霜着色器**（`Frost.metal`，`.layerEffect`）：
  - 按低频噪声偏移采样，模拟冰晶折射；两圈采样做柔化。
  - 均匀的白雾，加细颗粒和少量冰花，越靠边越厚；光标处发亮（卡片上用 `onContinuousHover`）。
  - 只提亮、不压暗，也不在透明处凭空长霜。
  - `hole` 参数控制从中心向外化霜。
  - 用 `FrostEffect: Animatable` 包装，`withAnimation` 时参数逐帧插值。
- **倒计时**：
  - `TimelineView(.periodic(by: 1))` 每秒刷新；数字用 `.contentTransition(.numericText(countsDown: true))` 向下滚动；进度环是 `Circle().trim`。
  - 最后 1 小时：环变暖并用 `phaseAnimator` 随秒呼吸，霜的厚度随剩余时间变薄，内部暖光变强。
- **开启**：
  - 四拍用 `Task` + `withAnimation` 串起来：环闪光收起 → 化霜加水滴 → 盖子弹开、胶囊退场 → 信件绕上边沿翻下（`rotation3DEffect`）。
  - 正文用 `TextRenderer`（`LineReveal`）逐行由模糊变清晰。
  - 点击任意处跳过；「减少动态效果」时直接到终态。
- **封存**：信纸折起 → 胶囊淡入 → 信卷出现 → 盖子落下（弹簧）→ 结霜 → 火漆印 → 回执；码字符滚动后定格。
- **8 位码**：8 块玻璃格放在一个 `GlassEffectContainer` 里，找到胶囊后间距归零，玻璃融成一条。真正的输入由一个看不见的 `TextField` 接管，整码粘贴、退格都交给系统。
- **时间刻度尺**：
  - `Canvas` 画刻度，按对数排布：1 分 / 1 小时 / 1 天 / 1 周 / 1 个月 / 半年 / 1 / 3 / 5 / 10 年。
  - `DragGesture` 拖把手，靠近整刻度时磁吸，并调用 `NSHapticFeedbackManager` 让触控板轻震。
  - 精确微调用自绘月历加时分滚轮（▲▼ 或上下拖动）。
- **信纸**：不用实色纸。写信页是冷青色调的「霜」玻璃，开启后的信是暖橙色调、顶部透光的「光」玻璃，明暗模式下都不出现大块白色或黑色。

## 4. 原生能力

| 能力 | 做法 |
|---|---|
| 菜单与快捷键 | `.commands`：应用菜单「关于」、「胶囊」菜单（写一枚 ⌘N / 开启胶囊 ⌘O / 导出胶囊 ⌘E），去掉默认的「新建窗口」把 ⌘N 让出来 |
| 设置窗口 | `Settings` 场景复用账号设置页，⌘, 打开 |
| 托盘 | `MenuBarExtra(.window)`：连接状态、我创建 / 收藏的即将开启的胶囊（倒计时）、快捷入口；「本机」开关可隐藏 |
| 系统通知 | `UNUserNotificationCenter` + `UNCalendarNotificationTrigger`：登录后同步我创建的、我收藏的未开启胶囊；封存、收藏时登记，删除、取消收藏、登出时撤销；点通知回到窗口播放开启 |
| 导出 | `NSSavePanel`（默认「下载」目录，文件名 `capsule-<码>.*`）。JSON 用原始响应体原样搬运；PNG 用 `ImageRenderer` 渲染一张卡片（它不渲染 Liquid Glass，所以卡片用实色加渐变） |
| 令牌 | 正式签名时存钥匙串，ad-hoc 开发构建存应用数据目录（原因见 README） |

与 Web 壳导出的差异：Web 壳只能借主窗口页面同源取数、在页面里出图；原生端直接调接口。导出结束后同样把主窗口带到该胶囊页。Markdown 页脚写「SwiftUI 原生端导出」，不写「桌面壳」。

## 5. 截图巡检（仅 Debug 构建）

开发时不需要「屏幕录制」权限，就能看到各页面的真实合成结果（含玻璃和着色器）：

```bash
HT_SNAPSHOT_DIR=/tmp/shots HT_SNAPSHOT_APPEARANCE=dark \
HT_SNAPSHOT_EMAIL=<演示账号> HT_SNAPSHOT_PASSWORD=<演示密码> \
  ".build/Products/Debug/HelloTime Pro.app/Contents/MacOS/HelloTime Pro"
```

- 演示账号与密码见 `spec/db/seed_demo.py`。
- 加 `HT_SNAPSHOT_WRITE=1` 会跑写路径自测：
  - 封存一枚 65 秒后开启的私密胶囊；
  - 截到最后一分钟、开启中途、开启后的信；
  - 收藏、取消收藏；
  - 三种格式导出到截图目录；
  - 最后删除，不留数据。
- 截图首选 `CGWindowListCreateImage` 抓自己的窗口。新 SDK 里它标为过时，所以运行时按符号取用；抓自己的窗口不需要权限。取不到时退回 `NSView.cacheDisplay`，这种方式抓不到玻璃和着色器。

## 6. 踩过的坑

- **`@Observable` 不支持一行声明多个变量**（`var a = 0, b = 0`）：宏展开报「accessor macro can only apply to a single variable」。要分开写，内部计数加 `@ObservationIgnored`。
- **Swift 6 严格并发**：
  - `ViewModifier` / `TextRenderer` 等视图类型默认是 MainActor，实现 `Animatable` 时 `animatableData` 要标 `nonisolated`。
  - 模型里给视图层也用的纯计算静态函数（如 `CreateModel.minOpen`）标 `nonisolated`。
- **单测里的 URLProtocol 桩**：写在 `@MainActor` 测试里的闭包会继承 MainActor 隔离，被网络线程调用时直接崩（`dispatch_assert_queue`）。桩的处理器类型要标 `@Sendable`，可变的假数据放进带锁的盒子。
- **本机 Xcode 若设了自定义构建位置**，`-derivedDataPath` 管不到产物目录。脚本里显式传 `SYMROOT` / `OBJROOT`。
- **Xcode 26 起 Metal 工具链要单独装**：`xcodebuild -downloadComponent MetalToolchain`。
- **ad-hoc 签名**：系统通知报「Notifications are not allowed for this application」；钥匙串每次重编都要授权。见 README 的签名一节。
- **卡片里参与布局的装饰会把卡片撑高**：已开启卡片角落那个 260 高的暖光圆，放在 ZStack 里会把内容整体顶出上沿。装饰一律放进 `.overlay` / `.background`，不参与布局。
- **`Text + Text` 在 macOS 26 弃用**：改用 `Text("…\(Text(x).bold())…")` 插值。
