# HelloTime Pro · Android 技术指南

## 构建与运行

依赖 JDK 21、Android SDK 36、Node.js 及 Android 模拟器。默认 SDK 路径是 `~/Library/Android/sdk`，可用 `ANDROID_HOME` 覆盖。

构建和单测命令在本目录运行。

```bash
./build    # 生成原生令牌并构建调试 APK
./test     # 核对生成的令牌、执行 JVM 单元测试
```

在仓库根目录执行 `./scripts/hello start android`。日志在 `data/logs/android.log`，APK 在本目录的 `app/build/outputs/apk/debug/app-debug.apk`。启动脚本按 AVD 名选定设备，编译完成后显式启动 `pro.hellotime.android/.MainActivity`。可用 `ANDROID_SERIAL` 直接选设备。

### 连接隔离后端

测试写入用独立 FastAPI 数据库。在本目录构建隔离安装，该包支持与原生默认调试包、RN 包同时安装。

```bash
export JAVA_HOME=${JAVA_HOME:-$(/usr/libexec/java_home -v 21)}
export ANDROID_HOME=${ANDROID_HOME:-$HOME/Library/Android/sdk}
BACKEND_PROXY=http://10.0.2.2:29122 WEB_BASE_URL=http://localhost:7173 \
  ./gradlew -PhelloAppIdSuffix=.qa :app:installDebug
"$ANDROID_HOME/platform-tools/adb" shell am start -n \
  pro.hellotime.android.qa/pro.hellotime.android.MainActivity
```

`29122` 是独立 FastAPI 的宿主端口示例。使用 `/api/v1/health` 核对数据库。默认安装包通过 `10.0.2.2:9080` 连接宿主反代，分享链接默认使用 `http://localhost:7173`。分享给其他设备时将 `WEB_BASE_URL` 指向接收者可访问的 Web 地址。

## 实现结构

- `ui/Root.kt` 负责 Compose Navigation、四个底部入口、外观控制、登录确认与回跳。主题从 CompositionLocal 下发，页面状态保留在导航与功能组件中。
- `data/ApiClient.kt` 使用 OkHttp 和 Kotlin Serialization，解析通用响应、统计和分页。可取消的 OkHttp 请求跟随协程。会话版本防止换账号后接收旧会话的结果。令牌刷新通过 Mutex 单飞，刷新成功后更新内存，并将旋转后的令牌写入 DataStore。
- `data/SessionStore.kt` 与 `data/ThemeStore.kt` 使用 DataStore 恢复账号与外观。`CreateModel` 在创建路由的 ViewModel 中保留请求和回执，草稿按账号保存。登出在同一 DataStore 写入中清除会话与草稿。
- `ui/OpenScreen.kt` 提供广场和开启页共享的八格输入。查码命中通过当前返回栈条目交给详情。详情只在可交互的生命周期中观察到期，先按时间等待，再以 1 秒起步退避重试，最长间隔 5 秒。
- `ui/OpeningTimePicker.kt` 为日历、标尺和星轨提供同一 `Instant`。UI 使用本地时区显示和选日，校验将当前 UTC 时刻加十个日历年。首末端保留操作余量。
- `ui/CapsuleArtwork.kt` 用 Compose Canvas 绘制信封、火漆、舱体和信纸。胶囊配色与 iOS 一样由胶囊码的 FNV-1a 色相和 OKLCH 色阶计算。系统动画关闭时直接显示完成态。
- `scripts/gen-tokens.mjs` 读取 `spec/tokens/skins.json` 与 v2 头像目录，生成四套 Kotlin 语义色板和头像配色。头像 SVG 由 API 提供，Coil 解码并应用本主题的形状和颜色。

## 设备复验顺序

1. 分别切换时笺／琥珀及浅色／深色，退出后再启动。确认皮肤、明暗、当前草稿和已保存账号恢复。
2. 滑到广场筛选区，搜索标题或昵称并切主题，检查查询词保留，列表与状态计数一致。用一个有结果的查询和一个无结果的查询复验。
3. 匿名尝试创建或收藏，验证取消、继续到登录页、注册和回跳。两套主题分别确认头像轮廓。
4. 在创建页打开两套选时面板，检查切换前后使用同一时刻。分别封存公开和未公开胶囊，复制回执码和分享链接。
5. 在开启页输入前四位，切主题继续输入；等待一枚短时胶囊到期，确认服务端开放正文后显示已开启。让作者删除另一枚胶囊，再用原码验证 404。
6. 在「我的」中检查六项统计、加载更多、删除及取消收藏。用隔离库验证关闭后端再恢复时的重试，以及减少动画时的回执和启封结果。
