# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

> **Multi-agent repo**: Codex / OpenCode / Antigravity also work here. `AGENTS.md` holds the shared working agreements (Chinese, main branch, path-limited commits, no Docker, own-directory only) — they apply to Claude Code too. For 2.0 upgrade tasks read `docs/05-upgrade-2.0.md` (checklists, parallel-agent rules, prompt templates). For the M6 native desktop clients (SwiftUI / WinUI 3 / Qt / Flutter building the time-capsule app itself with expressive, platform-native UI; backend untouched) read `docs/06-desktop-native.md`.

## Project Overview

**HelloTime Pro** is a multi-stack teaching project: the same time-capsule web app implemented across 10 backends, 5 frontends, and 5 full-stacks. All implementations share a single API contract and design system defined in `spec/`. 2.0 升级已在全部 20 个 Web 实现完成（2026-11-25），进度与已知未修问题见 `docs/05-upgrade-2.0.md` 第 5 节；桌面端已在 M6 重做（5 个 Web 壳内嵌 2.0 前端 + 5 个原生端直接实现 2.0，见下文）；移动端 5 个实现也已于 2026-12-04 升级到 2.0（见下文「移动端 2.0」）。

## Commands

Each implementation has its own `./run`, `./build`, and `./test` scripts. Use the top-level dev manager for orchestration:

> 所有实现一律 `./build`。（原 `desktop/flutter` 的 `build.sh` 例外已随 2026-11-28 工程迁到 `mobile/flutter/app` 而取消：Flutter 产物写进 `app/build/`，不再与 `mobile/flutter/build` 脚本冲突。）

```bash
./scripts/hello start <name>        # e.g. fastapi, react-ts, nextjs
./scripts/hello stop <name>
./scripts/hello status
./scripts/hello switch <backend>    # point :9080 proxy to a backend
./scripts/hello doctor              # check environment dependencies
./scripts/hello logs <name>
./scripts/hello restart-all

# Database maintenance is explicit and implementation-agnostic.
# Backend run scripts only start services.
./scripts/db status
./scripts/db init
./scripts/db reset --seed
./scripts/db seed --force

# PostgreSQL is managed locally and configured through the Web UI / data/.hello-state.json.
# Use that configuration for Postgres work; do not probe or start Docker unless explicitly asked.

# Verification
DB_DRIVER=sqlite ./verification/scripts/verify-contract.sh fastapi
./verification/scripts/verify-contract.sh fastapi
./verification/scripts/verify-ui-smoke.sh react-ts

# hello CLI + hello-ui legacy routes regression (sandboxed via HELLO_ROOT)
./verification/scripts/verify-hello-manager.sh

# Full-stack contract verification
./verification/scripts/verify-contract.sh <next|nuxt>
DB_DRIVER=sqlite ./verification/scripts/verify-contract.sh <next|nuxt>
```

### Verification Notes

