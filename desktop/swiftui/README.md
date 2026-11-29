# HelloTime Pro · SwiftUI 原生桌面端

时间胶囊应用的 macOS 原生客户端。视觉方案是「霜与光」：封存的胶囊是结霜的玻璃，开启就是化霜、透出暖光。
设计见 [`docs/06-desktop-native.md`](../../docs/06-desktop-native.md) §5.2，可交互原型在 [`prototype/`](prototype/index.html)。

- **后端零改动**：只调 2.0 业务接口，URLSession 直连 `:9080`，`hello switch` 换后端照样能用。
- **功能对齐** `frontends/react-ts`，以及 Web 壳的导出契约 `spec/desktop/shell.md`。
- **体现原生能力**：Liquid Glass 材质、Metal 霜着色器、菜单与快捷键、菜单栏托盘、系统通知、钥匙串、原生保存框导出。

## 环境

| 依赖 | 说明 |
|---|---|
| macOS 26+、Xcode 26+ | 用到 Liquid Glass（`glassEffect`、`GlassEffectContainer`）；本机验证用 macOS 27 / Xcode 27 |
| XcodeGen | `brew install xcodegen`；工程由 `project.yml` 生成，`.xcodeproj` 不提交 |
| Metal Toolchain | 霜着色器要用，Xcode 26 起需单独装：`xcodebuild -downloadComponent MetalToolchain` |
| 后端 | `./scripts/hello start fastapi`（任一后端），演示数据 `./scripts/db reset --seed` |

## 运行

```bash
./scripts/hello start swiftui      # 或在本目录 ./run
./run                              # 编译后前台运行；BACKEND_PROXY=http://127.0.0.1:9080 可改后端地址
./build                            # 只编译（Debug），产物在 .build/Products/Debug/HelloTime Pro.app
./test                             # 逻辑层单元测试，不需要后端
```

`hello` 里登记为 `swiftui`（kind 为 `native`，hello-ui 里单独一个「桌面原生」分组），没有端口，按 `./run` 进程是否存活判断就绪。

### 签名与系统通知

默认用 ad-hoc 签名，可以直接运行。但有两处限制：

- 系统通知：macOS 不允许 ad-hoc 签名的应用发通知。账号设置的「本机」一栏会提示权限未开启。
- 登录凭据：ad-hoc 构建每次编译签名都会变，钥匙串会反复弹授权框。所以开发构建把登录凭据存在 `~/Library/Application Support/HelloTime Pro/auth.json`（权限 0600）。

要体验通知和钥匙串，就用自己的开发证书构建。证书只从环境变量传入，不写进仓库：

```bash
HT_SIGN_IDENTITY="Apple Development" HT_TEAM_ID=<你的 Team ID> ./run
```

第一次登记通知时，系统会请求权限；也可以在「系统设置 › 通知 › HelloTime Pro」里打开。

## 功能清单（对齐 F1–F14）

| 编号 | 功能 | 状态 |
|---|---|---|
| F1 | 首页（标语、快速输码、最受期待的一枚、概览、广场新胶囊）；胶囊广场（搜索标题或昵称、筛选带计数、最新 / 最热、分页、热度 No.n、「我」） | ✅ |
| F2 | 广场概览（全部 / 封存中 / 已开启 / 最远年份） | ✅ |
| F3 | 详情：倒计时、最后 1 小时变暖、归零自动开启（以服务端为准）、开启动画、收藏、复制胶囊码 | ✅ |
| F4 | 凭 8 位码开启（整码粘贴、找到后 8 块玻璃融成一条）；登录后列出「我封存过的胶囊」 | ✅ |
| F5 | 写一枚：自绘时间刻度尺 + 快捷项 + 月历微调，边界照契约；封存动画与回执 | ✅ |
| F6 | AI 代笔（标题留空顺便起标题，用户一动手就打断）、灵感推荐（换一批） | ✅ |
| F7 | 我创建的：列表、加载更多、删除二次确认（右键 / ⌫ / 垃圾桶） | ✅ |
| F8 | 我收藏的：取消收藏后从实际条数续页 | ✅ |
| F9 | 「我的」页头统计 | ✅ |
| F10 | 账号设置：昵称（冲突就地提示）、头像十选一、修改密码；也挂在 ⌘, | ✅ |
| F11 | 注册、登录、退出；单飞刷新并重放 | ✅ |
| F12 | 关于（前端技术栈 + 来自 `/health` 的后端技术栈）；侧栏底部的连接标记；明暗切换 | ✅ |
| — | 侧栏可收起成图标窄条（悬停浮出名称），不会完全隐藏 | ✅ |
| F13 | 导出胶囊：JSON / Markdown / 卡片图 PNG，入口有详情页按钮、⌘E、托盘 | ✅ |
| F14 | 「胶囊」菜单与快捷键、菜单栏托盘、到期系统通知、本机开关 | ✅（通知需要正式签名，见上） |

## 验证记录（2026-11-29）

- `./test`：15 项逻辑层单测全过。覆盖信封解包、401 时只刷新一次并重放、刷新失败清登录态、204、「我的」列表删除后续页、导出 JSON 原样保序、Markdown 模板与原始 ISO、码规整与剪贴板识别、时间说法、2 月 29 日加年、表单校验。
- `./scripts/hello start swiftui`：fastapi 日志里出现 `health`、`plaza/capsules`、`plaza/stats` 200。
- 截图巡检（Debug 构建自带，见技术指南）：用演示账号登录，走过首页、广场、开启、关于、详情（封存中 / 已开启）、我创建的、我收藏的、账号设置、写一枚、导出、注册。写路径自测跑过这几步：
  - 封存一枚 65 秒后开启的私密胶囊；
  - 截到最后一分钟变暖、到点自动开启（化霜加水滴）、开启后的信；
  - 收藏、取消收藏；
  - 三种格式导出；
  - 删除。
- 未验证：系统通知需要正式签名的构建，由开发者本机确认；托盘的弹出窗口只在点菜单栏图标时出现，截图巡检拍不到。

技术细节见 [TECHNICAL_GUIDE.md](TECHNICAL_GUIDE.md)。
