# HelloTime Pro · 花期

信是一颗种子，开启时间就是它的花期。Qt Quick 原生窗口通过 httpx 访问本机 `:9080/api/v1`。设计见[原型](prototype/index.html)及[原生端设计 §5.4](../../docs/06-desktop-native.md)。

## 运行

需要 uv、Python 3.12、图形桌面及运行中的 HelloTime 2.0 反代。macOS 首次构建需要 Xcode 命令行工具（C 编译器、iconutil 与 codesign）。Linux 使用支持 OpenGL 的 Qt Quick 场景图，WSLg 可用 Mesa llvmpipe。macOS 使用 Metal。跨主机启动时，可通过进程环境变量 `HELLO_API_BASE` 指向运行 `hello` 反代的主机，例如 `http://<Mac 的局域网地址>:9080`。

```sh
# 仓库根目录
./scripts/hello start qt-pyside
./scripts/hello stop qt-pyside

# desktop/qt-pyside 目录
./run
./build
./test
```

`run` 同步锁定依赖后以前台进程运行。macOS 启动本地生成的 `.build/HelloTime Pro.app`，Dock 从应用包读取 HelloTime Pro 的名称与图标。`build` 检查字节码、模块导入和全部 QML。`test` 在只装 httpx 与 pytest 的隔离环境运行。在 Linux 运行 `./install-desktop` 可为当前用户安装应用图标、启动器和三项快捷操作。应用凭据由系统密钥环保管，Linux 缺少 Secret Service 时使用权限 0600 的 `~/.local/share/hellotime-pro/auth.json`。设置保存在 `~/.config/hellotime-pro/prefs.json`。两者遵循 XDG 目录覆盖。

## 功能与验证范围

| 项 | 已实现 | 验证 |
|---|---|---|
| F1 | 首页、快速输码、精选、广场搜索、筛选计数、最新与最热排序、分页 | 首页、广场、窄窗截图，越界页单测 |
| F2 | 广场总数、封存中、已开启、最远年份 | 真实 stats 接口与首页截图 |
| F3 | 封存倒计时、服务端确认开启、花下展信、收藏与复制 | 最后一分钟、开花、信件截图，收藏与取消收藏 |
| F4 | 八格输码、整码粘贴、错误反馈、我封存过的胶囊 | 凭码查询跳转巡检，码规整单测 |
| F5 | 种子纸、土层深度尺、七个快捷项、日历微调、公开开关、封存及回执 | 私密胶囊真实写入、到点读取、删除 |
| F6 | AI 代笔、输入中断、推荐主题与换一批 | 推荐接口和代笔单测，真实 LLM 输出未验 |
| F7 | 我创建的、加载更多、删除确认 | 列表截图、删除接口、边界页续读单测 |
| F8 | 我收藏的、取消收藏、列表续页 | 列表截图、收藏接口和续页单测 |
| F9 | 写下的胶囊、封存中、收到的收藏 | me/stats 实际响应与账号页截图 |
| F10 | 昵称与头像、内置十个徽记、修改密码 | 设置页截图、格式校验单测。实际改密和重名提交待验 |
| F11 | 注册、登录、退出、令牌轮换、单飞重放 | 真实登录、并发刷新及失败清理单测 |
| F12 | 关于、实时后端技术栈、连接标记、明暗 | 明暗截图与 health 日志 |
| F13 | 详情、回执、剪贴板预填，JSON、Markdown、双倍像素 PNG | 三格式文件、回执预填、保序与转义单测 |
| F14 | 主菜单、托盘、键盘快捷键、启动器 Actions、D-Bus 单实例 | WSL 独立会话总线转发成功。桌面外壳交互待目视 |

## 验证记录 · 2026-11-30 至 2026-12-01

- macOS、Ubuntu 24.04 / WSLg 均通过 31/31 项普通 asyncio 单测及构建检查。管理器沙箱回归通过 13 项 CLI 和 17 组 Web 接口。
- 实际后端为 FastAPI + PostgreSQL。以 FastAPI 日志第 72092 行为起点，新增请求包含登录、头像、健康、广场、个人统计、列表、详情和推荐 200，封存 201，收藏 200，取消收藏与删除 204。
- 本机 Apple M5 / Metal 与 WSLg / Wayland / llvmpipe 各跑明暗巡检。每轮封存一枚 70 秒后的私密胶囊，等待服务端启封、导出三种格式，再删除。窗口截图、导出物与日志分别在本机 `shots/mac-light`、`shots/mac-dark`、`shots/wsl-light`、`shots/wsl-dark`。这些目录由 Git 忽略。
- WSL 单实例实测第二进程转发 open 并以 0 退出。凭据退路实测文件权限、读回和退出清理。在本机以系统 quit 和 SIGTERM 打断三个在途等待任务，两次退出均为 0，HTTP 已关闭、任务数为 0。
- 12 月 1 日调整应用图标和关于页后，在 macOS 与 WSLg 分别补跑了明暗只读巡检，覆盖页首、技术栈图标、功能与原则、510 像素窄窗。macOS 的更新截图在 `shots/about-light` 和 `shots/about-dark`，WSLg 的更新截图在 `shots/wsl-light` 和 `shots/wsl-dark`。
- 截图取自应用自己的窗口。托盘、启动器右键操作、实际键盘和粘贴、鼠标悬停、登录 / 注册对话框交互、门户选择文件和真人观看的动画节奏仍需目视。完整 GNOME / KDE 桌面的系统强调色、装饰布局、减少动效和 Secret Service 也需在有对应服务的机器复核。

巡检命令、环境变量、隧道和平台差异见[技术指南](TECHNICAL_GUIDE.md)。