- **2.0 upgrade guide**: `docs/05-upgrade-2.0.md` — per-implementation checklists (backend / frontend / full-stack), verification targets, rules for parallel agents (contract resets the DB → use a per-backend DB; don't `hello switch`; commit only your own directory), progress table, prompt templates. Read it first when upgrading any implementation.
- **2.0 upgrade complete (2026-11-25)**: contract suite is now 117 cases (2.0 rules: stats endpoints, favorites without status checks, delete cascades, `health.version = 2.0.0`, openAt ≤ now + 10 calendar years, literal `q` matching with escaped LIKE); the upgrade checklist also requires malformed path UUIDs → 422, which the contract does not cover (only the `POST /me/favorites` body case). Passing on PostgreSQL & SQLite 117/117: `fastapi` (2026-11-20); `gin`, `spring-boot`, `ktor`, `nest`, `elysia` (2026-11-21, statically reviewed — spring-boot then fixed path-UUID validation and was re-verified 117/117 on both drivers); `aspnet`, `axum`, `vapor`, `drogon` (2026-11-21, statically reviewed 2026-11-23, no fixes needed). All 10 backends are done. Full-stacks re-verified 117/117 + UI 88/88 on both drivers after static review: `spring-mvc` (2026-11-24), `next` / `rails` / `laravel` (2026-11-25); `nuxt` 117/117 + 88/88 (2026-11-22), UI re-verified after review fixes (2026-11-25). Full-stack review pitfalls (cross-request refresh single-flight, no eager refresh, page errors 404 vs retry, polling must stop on 404, no auto-retry loop on paging, clear only the submitted draft) are in `docs/05-upgrade-2.0.md` §3. Backend pitfalls are in `docs/05-upgrade-2.0.md` §1 — first batch (SQLite: hex vs dashed seed UUIDs, ISO-text timestamp binding, `ORDER BY … LIMIT 1` instead of MAX/MIN, `BEGIN IMMEDIATE`) and second batch (strip exactly `sqlite:///` from the normalized `sqlite:////abs` URL, `timegm` rolling Feb 29 into Mar 1, `FOR UPDATE` scoped to the capsule row only, zero counts on empty aggregates, null-skipping serializers, FK-off regression tests for delete). ⚠️ `verify-contract.sh` resets + seeds the DB pointed to by `DB_URL` (else `data/.hello-state.json`) before running.
- 前端复核交接：创建路由持有提交锁和回执，手动编辑可以打断 AI 代笔；输码、启封动画和轮询随路由或视图生命周期结束。删除或取消收藏后从实际条数续页。昵称、广场和详情的错误状态详见升级指南第 2 节。
- 2.0 UI 冒烟有 44 个 Playwright 用例，按 `paper`、`amber` 两套皮肤运行。配置通过 `localStorage['hellotime.skin']` 预置皮肤，启用 `reducedMotion: reduce`。定位钩子见 `spec/ui/testids.md`。升级时的历史记录为 React 在 2026-11-20 双库 88/88，Vue、Angular、Svelte、Solid 在 2026-11-21 双库 88/88 并通过令牌检查。五套前端复核修复后于 2026-11-25 重验：双库 88/88、令牌检查与单测（含 Svelte 会话竞态单测）全部通过。5 个全栈见上一条。Svelte、Solid 补充的坑（首帧守卫跳转、琥珀输码框整码填入、`/me` 单飞等）见升级指南第 2 节第 7 条。`SKINS=paper` 可单跑一套，`verify-design-tokens.sh react` 检查具体实现，无参数仅查 spec。
- `./verification/scripts/verify-contract.sh <target>` applies to backends and full-stacks as long as the target is registered in `hello list` and exposes `/api/v1/*` on its own port.
- `./verification/scripts/verify-ui-smoke.sh <react|vue|angular|svelte|solid|next|nuxt|spring-mvc|rails|laravel>` explicitly runs `./scripts/db init` before starting the target; it does not reset or seed data. JVM full-stacks cold-start slowly, so the readiness wait is 120s (override with `UI_READY_TIMEOUT`).
- 1.x 历史验收（2026-06-02 ~ 06-13）：后端与全栈契约双库 104/104，前端与全栈 UI 冒烟 25/25（laravel 当时只跑了 SQLite），细节见 git 历史与各实现 README。
- **原生桌面端(M6 第二组,设计 `docs/06-desktop-native.md`,2026-11-29 定;`swiftui`、`winui3`、`qt-pyside` 已落地；Flutter「时砂」与 JavaFX「旋光」macOS 已实现，Windows / Linux 延后)**:swiftui / winui3 / qt-pyside / flutter / javafx 直接做时间胶囊应用,**后端零改动**(只用 2.0 业务接口),功能对齐 react-ts(F1–F14);不做业务端两套皮肤,但**要有表现力**:平台材质(毛玻璃 / Mica)、封存 / 倒计时 / 开启等招牌动效、自绘开启时间选择器等控件;Flutter 展示自绘的桌面三端一致(单独建 `desktop/flutter`,手机端另议);Qt 以 Linux 为主,在 Windows 主机的 WSL2 里验证;JavaFX 展示场景图 + CSS 样式表 + 真 3D 钛金属胶囊。顺序 SwiftUI → Flutter → Qt → WinUI 3 → JavaFX,每端先出视觉方案。**`swiftui`**(macOS 26+,`port: None`,hello 里 kind=`native`,hello-ui「桌面原生」分组)已落地:XcodeGen 工程(HelloTimeKit 逻辑框架 + app + 单测,`./test` 15 项),Liquid Glass + Metal 霜着色器(需 `xcodebuild -downloadComponent MetalToolchain`),菜单 ⌘N/⌘O/⌘E、`MenuBarExtra` 托盘、`NSSavePanel` 导出(系统通知 2026-11-29 裁掉);坑:本机 Xcode 自定义构建位置要显式 `SYMROOT`,ad-hoc 签名钥匙串反复授权(开发构建凭据存应用数据目录;`HT_SIGN_IDENTITY`/`HT_TEAM_ID` 环境变量用开发证书构建),Debug 自带截图巡检 `HT_SNAPSHOT_DIR`(抓自己的窗口不要录屏权限)。详见 `desktop/swiftui/{README,TECHNICAL_GUIDE}.md`。**`winui3`**(Windows 11,「破晓」,`port: None`,kind=`native`)已落地:逻辑层 `HelloTime.Core` 纯 net8.0(本机 `./test` 18 项),应用 `HelloTimePro` 经 SSH 在远端 Windows 编译运行(远程构建脚本沿用 M5,remote.env 本机局域网 192.168.31.200);Mica + NavigationView 可收成窄栏、Composition 推窗 / 日出、地平线拨盘、跳转列表(COM `ICustomDestinationList`)、托盘(H.NotifyIcon 2.3.2)、PasswordVault;坑:`WindowsSdkPackageVersion` 须 `10.0.26100.57`(CS1705 WinRT.Runtime 2.2)、`AppWindow.Resize` 是物理像素要乘 DPI、RDP 会话关动画(`./run` 默认 `HT_MOTION=full`)、Composition `Translation.Y` 前要先插入 `Translation` 属性;Debug 截图巡检 `HT_SNAPSHOT_DIR`(+`HT_SNAPSHOT_WRITE=1` 写路径)由 `./run` 拉回本机。详见 `desktop/winui3/{README,TECHNICAL_GUIDE}.md`。**`qt-pyside`「花期」**于 2026-12-01 落地，PySide6 6.12 + Qt Quick、httpx + qasync 0.28.0；纯 Python 单测 31 项通过，macOS 与 WSLg 完成明暗截图及写路径巡检。入口为 `hello start qt-pyside`，详见 `desktop/qt-pyside/README.md`。**`javafx`「旋光」**于 2026-12-02 落地 macOS 版，OpenJDK 26.0.1 + OpenJFX 25.0.2 + Maven（单模块 `pom.xml`，`environment` 脚本自动找 JDK 23+），真 3D 钛金属胶囊（`TriangleMesh` + `PhongMaterial` + 透视相机，列表用快照缓存，缺 3D 支持时 Canvas 兜底）、翻页时钟、保险箱旋钮、jsvg 解析 v2 头像、`java-keyring` 与 AWT 托盘；`./test` 11 项离线单测通过，`./build` 与 `./package-macos`（jpackage `.app`）通过，经 `:9080` 读取 FastAPI 数据并用隔离 HTTP 服务验证写路径（暂无截图巡检；关窗即退出，与设计稿「托盘开着时只隐藏」不同），入口为 `hello start javafx`，详见 `desktop/javafx/{README,TECHNICAL_GUIDE}.md`。此前的管理控制台方案(2026-11-28 做过后端与原型)已放弃并删除,`hello web` 退回标准库单文件(保留 `HELLO_ROOT` / `HELLO_PORT_<NAME>` / `HELLO_PROXY_PORT` 覆盖与 `verify-hello-manager.sh`)。
- Flutter 原生桌面端通过 `hello start flutter` 运行，工程与巡检记录见 `desktop/flutter/README.md`。
- Desktop clients (M5→M6): 现役为 M6 桌面 APP 五个 Web 壳，加上上条的五个原生端。**Web 壳**(M6 桌面 APP,2026-11-27 五壳全部落地):`electron`(7190,自带 Chromium + Node,内嵌 `frontends/angular`)、`tauri`(7191,系统 WebView + Rust,内嵌 `frontends/react-ts`)、`wails`(7193,Wails v3 + Go,内嵌 `frontends/vue3-ts`,`go:embed` 不认软链/`..`→`./build` 先把 `spec/desktop/windows` 同步进 gitignored 的 `spec-windows/`)、`pywebview`(7194,Python + uv,内嵌 `frontends/solid`)、`deno-desktop`(7195,Deno 2.9 `deno desktop` 实验性,内嵌 `frontends/svelte`,只打包不运行、`./run` 先打 `.app`),薄封装、前端零改动;`./run` 拉被内嵌前端的 dev server(探端口判活);壳层功能「导出胶囊(JSON/Markdown/卡片图 PNG)」「胶囊详情页注入的导出按钮(class 照抄 copy-code,随皮肤变化)」「关于本壳」、统一应用图标(`spec/desktop/icon.png`)与应用名(`HelloTime Pro -- <壳名>`)的契约在 `spec/desktop/shell.md`,壳自有窗口页面是规范资源 `spec/desktop/windows/`(五壳原样使用),注入片段与出图库各壳自持一份(`inject/`、`third_party/`,不能叫 `vendor/`——Go 模块会进 vendoring 模式);改 spec/desktop 后五壳 `./test` 全部重跑;`./test` 跑壳层自测(需 :9080 后端 + 演示数据)。**M5 的纯原生复刻端**(`swiftui`/`flutter`/`qt-pyside`/`winui3`)**已于 2026-11-27 废弃、2026-11-28 删除**(代码见 git 历史);旧 flutter 工程迁到 `mobile/flutter/app`;同名目录现在是 M6 按 `docs/06-desktop-native.md` 重写的原生端(见上条)。五壳对比见 `docs/desktop-comparison.md`。详见 `desktop/*/README.md` 与 `desktop/*/TECHNICAL_GUIDE.md`。
- Desktop clients (M5,**已废弃并于 2026-11-28 删除**,远程构建脚本沿用到 M6 的 `desktop/winui3`(见上条),下述远程构建的坑仍适用): `winui3`(WinUI 3 / Windows App SDK + C#/.NET 8)——桌面端第 6 个、唯一 Windows 原生客户端,采用**远程构建**形态:WinUI 3 是 Windows-only(无 macOS 交叉编译),故代码留在 Mac 仓库,`./build`/`./run` 经 **SSH 驱动远端 Windows 主机**编译/运行。`./build`=tar-over-ssh 同步源码 + 远端 `dotnet build`(带 RID + self-contained);`./run`=反向 SSH 隧道(远端 `127.0.0.1:9080` ⇄ Mac `:9080` 反代)+ `schtasks` 交互桌面拉起 exe + 前台 hold(判活对象是该 ssh,`hello stop` 的 SIGTERM 触发 trap 清理远端 app+计划任务)。远端主机在 `desktop/winui3/remote.env`(gitignored)。逻辑层(Models/ApiClient/AppStore)对齐 react/swiftui;`SvgImageSource` 原生渲染头像;令牌 codegen `scripts/gen-tokens-winui`→`Themes/Tokens.xaml`(ThemeDictionaries dark/light)。**必踩坑**:必须 `-p:RuntimeIdentifier=win-x64` + `WindowsAppSDKSelfContained=true`(否则启动报运行时缺失)、pin `WindowsSdkPackageVersion=10.0.26100.38`、macOS tar 的 `._*` 会被 WinUI 当 XAML 编译报 0x00(已 `COPYFILE_DISABLE`+exclude)、C# 编译错误连锁伪装成 XAML 错误(先修 CSxxxx)。已验证:`hello start winui3` 后 fastapi 日志出现 `plaza/capsules`+`avatars` 200。UI 目视由开发者 RDP 自行确认。详见 `desktop/winui3/{README,TECHNICAL_GUIDE}.md`。
- **移动端 2.0（2026-12-04 五端完成，方案 `docs/07-mobile-2.0.md`，对比 `docs/mobile-comparison.md`）**：ios / android / flutter-mobile / react-native / wechat 均实现时笺 / 琥珀 × 明暗四种外观（皮肤与明暗分别持久化，切换保留页面状态）、广场与个人统计、v2 头像、两套选时器（时笺标尺 / 琥珀星轨 + 表盘，写同一时刻，上限 UTC + 10 个日历年）、八格码查询结果交接、会话版本 + 刷新单飞。参考链：RN 定功能清单，iOS 定视觉，Android / Flutter / 小程序同时对照两者。令牌生成器搬进各端 `scripts/`（读 `spec/tokens/skins.json`；iOS 运行时解析，小程序另用 `rsvg-convert` 预烘焙按皮肤着色的头像 PNG）。每端新增 `./test`：iOS 10（`swiftc` 编译测试程序）、Android 8（JVM）、Flutter 8、RN 9（`node --test` + tsc）、小程序 8（`node --test` + 令牌一致性）；iOS、RN 另有 Maestro 设备用例。各端在模拟器 / 开发者工具上用独立测试库实测 PostgreSQL 与 SQLite（Flutter 的 PostgreSQL 只核对广场）；真机、真实 LLM、五端轮换跨端互验待补。refresh token 五端都存普通偏好存储（教学取舍）。下文 M5 各条是 1.x 时期的落地记录，已被 2.0 实现取代，坑点仍可参考。
- Mobile clients (M5): 5 个已落地（移动端收官）。`ios`(SwiftUI 原生,`port: None` → `native`)与 `desktop/swiftui` 共享逻辑层(Models/APIClient/AppStore/DateUtil 拷贝改写),视图层按移动 IA 重建——底部 Tab Bar(广场/开启/创建/我的)+ NavigationStack。XcodeGen 工程(`project.yml`→`.xcodeproj`),SVGView 渲染头像(UIImage 不认 SVG),Info.plist 开 ATS 本地 HTTP 例外。`./run` 走 xcodegen+xcodebuild+simctl 启模拟器(前台附着判活),`./build` 仅编译。验证:`hello start ios` 后端日志出现 plaza/avatars 200。详见 `mobile/ios/{README,TECHNICAL_GUIDE}.md`。
- Mobile clients (M5): `android`(Jetpack Compose 原生,`port: None` → `native`)——「React 的 fetch 客户端在 Android 逐字重写」:`ApiClient.kt` 与 react-ts client.ts 1:1(Envelope/refresh 单飞(Mutex+进锁复查)/401 重放);Compose+M3 表达移动 IA(底部 NavigationBar+登录 ModalBottomSheet)。**手写 gradle 工程**(无 Studio 向导,版本先 curl maven-metadata 实查:AGP 8.13.2+Kotlin 2.4+BOM 2026.05);令牌 codegen `gen-tokens-android`→`Tokens.kt`。Android 坑:宿主后端走 **10.0.2.2**(模拟器 127.0.0.1 是自己)、`network_security_config.xml` 放行 cleartext、gradle 根 build/ 挪 `.gradle/root-build` 保住 `./build` 脚本名、emulator `start_new_session` 独立会话防 `hello stop`(killpg) 误杀。验证:`hello start android` 后 fastapi 日志 plaza/avatars 200(日志偏移法确认新增)。详见 `mobile/android/{README,TECHNICAL_GUIDE}.md`。
- Mobile clients (M5): `flutter-mobile`(`port: None` → `native`)——**2026-11-28 起工程在 `mobile/flutter/app`(从 `desktop/flutter` 迁入,一码多端结束,下文为历史)**;迁移后 `TARGET=android ./build` 通过,iOS `./build` 失败(Flutter 的 framework 架构检查误判本机 Xcode 的 lipo 输出,与路径无关,待升级 Flutter 复验)。原先演示**一码多端**——与 `desktop/flutter` 是**同一份工程**(物理 `lib/` 唯一在 `desktop/flutter`;`mobile/flutter` 只提供移动运行入口 `run`/`build` + 文档,`./run` = `flutter run -d iOS 模拟器`,cd 到同源工程执行)。`hello` 里 `flutter`(desktop,`-d macos`)与 `flutter-mobile`(mobile,`-d ios`)是同一工程的两个运行目标,`lib/` 不复制。**go_router 路由树未因移动端重构**,移动 IA 全部由外壳层 `MediaQuery` 宽窄分支实现(`kWideBreakpoint=740`,窄屏走新增 `MobileShell`:精简顶部 bar + 底部 `NavigationBar`;宽屏保持顶部 nav+Footer),桌面零回归。iOS 加 ATS 本地明文例外;`flutter_svg` 遇 `<filter>` 打印良性警告。iOS ✅ 已验证(`hello start flutter-mobile` 后端日志出现 plaza/avatars/health 200);Android ✅ 已验证(2026-07-05,`TARGET=android ./run|./build`,apk+模拟器+后端日志)——坑:全局 ~/.gradle/init.gradle 镜像与 Flutter+Gradle9 严格仓库模式冲突(脚本自动挪开/还原)、NDK/build-tools 需预装、API_BASE 走 10.0.2.2+network_security_config。详见 `mobile/flutter/{README,TECHNICAL_GUIDE}.md`。
- Mobile clients (M5): `react-native`(7192, Expo + Metro) is the first mobile impl — "Web React vs Native React" vs `frontends/react-ts` (same zustand stores / api client / types ported near-verbatim; only the view layer rebuilt with native components + a bottom Tab Bar). Design tokens are codegen'd from `spec/tokens/tokens.json` → `src/theme/tokens.ts` via `scripts/gen-tokens-rn` (first real run of the M5.1 token pipeline). RN connects directly to `:9080` (`EXPO_PUBLIC_API_BASE` overrides; no proxy). Verified 2026-06-23: `./build` green (codegen + `tsc --noEmit` + `expo export --platform ios`), `hello start react-native` → Metro ready on :7192 → clean stop. 双平台原生运行已验证(2026-07-06):`expo run:ios --device "iPhone 17 Pro Max"` 与 `EXPO_PUBLIC_API_BASE=http://10.0.2.2:9080 expo run:android --device HelloTimePro` 均以后端日志佐证(plaza/avatars 200)。Android 坑:Expo 模板 wrapper 9.3.1 与 RN0.85 foojay 0.5.0(IBM_SEMERU)不兼容→改 Gradle 8.14.3;JDK17 工具链要 brew openjdk@17 symlink 进 ~/Library/Java/JavaVirtualMachines;NDK 27.1 预装(腾讯镜像);EXPO_PUBLIC_API_BASE 由 Metro 进程环境烘焙。Core-journey E2E Maestro 待跑(CLI 未装)。See `mobile/react-native/README.md`.
- Mobile clients (M5): `wechat`(微信小程序**原生框架**,`port: None` → `native`,dir `mobile/wechat-miniprogram`,别名 miniprogram/weixin/wechat-miniprogram)——移动端第 5 个、全项目最后一个客户端。「同逻辑异视图」对照 `frontends/react-ts`:业务逻辑(auth/plaza/capsule/theme store + api client + format)从 react-ts 近逐字移植,承载它的换成 `utils/store.js` 40 行手搓可观察 store(getState/setState/subscribe,**zustand vanilla 同形**故 store 工厂零改);视图层用 WXML/WXSS/`Page`/`Component` 按小程序 IA(底部 `tabBar`+页面栈)全量重建。平台差异:`fetch`→`wx.request`(包 Promise;`res.status`→`statusCode`、`res.json()`→`res.data`、手搓 `qs()`);`AsyncStorage`(异步)→`wx.storageSync`(**同步**,hydrate 更像 Web localStorage);无 `<html data-theme>`→codegen 出 `.theme-dark`/`.theme-light` 两套 CSS 变量,`createPage` 工厂给每页根节点挂 `theme-{{mode}}` 类切换。令牌 codegen `scripts/gen-tokens-miniprogram`→`tokens/tokens.wxss`(CSS 变量,样式主通道)+`tokens/palette.js`(JS 取色)。坑:小程序 `<image>` 不认 SVG→没有停在色块降级,新增 `scripts/gen-avatars-miniprogram`(`rsvg-convert`/librsvg)把 `spec/avatars` 10 个头像预烘焙成 256×256 PNG 存 `assets/avatars/`,`avatar-badge` 组件 `<image>` 直接加载本地文件,与 iOS/Flutter/RN 视觉一致,加载失败(`binderror`,如 rsvg-convert 未装)才回退色底+首字;about 页技术栈图标(非固定资产)仍走文本。`touristappid` 联网受限(需换真 AppID/测试号,写 gitignored `project.private.config.json`);本地 http 靠 `project.config.json` `setting.urlCheck:false` 放行;后端走 **127.0.0.1**:9080(模拟器跑宿主进程内,非 Android 的 10.0.2.2)。运行需微信开发者工具:`./run`=DevTools `cli open --project`+前台 keepalive;`./build` 离线静态校验(结构/JSON/页面四件套/`node --check`)已过,纯 JS 逻辑另在 Node stub `wx` 跑通冒烟。2026-07-06 已用真实 AppID 完整验证:`hello start wechat` 打开工程后,`cli open` 仅加载编辑器,需在工具里手动点「编译」触发模拟器运行(非自动);编译后端日志出现 `avatars`/`plaza/capsules`/`health`/`capsules/{code}` 200,广场→详情导航链路打通。详见 `mobile/wechat-miniprogram/{README,TECHNICAL_GUIDE}.md`。

## Architecture

### Monorepo Layout

```
spec/           ← Single source of truth (never overridden by implementations)
  api/openapi.yaml        ← Full API contract
  db/schema.sql           ← PostgreSQL reference schema
  styles/                 ← 2.0 skins: base.css + paper/ + amber/ + shell.css (see README)
  desktop/                ← M6 desktop APP shell contract (shell.md) + normative shell-window pages (windows/)
backends/       ← 10 independent backend implementations (ports :29000–:29090)
frontends/      ← 5 SPA implementations (ports :7173–:7180)
fullstacks/     ← 5 self-contained apps (ports :7177–:7182)
verification/   ← Black-box contract + UI smoke tests
scripts/        ← hello CLI (dev-manager v2)
docs/           ← Requirements (01), Design (02), Roadmap (03)
ui-prototype/   ← Static HTML design reference
```

### Execution Model

- **Backends** each expose `/api/v1/*` on their own port.
- **Frontends** are SPAs that proxy API calls to `:9080`.
- **Reverse proxy** (`:9080`): `hello switch <backend>` points it at any backend, so the frontend doesn't need a restart.
- **Full-stacks** are self-contained (no proxy needed).
- **Dev UI** (`:9090`): web interface for managing all services.

### Spec-Driven Contract

`spec/` is authoritative. Implementations must conform to it — no freelancing. Verification scripts validate from outside (black-box) so internal implementation details don't matter as long as the contract is satisfied.

### Database Strategy

Every backend and full-stack must support both PostgreSQL and SQLite. Switching is done via environment variables:

```bash
DB_DRIVER=postgres   # default
DB_DRIVER=sqlite
DB_URL=<connection string>
```

Database schema/data lifecycle is handled outside backend implementations:

- `./scripts/db init` creates schema from `spec/db`.
- `./scripts/db reset --seed` rebuilds schema and imports demo data.
- `./scripts/db seed` imports demo data idempotently.
- Backend `run` scripts must not create/reset schema, run migrations, seed data, or call repo-level maintenance scripts.
- PostgreSQL connection details come from Web UI / `data/.hello-state.json`; do not attempt Docker startup/probing by default.

### Authentication

JWT (HS256) with refresh token rotation and family tracking. The `refresh_tokens` table tracks `family_id` and `revoked` status for compromise detection.

### Data Model

```
users → capsules → favorites (with favorite_count denormalized on capsules)
users → refresh_tokens
```

`favorite_count` is denormalized to avoid JOINs on plaza sorts; maintain it in a transaction or trigger per-stack idiom.

### Styling

2.0 (**no Tailwind**): two skins `paper`（时笺）/ `amber`（琥珀）× light/dark, all in `spec/styles/` (`base.css`, `<skin>/{tokens,components,pages}.css`, `shell.css`; see `spec/styles/README.md`). Every rule is scoped by `:root[data-skin=…]`, class names and DOM structure follow the 2.0 prototype (`2.0版原型byClaude-合集/`, which links `spec/styles` directly). Implementation-owned CSS may only use `base.css` scales and the semantic layer (`--color-*`, `--bg-primary`, `--font-*`, `--radius-*`, `--shadow-card|pop`, `--header-h`); no hardcoded colors. `spec/tokens/skins.json` is generated by `python3 spec/styles/build_tokens.py` (`--check` to verify). UI smoke tests rely only on `spec/ui/testids.md`.

1.x legacy (still referenced by not-yet-upgraded implementations): `spec/styles/{palette,tokens,cyber}.css` + `spec/tokens/tokens.json` + root-level `spec/avatars/*`. 2.0 avatars live in `spec/avatars/v2/`.

## Per-Stack Notes

- **Reference stack**: FastAPI (backend) + React (frontend) — implement these first (M1); all others follow their patterns.
- Each implementation uses **stack-idiomatic** patterns: Vue Composition API, React Hooks, Angular Signals, Svelte Runes, SolidJS Signals, etc.
- Layering for backends: presentation → application → domain → infrastructure.
- Full-stacks may be server-rendered or API-based, per framework idiom.

### LLM 调用日志规范

每个后端的 LLM 客户端模块必须在以下三个时机写结构化日志（INFO/WARNING 级别）：

| 时机 | 级别 | 必含字段 |
|---|---|---|
| 请求发出前 | INFO | `model=`, `url=` |
| 响应成功 | INFO | `model=`, `elapsed_ms=`, `tokens=`（不可用写 n/a） |
| 请求失败 | WARNING | `model=`, `elapsed_ms=`, `status=`（HTTP 错误）或 `error=`（网络/超时） |

前缀统一用 `LLM request` / `LLM response` / `LLM error`，方便 `grep "^.*LLM "` 过滤。

参考实现：`backends/fastapi/app/services/llm_client.py` 的 `_post_json()`。

请求头：除 `Authorization` 外必须带 `User-Agent`（默认 `hellotimepro`，Web UI 可配，经 `LLM_USER_AGENT` 注入）与 `x-opencode-session`（进程内稳定 UUID，`LLM_SESSION_ID` 可覆盖）——OpenCode Go 缺后者直接 400。详见 `docs/dev-notes.md §3.4`。

## Port Allocation

| Range | Purpose |
|---|---|
| :29000–:29090 | Backends (10 implementations) |
| :7173–:7180 | Frontends (5 implementations) |
| :7177–:7182 | Full-stacks (5 implementations) |
| :9080 | Reverse proxy (backend switcher) |
| :9090 | Dev manager UI |
| :55432 | PostgreSQL |

## Key Design Decisions (from `docs/02-design.md`)

- **Deletion**: Users can delete their own capsules at any time; capsule content and unlock date are immutable after creation.
- **Out of scope**: password reset, OAuth, file uploads, comments, email notifications.
- **Verification**: External black-box scripts only — don't add implementation-aware shortcuts.
- **Ports**: Chosen to avoid conflicts with the older `HelloTimeByClaude` project.

## Cross-Stack Dev Notes

Accumulated pitfalls and solutions across all stacks (LLM integration, Svelte quirks, Spring cross-DB mapping, local Postgres setup, quality policy): **`docs/dev-notes.md`**
