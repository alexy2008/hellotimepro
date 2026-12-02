# 时砂 · 技术指南

## 工程与业务

`app/` 是独立的 macOS Flutter 工程。与入口脚本分目录，可以同时保留 `./build` 和 Flutter 生成的 `app/build/`。

| React / 契约 | Flutter 源文件（app/lib） | 实现要点 |
|---|---|---|
| api/client、auth store | core/api.dart、session.dart | Dio 队列拦截器记录请求时的令牌和会话代次。共享刷新 Future，迟到的 401 复用已轮换令牌。刷新与重放用同一 adapter 的独立 Dio，避免等待自己的拦截队列。Riverpod Notifier 管理当前身份 |
| plaza、useCapsule | core/catalog.dart、catalog.dart、detail.dart | 统计与列表共享搜索参数；精选另取最热的未开启胶囊；页数收缩后取最后有效页。到期以服务端 isOpened 为准，按 1–5 秒退避，离页取消，404 终止 |
| useAccount | core/api.dart 的 MyList、account.dart | 从实际条数计算页码，按 ID 去重。账号变更时重建受保护页面；资料提交以服务端字段错误映射昵称提示 |
| useCreateCapsule | core/writer.dart、compose.dart | 内存不可变草稿。人工编辑递增代笔代次；提交持锁，完成后只清提交时的对象。短时、十年快捷项沿用 React 的预留量 |
| lib/fmt、桌面导出 | core/format.dart、detail.dart | 按 UTC 日历年取十年上限；本地展示。JSON 保留信封 data 字段顺序、两空格和末尾换行；Markdown 保留原 ISO 时间。PNG 捕获详情 RepaintBoundary |

## 绘制与动效

`visual.dart` 的沙漏使用原型的 60×100 玻璃路径，以裁剪路径限制上下沙量。动画控制器驱动绘制，到期前三小时加辉光，最后一小时加快沙流。窗口底色由 `shaders/haze.frag` 混合缓慢漂移的双色沙雾和空间噪点，面板使用 BackdropFilter。开启动画先排版文字，再将离屏图像的非透明像素采样为粒子落点；最终绘制使用相同富文本。四秒进度分配给落沙、弹簧翻转、旋起、排字及最终文字。封存用固定随机种子的 900 个采样点从信纸飞入沙漏。减少动态时用短淡入。

`spiral.dart` 将十个时间锚点间的秒数作对数插值，将位置投影到 2.25 圈阿基米德螺旋。拖动中约束搜索区间，松开用 FrictionSimulation 与 SpringSimulation 滑行吸附。语义树给出当前时刻与增减后的时刻，方向键、滚轮、PageUp/Down、Home/End 共用位置映射。

## 平台与截图

`shell.dart` 接系统菜单、快捷键和 tray_manager。菜单栏图标启用时窗口关闭动作改为隐藏。展开和收起导航分别为 240 与 88，窗口小于 600 时显示底栏。工作区内部 Navigator 承载 OpenContainer 和详情，系统菜单持续可用。明暗切换保留上一帧，按圆形遮罩揭开新画面。

macOS 沙箱启用出站网络和用户选择文件读写。file_selector 返回原生选择的路径。系统凭据库写入后读回校验，失败时改用应用支持目录、0600 权限的本地文件，「本机」显示实际后端。设置与本地凭据通过临时文件再重命名写入。

`tour.dart` 只在 Debug 开启，首次巡检自动生成独立目录。自动化截图只含 Flutter 内容区。真实菜单栏、红绿灯、托盘与系统选择框不会出现在 PNG 中。脚本在沙箱临时目录内捕获，再移至请求的目录。明暗目录和命令见 README。

## 本机工具链

Xcode 27 的最低可编译部署目标为 macOS 12。此版本的 lipo 在 Flutter 3.44.3 发出的多架构 verify_arch 调用上报错，尽管 info 能读到两个切片。本机工程显式选择 arm64，由工具链正常执行单架构校验和提取。Intel 和通用二进制尚未验证。
