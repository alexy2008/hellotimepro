# HelloTime Pro · 旋光

HelloTime Pro 的正式 JavaFX 原生客户端。以 [JavaFX 交互原型](prototype/index.html) 为视觉和交互参考，API、头像和应用图标来自仓库的共享规范。

## 运行

需要 JDK 23 或以上和 Maven。已用 macOS Apple Silicon、JDK 26 和 OpenJFX 25.0.2 验证。默认使用本地的 `http://127.0.0.1:9080` 反代。

```bash
./scripts/hello status
./scripts/hello start javafx
```

后端未启动时，从仓库根目录执行 `./scripts/hello start fastapi`。`HT_API_BASE` 可指定其他 API 地址，`HT_THEME=light|dark|system` 可指定启动外观，`HT_MOTION=reduce` 可关闭旋转等动效。应用菜单的「视图 → 跟随系统外观」可恢复系统配色。

关闭主窗口、选择系统菜单的「退出」，或从托盘退出，都会结束应用。

构建与离线测试分别执行本目录的 `./build` 和 `./test`。macOS 执行 `./package-macos` 可生成带运行时的 `target/dist/HelloTime Pro Rotation.app`。

## 功能

| 对齐项 | 实现 |
| --- | --- |
| F1–F2 首页、广场与概览 | 快速输码、最受期待的胶囊、状态计数、搜索、排序、分页 |
| F3–F4 开启与详情 | 8 格整码粘贴、可拖动的 3D 胶囊、翻页倒计时、服务端确认后展开正文、收藏 |
| F5–F6 写信 | 钛箔信纸、对数时间旋钮、微调月历、AI 推荐和代笔、私密或公开封存、回执 |
| F7–F9 我的胶囊 | 创建和收藏列表、分页、删除确认、取消收藏、账号统计 |
| F10–F11 账号 | 注册、登录、退出、资料和密码更新、十个规范头像、令牌刷新 |
| F12 关于与外观 | 连接状态、实际后端技术栈、明暗配色 |
| F13 导出 | JSON、Markdown、2× PNG 卡片，使用系统保存框 |
| F14 桌面能力 | 系统菜单和快捷键、支持环境的系统托盘、凭据库与本机偏好 |

## 验证

2026-12-02 在 macOS 完成开发构建、原生 GUI 验证与应用镜像打包。11 项 JUnit 测试通过，其中包括并发刷新单飞、分页边界、时间上限和导出格式。通过 `:9080` 读取 PostgreSQL 上的 FastAPI 数据，验证广场查询、按码开启、后端技术栈、导出预填及 PNG 渲染。隔离的 HTTP 测试服务验证注册、代笔、私密封存、回执、收藏和取消、删除、账号资料、退出及归零后自动开启。

平台验收覆盖 macOS。Windows、Linux 尚未实测。
