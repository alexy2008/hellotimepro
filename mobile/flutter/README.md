# HelloTime Pro · Flutter 移动端 2.0

Flutter、Dart 与 Riverpod 实现的 iOS／Android 移动应用。两套主题的页面结构与动效以当前 iOS 原生版为基准，业务按 2.0 API 契约及 RN 移动端功能清单实现。[iOS 原生版](../ios/README.md) · [移动端功能清单](../react-native/README.md) · [OpenAPI](../../spec/api/openapi.yaml)

## 启动

在仓库根目录运行以下命令。iOS 优先使用已启动的 iPhone 模拟器。Android 默认使用 `HelloTimePro` AVD。

```bash
./scripts/hello start flutter-mobile
TARGET=android ./scripts/hello start flutter-mobile
./scripts/hello stop flutter-mobile
```

管理器一次跟踪一个 `flutter-mobile` 进程。切换启动平台前先停止当前启动记录。可通过 `IOS_SIM` 传入设备名称或 UUID，通过 `ANDROID_AVD` 指定 Android 模拟器。

Android 启动脚本发现 Flutter 1.x 或已安装的独立 2.0 包时，会启动「HelloTime Flutter 2.0」，保留两份应用数据。也可以在本目录直接启动 Android，便于同时保留管理器中的 iOS 会话。

```bash
TARGET=android ./run
```

在本目录运行 `./test`、`./build` 或 `TARGET=android ./build`。API 默认使用宿主机 9080 端口。用 `BACKEND_PROXY` 与 `WEB_BASE_URL` 分别指定后端和分享地址。[技术指南](TECHNICAL_GUIDE.md)

## 与 iOS 对齐的功能

| 页面 | 行为 |
|---|---|
| 外观 | 时笺、琥珀各有浅色与深色，独立持久化。时笺悬浮底栏使用方角外框，琥珀使用圆角外框。切换保留页面、筛选、输码及表单。 |
| 广场 | 就地输码、精选、三种统计、两种排序、状态筛选、搜索、分页及失败重试。火漆信封和启封章对应时笺；琥珀用按码配色的舱体、渐变筛选、圆角搜索与发光进度。 |
| 开启与详情 | 四四分组，支持小写转换、删除和整码粘贴。到期或回到前台后向服务端复核。时笺数字过渡、裂蜡启封；琥珀翻页数字、摇动开舱。收到已开启状态后才显示正文。 |
| 创建 | 时笺用时间标尺与日历，琥珀用十年星轨、日历和可拖动时钟。手动编辑中止 AI 写入，草稿按账号保存。封存后展示装信压印或合舱，可复制胶囊码及分享链接。 |
| 收藏与账号 | 匿名创建或收藏先确认，登录／注册后回跳。注册与资料共用 v2 头像，时笺为票齿方形，琥珀为渐变圆形。个人页含六项统计，支持私有收藏、加载更多、确认删除、取消收藏、修改密码与重新登录。 |
| 关于 | 显示 Flutter 移动端技术栈、后端 API 版本及当前数据库，连接失败可重试。 |

## 2.0 验证记录 · 2026-12-03

| 验证环境 | 实测结果 |
|---|---|
| 本地工具链 | Flutter 静态分析通过。单测与 Widget 测试 8/8。iOS 模拟器和 Android 调试包构建通过，2.0 令牌一致性检查通过。 |
| iPhone 17 Pro · iOS 26.3 · SQLite | 换肤保留半截胶囊码，补齐后进入封存详情；换肤保留注册和创建输入，注册后回到创建。验证琥珀表盘、私有封存与复制回执。实测时笺到期前隐藏正文、到期启封后显示正文。用 iOS 收藏 Android 创建的未公开胶囊，进入个人统计与收藏列表并取消收藏。 |
| HelloTimePro · Android 16 · SQLite | 四种外观、登录确认可取消、v2 头像注册和创建回跳。验证时笺标尺、私有封存、复制码与链接，以及琥珀实际到期、开舱和正文出现。作者删除后旧码返回 404。 |
| 默认 PostgreSQL | 两端均通过默认地址访问广场，关于页显示 API 2.0.0 及 PostgreSQL。 |

注册与封存联调使用独立 SQLite 测试库，AI 推荐由本地模拟模型提供。真机、真实模型和完整双库场景矩阵待复验。
