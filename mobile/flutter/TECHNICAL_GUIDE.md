# Flutter 移动端技术指南

移动工程位于本目录的 `app/`。运行依赖 Flutter 3.44、Dart 3.12、Node.js，以及对应的 Xcode 或 JDK 21 与 Android SDK。默认 Flutter SDK 位于 `~/development/flutter`，Android SDK 可通过 `ANDROID_HOME` 指定。

## 启动与构建

启动入口由仓库开发管理器调用。可用 `IOS_SIM` 指定 iOS 模拟器或用 `TARGET=android ANDROID_AVD=HelloTimePro` 启动 Android。iOS 模拟器构建按宿主架构设置 `FLUTTER_XCODE_ARCHS`。模拟器目标使用 iOS 15 部署下限以适配当前 Xcode SDK。Android 构建可在本工程的忽略目录隔离用户级 Gradle 初始化配置，复用 SDK 和 Gradle 依赖缓存。

宿主 API 默认走端口 9080。iOS 使用 `127.0.0.1`，Android 模拟器使用 `10.0.2.2`。为接收者配置可访问的 `WEB_BASE_URL` 后，复制分享链接会指向 Web 的 `/capsules/<code>`。可用独立 FastAPI 端口联调，随后在「关于」检查实际后端与数据库。

```bash
./test
./build
TARGET=android ./build
TARGET=android BACKEND_PROXY=http://10.0.2.2:29130 HELLO_FLUTTER_APP_SUFFIX=.qa ./build
```

Android 的调试 APK 位于 `app/build/app/outputs/flutter-apk/`，末条命令使用独立应用 ID 存放验收用账号和草稿。iOS 模拟器产物位于 `app/build/ios/iphonesimulator/Runner.app`。

## 状态与视图

- `stores/theme.dart` 从 Preferences 恢复外观。皮肤由 2.0 生成器提供语义色与圆角，屏幕用同一导航与页面状态。生成器读取 `spec/tokens/skins.json` 和 v2 头像目录。
- `router.dart` 使用 `StatefulShellRoute.indexedStack` 保持四个标签栈。点击当前标签回到该标签的根页。直接访问受保护页时携带回跳地址。匿名主动创建和收藏通过确认框进入账号页。
- `api/client.dart` 统一解包、超时、会话单飞刷新和旧会话响应隔离。SharedPreferences 在首帧前加载，受保护请求需要令牌时再刷新。
- `stores/plaza.dart` 按查询合并广场列表与统计、防抖并丢弃旧响应。统计中的最近开启时间触发重新加载。个人列表保存已加载的页数，变更后重读受影响的页并按 ID 去重。
- `widgets/capsule_code_input.dart` 用一个 Flutter 文本编辑器承接输入法，展示四四分组的八格。按码命中后向详情传递同会话的数据。详情离页或进入后台暂停观察，回到前台复核，已删除胶囊在 404 停止轮询。
- 创建页将草稿绑定到当前账号。封存请求进行中切换外观仍只创建一枚，提交成功只清除本次版本。手改标题、正文或时间使旧的 AI 写入失效。
- `widgets/capsule_artwork.dart` 以 CustomPainter 绘制火漆信封、舱体、信纸和进度尺。琥珀配色与 iOS 同用胶囊码的 FNV-1a 色相及 OKLCH 色阶。系统请求减少动画时，回执和已开启正文直接呈现。

## 设备复验

1. 切换时笺和琥珀的深浅外观，检查返回后的搜索词、输入码及草稿。
2. 用匿名身份从广场和底栏发起创建。取消后回到原位置，确认并注册后回到创建页。
3. 分别打开时笺标尺与琥珀表盘，封存测试胶囊，复制码和分享链接。
4. 通过八位码进入封存详情，观察到期前隐藏正文、到期后播放启封并显示正文。用隔离测试账号收藏，作者删除后复验 404。
5. 用第二页的胶囊验证个人列表补页与统计刷新。断开测试后端，检查广场及关于页的重试。
