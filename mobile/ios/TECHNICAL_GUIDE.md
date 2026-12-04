# 原生 iOS 2.0 技术指南

## 状态与视图

- `HelloTimeApp` 将 `AppStore` 与主题放进 SwiftUI Environment。皮肤和明暗各有一个持久化字段，启动时同步恢复。四个 `NavigationStack` 和各自的表单沿用稳定的视图身份。
- XcodeGen 将 `spec/tokens/skins.json` 放入应用资源。主题以语义令牌解析颜色、渐变、圆角和间距，并映射到 SwiftUI 字体。头像使用 2.0 服务端 SVG，原生界面按当前主题着色。
- `APIClient` 用 URLSession 请求 REST API，在当前会话中单次刷新令牌。会话版本阻止会话替换前的请求回写。导航或主题变化时仍保留当前账号的草稿版本与封存回执。
- `CapsuleCodeInput` 将真实键盘、粘贴和八个展示格分开。成功查询的详情可以由下一页消费一次，从而避免按同一码重复取数。详情按 App 前后台状态与会话维护开启轮询。
- `OpeningTimePicker` 使用 SwiftUI 日历，时笺提供时间标尺，琥珀提供星轨、拖动表盘和越过零分时的进退小时。表盘和日历写入同一个 `Date`，其值按 UTC 发送给 API。

## 模拟器复验

1. 使用独立 PostgreSQL 或 SQLite 测试库运行 FastAPI，通过 `/api/v1/health` 确认驱动和版本。使用测试端口时，给 `hello start ios` 设置 `BACKEND_PROXY`。可用 `IOS_BUNDLE_ID=pro.hellotime.ios.validation` 隔离模拟器里的会话及草稿。
2. 广场用例从匿名广场开始，需有测试数据 `PLAZA430`，且该胶囊仍在封存期。创建用例从匿名广场开始，使用本轮的唯一邮箱和昵称。
3. 在原生 iOS 实现目录执行设备用例，截图目录需要事先存在。

```bash
maestro --device <设备UUID> test -e APP_ID=pro.hellotime.ios.validation \
  -e EVIDENCE=<截图目录> Tests/maestro/plaza.yaml

maestro --device <设备UUID> test -e APP_ID=pro.hellotime.ios.validation \
  -e EVIDENCE=<截图目录> -e TEST_EMAIL=<测试邮箱> \
  -e TEST_NICKNAME=<测试昵称> -e TEST_PASSWORD=<测试密码> \
  -e TEST_TITLE=<标题> Tests/maestro/create.yaml
```

「我的」用例从已登录的隔离测试账号开始，需先由该账号创建并收藏一枚专用测试胶囊。该用例会实际删除这枚胶囊。使用 `Tests/maestro/my.yaml`，同时传入 `APP_ID` 和 `TEST_TITLE`。
