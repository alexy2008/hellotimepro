# 花期 · 技术指南

## 入口与退出

Python 3.12、PySide6 6.12.0。启动时令 Qt Quick Controls 使用 Basic。入口以 QApplication 承载 Qt Quick 窗口，同时为 QSystemTrayIcon 提供 QMenu。qasync 只在 main.py 导入，版本锁定为 0.28.0。相同环境、相同 httpx 客户端请求本机 health 时，QtAsyncio 的 QAsyncioEventLoop.create_connection() 抛出 NotImplementedError，换用 qasync 后返回 HTTP 200，信封 success 为真。

macOS 的 run / build 生成开发用 .build/HelloTime Pro.app。包内的原生入口使用 CPython 的 PyConfig 载入 uv 虚拟环境并执行 main.py；启动器与 Qt 窗口属于同一个进程，hello 可以直接向它发送退出信号。Info.plist 指定独立 bundle ID、显示名和从共用胶囊图标生成的多尺寸 ICNS。实测 LaunchServices 以 HelloTime Pro 前台应用登记该进程。

入口创建 QEventLoop 并通过 asyncio.set_event_loop 注册。窗口关闭、托盘退出及系统信号进入同一清理流程。Controller 取消并等待页面请求、轮询、代笔等任务，关闭共享刷新任务与 AsyncClient，等待令牌持久化再停止循环。系统直接发出 aboutToQuit 时，由局部 Qt 事件循环继续派发清理所需的事件。密钥环读写通过执行器运行，写操作串行。qasync 的定时器以有符号 32 位毫秒计时，因此距离开启还有数年时，轮询任务最多睡 60 秒便重算一次剩余时间。

## 与 React 的对应

| 来源 | Python 与 QML |
|---|---|
| api/client.ts、stores/auth | hellotime_core/client.py · 解包信封，204 直接返回。锁保护共享刷新任务，迟到的 401 复用已轮换令牌。会话代次阻止退出后恢复旧登录。 |
| stores/plaza、usePlazaHome | Catalog 获取广场和概览。Controller 按页取消旧查询，服务端总页数缩小时补读最后一页。 |
| useCapsule、useCodeOpen | Catalog 查询与 1、2、3、4、5 秒退避，404 结束。改码和离页取消旧任务。详情只在接口给出 isOpened 后展信。 |
| useAccount | MyList 根据当前条数推算下页并按 ID 去重。删除或取消收藏后，重复读取前移的边界页。 |
| useCreateCapsule | Writer 的不可变 Draft 仅在内存。每次人工编辑令代笔代次失效。请求持提交锁，成功只清理本次提交的对象。 |
| lib/fmt、壳导出 | formatting.py 处理日历年、时间说法、码规整、剪贴板与导出。JSON 保留响应字段顺序、非 ASCII 字符和末尾换行。Markdown 同时保留本地时间与原始 ISO 字符串。 |

## QML 场景

Main.qml 管窗口、侧栏、窄窗覆盖层、底栏和快捷键。各页经 T 单例访问由根窗口注入的 QObject。PageBody 管滚动宽度，Pill、Panel、Field、CodeCells 等共享焦点、明暗和强调色。账号、详情、写信、首页和广场各有自己的视图。

SoilView 以天、四条 ShapePath 土层、平铺颗粒、种子和植株组合剖面。地下茎以种子为原点。开花时地下茎固定，地上茎、叶与花属于独立变换节点，原点贴在同一破土点。收藏、破土与花粉使用 Qt Quick Particles，裂缝暖光使用 MultiEffect。摇曳通过旋转属性插值实现。关于页沿用 SoilView 作为「花期」插画。窗口、侧栏、托盘和 Linux 启动器使用共用的 spec/desktop/icon.png。种子纸、淡绿信件各有独立暗色值。

深度尺在相邻锚点间按对数插值，拖动吸附整刻度。Home / End 跳两端，PageUp / PageDown 跳锚点，方向键和滚轮微调。快捷时刻跟随 Web 的提交余量，实际封存验证按 60 秒和十个 UTC 日历年执行。2 月 29 日落到平年取 2 月 28 日。

