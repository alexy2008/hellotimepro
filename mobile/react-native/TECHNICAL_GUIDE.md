# React Native 2.0 技术指南

## 业务状态与视图

- `src/app/(tabs)` 承载广场、开启、创建、我的。账号模态和胶囊详情在根导航栈。受保护路由保存原目标，主动点击创建和收藏时先显示确认。直接访问受保护路由时进入登录。
- `src/stores/theme.ts` 用 AsyncStorage 分别保存皮肤与明暗。根布局等会话、主题与字体恢复后绘制首屏。同一个路由组件读取调色板，皮肤切换时不会因为替换导航树而丢失状态。
- `scripts/gen-tokens.mjs` 从仓库 `spec/tokens/skins.json` 生成本端令牌。 `src/theme/index.ts` 将 CSS 语义适配为原生颜色、渐变和圆角。原生字体使用系统中文回退。头像从 2.0 后端目录取 SVG。
- `DateTimeField` 的时笺标尺、琥珀十年星轨、日历与表盘写入同一个 Unix 毫秒值。日历按本地时区呈现，十年上限和 API 时间按 UTC 计算。琥珀表盘支持拖动和按钮微调。
- 广场列表、统计和精选并发读取，序号阻止旧查询覆盖新状态。个人列表以已加载条数定位变更后的边界页，同 ID 合并。会话变化会让旧请求失效。
- 创建路由保存按账号持久化的草稿，AI 代笔、提交锁和回执也由该路由持有。封存成功只清除提交时的草稿快照。详情以服务端确认为开启依据，离页或进后台取消当前请求和轮询。

## 设备功能复验

1. 以独立测试库运行已有 FastAPI 2.0，同一轮测试将 Metro 环境指向该实例。通过 `GET /api/v1/health` 确认实际数据库。共享 9080 可以继续提供日常开发服务。
2. 启动 App，关闭 Expo Go 首次工具介绍及开发菜单。iOS Expo Go 使用 `host.exp.Exponent`，Android 开发构建使用 `pro.hellotime.rn`。Android 调试构建若请求 8081，可通过 hello 的 `RN_METRO_PORT=8081 HELLO_PORT_REACT_NATIVE=8081` 启动 Metro。
3. 广场用例需要种子中的 `PLAZA430` 还未开启。创建用例从匿名广场开始，每轮传入新的测试邮箱、昵称和标题。下面的目录用于存放截图和报告。

```bash
maestro --device <设备ID> test -e APP_ID=<包名> -e EVIDENCE=<截图目录> tests/maestro/plaza.yaml
maestro --device <设备ID> test -e APP_ID=<包名> -e EVIDENCE=<截图目录> \
  -e TEST_EMAIL=<测试邮箱> -e TEST_NICKNAME=<测试昵称> \
  -e TEST_PASSWORD=<测试密码> -e TEST_TITLE=<测试标题> tests/maestro/create.yaml
```

若 iOS 模拟器只显示硬件键盘，使用 Simulator 的 I/O → Keyboard 菜单切换软键盘。原生生成目录 `ios/`、`android/` 由 Expo prebuild 生成。仓库使用的 Android 工程曾验证 Gradle 8.14.3、JDK 17 与 NDK 27.1，重建工程时用本机依赖版本矩阵核对。
