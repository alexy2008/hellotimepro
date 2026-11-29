# HelloTime Pro · WinUI 3 原生桌面端

时间胶囊应用的 Windows 原生客户端。视觉方案「破晓」：封存的胶囊是夜色里的一扇窗，太阳藏在地平线下。离开启越近天越亮；时间到了，日出、推窗，露出晨光里的信。
设计见 [`docs/06-desktop-native.md`](../../docs/06-desktop-native.md) §5.3，可交互原型在 [`prototype/`](prototype/index.html)。

- **后端零改动**：只调 2.0 业务接口，HttpClient 直连 `:9080`（远端经反向 SSH 隧道接回本机反代），`hello switch` 换后端照样能用。
- **功能与文案同 SwiftUI 版**：对齐 `frontends/react-ts`，以及 Web 壳的导出契约 `spec/desktop/shell.md`。风格不复刻，走 Win11 路线。
- **Win11 特色**：Mica / Acrylic、可收成图标窄栏的 NavigationView、BreadcrumbBar、SelectorBar、InfoBar、ContentDialog、SettingsCard、Composition 动画、任务栏跳转列表、通知区域图标、凭据保险箱、系统保存框。不发系统通知。

## 环境

WinUI 3 只能在 Windows 上编译，代码留在 Mac 仓库，`./build` / `./run` 经 SSH 驱动远端 Windows 主机。

| 依赖 | 说明 |
|---|---|
| 远端 Windows 11 | OpenSSH Server + 公钥免密、.NET 8 SDK（8.0.400 验证过）、VS 2022 生成工具；主机信息写 `remote.env`（gitignored，模板 `remote.env.example`） |
| 本机 .NET 8 SDK | 只用来跑 `./test`（逻辑层是纯 net8.0） |
| 后端 | 本机 `./scripts/hello start fastapi`（任一后端），演示数据 `./scripts/db reset --seed` |

## 运行

```bash
./scripts/hello start winui3       # 或在本目录 ./run
./run                              # 远端编译 → 反向隧道 → 在远端交互桌面拉起窗口；前台 hold，Ctrl+C / hello stop 清理远端进程
./build                            # 只编译：同步源码 + 头像 / 图标资源，远端 dotnet build
./test                             # 逻辑层单元测试（本机跑，不需要后端、不需要 Windows）
```

`hello` 里登记为 `winui3`（kind 为 `native`，hello-ui「桌面原生」分组），没有端口，按 `./run` 进程是否存活判断就绪。界面用远程桌面目视。

- **动效与远程桌面**：RDP 会话默认关掉 Windows 的「动画效果」，app 会因此走「减少动态效果」。`./run` 默认带 `HT_MOTION=full` 强制播放，方便在远程桌面里看；`HT_MOTION=system` 跟随系统，`reduced` 强制减少。
- **登录凭据**：存 Windows 凭据保险箱（PasswordVault）；不可用时退到 `%LOCALAPPDATA%\HelloTime Pro\auth.json`。
- **本机设置**（导航收起状态、托盘图标、明暗）：`%LOCALAPPDATA%\HelloTime Pro\prefs.json`。未处理的异常写 `crash.log`。

## 功能清单（对齐 F1–F14）

| 编号 | 功能 | 状态 |
|---|---|---|
| F1 | 首页（标语、快速输码、最受期待的一枚、概览、广场新胶囊）；胶囊广场（搜索标题或昵称、筛选带计数、最新 / 最热、分页、热度 No.n、「我」） | ✅ |
| F2 | 广场概览（全部 / 封存中 / 已开启 / 最远年份） | ✅ |
| F3 | 详情：夜窗倒计时、最后 1 小时天幕转黎明、归零自动开启（以服务端为准）、日出推窗、收藏、复制胶囊码 | ✅ |
| F4 | 凭 8 位码开启（整码粘贴、找到后格子合拢成一条）；登录后列出「我封存过的胶囊」 | ✅ |
| F5 | 写一枚：地平线拨盘 + 快捷项 + 日历 / 时分微调，边界照契约；封存动画（落信、合窗、日落、上锁）与回执 | ✅ |
| F6 | AI 代笔（标题留空顺便起标题，用户一动手就打断）、灵感推荐（换一批） | ✅ |
| F7 | 我创建的：列表、加载更多、删除二次确认（右键菜单 / Delete 键 / 垃圾桶） | ✅ |
| F8 | 我收藏的：取消收藏后从实际条数续页 | ✅ |
| F9 | 「我的」页头统计 | ✅ |
| F10 | 账号设置（Win11 设置页风格）：昵称（冲突就地提示）、头像十选一、修改密码 | ✅ |
| F11 | 注册、登录、退出；单飞刷新并重放 | ✅ |
| F12 | 关于（前端技术栈 + 来自 `/health` 的后端技术栈）；导航底部的连接标记；明暗切换 | ✅ |
| — | 导航可收成 48px 图标窄栏（悬停出 ToolTip），收起状态记在本机 | ✅ |
| F13 | 导出胶囊：JSON / Markdown / 卡片图 PNG，入口有详情页按钮、Ctrl+E、跳转列表、托盘 | ✅ |
| F14 | 快捷键 Ctrl+N / Ctrl+O / Ctrl+E、任务栏跳转列表、通知区域图标、本机开关 | ✅ |

## 验证记录（2026-11-29）

- `./test`：18 项逻辑层单测全过（Mac 上跑）。覆盖信封解包、401 时只刷新一次并重放、刷新失败清登录态、204、AI 代笔不传空标题、「我的」列表删除后续页、导出 JSON 原样保序、Markdown 模板与原始 ISO、码规整与剪贴板识别、时间说法、短倒计时、2 月 29 日加年、表单校验、快捷项边界。
- `./build` 远端编译 0 警告 0 错误。
- 截图巡检（Debug 构建自带，见技术指南），明暗各跑一遍：用演示账号登录，走过首页、广场、详情（封存中 / 开启中 / 已开启）、写一枚、开启、关于、我创建的、我收藏的、账号设置、导出对话框、窄栏导航。写路径自测：
  - 封存一枚 70 秒后开启的私密胶囊，截到封存动画与回执；
  - 截到最后一分钟（天幕转黎明、倒计时变暖、太阳压在地平线上）、到点自动开启与晨光信笺；
  - 删除。
  - 同期 fastapi 日志：`POST /capsules` 201、`DELETE /me/capsules/{id}` 204，以及登录、广场、详情、「我的」、统计、灵感推荐、技术栈图标请求全部 200。
- 未验证：托盘菜单、跳转列表、快捷键、悬停 ToolTip、登录 / 注册对话框的交互要真人点，截图巡检拍不到，请在远程桌面里目视。

技术细节见 [TECHNICAL_GUIDE.md](TECHNICAL_GUIDE.md)。
