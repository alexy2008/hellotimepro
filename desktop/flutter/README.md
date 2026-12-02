# HelloTime Pro · 时砂

Flutter 桌面客户端。当前交付 macOS（Apple Silicon），经本机 `127.0.0.1:9080` 使用 2.0 业务接口。开启前，沙漏显示已经过去和仍需等待的时间。服务端解封后，沙粒聚成信中的文字。

## 启动

在仓库根目录执行 `./scripts/hello start flutter`，退出用 `./scripts/hello stop flutter`。运行前确保反代和目标后端在线。直接在本目录运行 `./run` 会先构建 Release，再以前台进程启动。开启托盘时关闭窗口会隐藏应用，菜单里的「退出」结束进程。

| 本机环境 | 本次配置 |
|---|---|
| SDK | Flutter 3.44.3 stable、Dart 3.12.2。默认 SDK 可执行文件为 `~/development/flutter/bin/flutter`，环境变量 `FLUTTER` 可覆盖 |
| 编译 | macOS 27.0.1、Xcode 27.0、Swift Package Manager。部署目标 macOS 12，产物架构 arm64 |
| 入口 | `./build`、`./build --debug`、`./test`。实际工程位于 `app/`，产物位于 `app/build/macos/Build/Products/{Release,Debug}/时砂.app` |
| 视觉基准 | [原型](prototype/index.html)，内置 Noto Sans SC、Space Grotesk 与项目 v2 头像 |

## 功能与验收范围

| 编号 | macOS 实现 | 已执行的验证 |
|---|---|---|
| F1–F2 | 首页热门未开启胶囊、新胶囊、概览。广场支持搜索、计数、筛选、排序与分页 | 首页和广场截图、真实列表及统计接口 |
| F3–F4 | 分格输码、整码粘贴、倒计时、到点重取正文、收藏和复制 | 自动开启、收藏与取消收藏。码规整及 404 退避有离线测试 |
| F5–F6 | 写信、发布开关、时间螺旋、快捷时间、日历、AI 代笔与推荐 | 真实私密写入及回执；推荐接口请求；代笔中断、提交互斥、边界有离线测试 |
| F7–F9 | 我创建的、我收藏的、个人统计、行菜单、二次确认、续页 | 两个账号页截图；删除后续页有离线测试；巡检只删除本轮创建的胶囊 |
| F10–F11 | 账号资料、十个头像、密码修改、注册、登录退出和凭据轮换 | 资料页、真实登录与退出；校验、并发 401 与刷新失败有离线测试。注册、修改密码和昵称冲突未做线上写入 |
| F12 | 关于、后端栈和连接标记、系统或手动明暗 | 后端健康检查与明暗截图 |
| F13 | JSON、Markdown、2× PNG；当前胶囊、回执、剪贴板预填；系统保存框 | 导出对话框截图、三种实际文件。自动巡检直接保存至巡检目录，系统保存面板待目视 |
| F14 | 系统菜单、⌘N/O/E/,/\\、Delete、Esc、菜单栏托盘及本机设置 | 离线组件测试与应用启动。系统菜单、托盘操作和实体键盘快捷键待目视 |

## 截图巡检

在环境中提供 `HT_SNAPSHOT_EMAIL` 和 `HT_SNAPSHOT_PASSWORD`。凭据只经进程环境传递。下列命令在本目录运行。

```sh
HT_SNAPSHOT_APPEARANCE=light HT_SNAPSHOT_WRITE=1 HT_SNAPSHOT_DIR="$PWD/shots/mac-light" ./run
HT_SNAPSHOT_APPEARANCE=dark HT_SNAPSHOT_WRITE=1 HT_SNAPSHOT_DIR="$PWD/shots/mac-dark" ./run
```

Debug 应用自行登录、访问各页，并把窗口内容绘为 PNG。指定写入巡检时封存一封 70 秒后开启的私密信，经过回执、最后一分钟、沙粒排字、展信、收藏与导出，最后按本次创建的 ID 删除并确认详情返回 404。截图、JSON 和 Markdown 由启动脚本从沙箱拷回。普通运行保存本机偏好，巡检使用独立的设置目录和凭据键。可用 `HT_MOTION=system|full|reduced`。

## 验证记录 · 2026-12-01

- macOS：35/35 项离线测试通过。Flutter 静态分析通过。Debug 与 arm64 Release 均已构建成功，Release 应用包为 42.7 MB。
- 明暗截图位于 [浅色](shots/mac-light/) 和 [深色](shots/mac-dark/)。每套有 15 张 PNG，另含两个文本导出。重点画面为 09 封存、10 回执、11 倒计时、12 排字、13 信件、14 导出卡片。
- 后端为 FastAPI。巡检前记录日志行数，从该偏移之后按本轮胶囊码和 ID 核对详情 200、创建 201、删除 204 与删除后 404。验证复用已运行的后端和数据库。
- 开发管理器沙箱回归通过，包含 13 次 CLI 调用与 17 组 Web 接口。
- 当前签名环境下，凭据插件回退到沙箱内的本地文件，实测可读回。正式签名钥匙串、托盘、菜单、系统保存框、快捷键、卡片跟随指针、螺旋甩动手感及登录注册交互须在真实桌面上复核。
- Windows 与 Linux 按本轮范围延期，尚无对应构建或截图。三端内容区像素一致性尚待对比。