## Linux 桌面

Qt 读取系统明暗。QtDBus 获取门户强调色、GNOME 动画偏好和按钮布局，KDE 另读 kdeglobals 的 AnimationDurationFactor。HT_MOTION 接受 full、reduced、system。窗口在 GNOME / WSLg 使用客户端装饰，KDE 交给窗口管理器。托盘宿主存在且开关打开时显示图标，菜单读取我创建与收藏的即将开启项目。第二进程向 io.hellotime.Pro 的 org.freedesktop.Application.ActivateAction 转发请求。三个启动器操作均经同一入口。FileDialog 默认打开下载目录，选择器由 Qt 平台集成提供。PNG 用详情节点 grabToImage，保存浮层遮挡窗口时主动派发渲染。

## 截图巡检

在本目录运行。先通过环境提供 HT_SNAPSHOT_EMAIL 和 HT_SNAPSHOT_PASSWORD。仅指定目录可跑游客只读路径。巡检凭据使用独立的临时密钥环条目或巡检目录内的 0600 文件，结束时清理。

```sh
HT_SNAPSHOT_APPEARANCE=light HT_SNAPSHOT_WRITE=1 HT_SNAPSHOT_DIR="$PWD/shots/mac-light" ./run
HT_SNAPSHOT_APPEARANCE=dark HT_SNAPSHOT_WRITE=1 HT_SNAPSHOT_DIR="$PWD/shots/mac-dark" ./run

# Windows 主机信息填入 gitignored 的 remote.env，格式见 remote.env.example
HT_SNAPSHOT_APPEARANCE=light HT_SNAPSHOT_WRITE=1 ./wsl-tour
HT_SNAPSHOT_APPEARANCE=dark HT_SNAPSHOT_WRITE=1 ./wsl-tour
```

WSL2 使用 NAT。实测 Windows 回环上的 SSH 反向端口不能直接从 WSL 回环访问。wsl-tour 将 Windows 127.0.0.1:19080 接回 Mac 的 9080。WSL 侧的 loopback.py 在 127.0.0.1:9080 监听，用当前主机已有的 Windows python.exe 在 Windows 回环上传递 TCP 字节。隧道只绑定回环。项目与截图均在 Linux 用户主目录。

WSLg 的 msrdc.exe 若在 Windows 服务会话 0 中启动，实测 Wayland 初始化失败，X11 也会中途断开。脚本先让已登录用户的临时交互计划任务唤起 WSL，再通过 SSH 传工程。巡检环境通过 stdin 和用户专用 Unix socket 送入应用进程。Qt 使用 Wayland 和 Mesa 软件 OpenGL，始终运行完整场景图。Windows 交互用户需已登录。结束后撤销计划任务并拉回截图。

tour.py 使用正常页面状态、真实接口和应用自己的 grabWindow；导出巡检直接提供目标路径，PNG 仍经实际的 QML 出图逻辑。系统选择框和桌面外壳需要单独验收。验接口时先记录 data/logs/fastapi.log 行数，再检查该偏移之后的记录。共享日志可能夹有其他客户端请求，可按巡检胶囊码核对详情请求。

在 Windows 远程桌面中，曾遇到 Linux 进程可以响应 D-Bus、Qt 能正常截图，而 Windows 端没有窗口句柄。重新双击和单独重启 msrdc 均未恢复。确认当时连接 WSLg 的用户图形应用只有「花期」和诊断实例后，关闭这两个实例并重启 WSLg 系统发行版中的 Weston，再从桌面快捷方式启动，Windows 恢复了标题带有 (Ubuntu-24.04) 的窗口。重启 Weston 会影响共享它的图形应用。本次保留了 Ubuntu 与其中的后台服务。对于已运行的「花期」，快捷方式的 D-Bus 激活现在会恢复最小化窗口，并在 WSLg Wayland 上重新映射同一窗口。
