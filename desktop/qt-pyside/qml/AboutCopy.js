.pragma library
var FE = [
    {name: "Python", version: "3.12", role: "language", icon: "../../../spec/icons/python.svg"},
    {name: "PySide6", version: "6.12", role: "framework", icon: "../../../spec/icons/qt.svg"},
    {name: "Qt Quick / QML", role: "ui", icon: "icons/layers.svg"},
    {name: "httpx + qasync", role: "network", icon: "icons/globe.svg"}
]
var ROLES = {language: "语言", framework: "框架", database: "数据库", orm: "ORM", runtime: "运行时", ui: "界面", network: "网络"}
var NOTES = {
    "PySide6": "Qt 6 官方 Python 绑定（Qt for Python）",
    "Qt Quick / QML": "声明式界面、场景图与粒子系统",
    "httpx + qasync": "在 Qt 事件循环上运行异步 HTTP 请求",
    "C#": ".NET 生态的核心，多范式静态语言",
    "WinUI 3": "Windows 原生 UI 框架；Mica、Acrylic 与 Composition 动画都由它驱动",
    "CommunityToolkit.Mvvm": "源生成器实现属性通知，状态类只写字段",
    "HttpClient": ".NET 自带的 HTTP 客户端，async/await 调用",
    "Python": "优雅、动态的通用语言，类型注解让大项目也安心",
    "FastAPI": "基于 Starlette + Pydantic 的现代异步框架",
    "PostgreSQL": "功能丰富的开源关系型数据库",
    "SQLAlchemy": "Python 生态里最严谨的关系映射库",
    "Java": "运行在 JVM 上的强类型语言，一次编写处处运行",
    "Spring Boot": "Java 生态最主流的企业级框架，约定优于配置",
    "Go": "简洁与并发是其核心的编译型语言",
    "Gin": "Go 生态最流行的高性能 HTTP 框架",
    "Bun": "把运行时、打包器、测试器合而为一的 JS 运行时",
    "Elysia": "为 Bun 量身打造的类型安全框架",
    "Node.js": "基于 V8 的服务端 JavaScript 运行时",
    "NestJS": "Angular 风格的 Node.js 企业级框架",
    "ASP.NET Core": "微软跨平台高性能 Web 框架",
    "Vapor": "Swift 原生 Web 框架，类型安全且性能出色",
    "Swift": "Apple 设计的现代安全语言",
    "Rust": "没有 GC 的系统级语言，所有权模型保证内存安全",
    "Axum": "基于 Tokio + Tower 的异步 Web 框架",
    "C++": "零开销抽象的系统级语言",
    "Drogon": "C++ 异步 HTTP 框架，性能极限选手",
    "Kotlin": "JetBrains 打造的现代 JVM 语言",
    "Ktor": "JetBrains 出品的 Kotlin 异步框架",
}
var FE_SUMMARY = "基于 Python 3.12 + PySide6（Qt 6）+ Qt Quick 核心骨架，以 Linux 桌面为主要目标，GNOME 与 KDE Plasma 下都贴合系统的明暗、强调色与窗口装饰，macOS、Windows 上同样能跑。界面用 QML 声明式编写，交给 Qt Quick 场景图渲染：封存、倒计时与开启这几处动效由 States / Transitions / Behavior 编排，破土时的碎土与花粉用 ParticleSystem，嫩芽绕种子或破土点旋转，土壤颗粒采用平铺纹理，软件渲染时也不打折扣。工程分两层：模型、API 客户端与广场、「我的」等状态放在不依赖 Qt 的纯 Python 包里，用 pytest 加 httpx 的模拟传输单独测试；界面层用 QObject 的 Property / Signal 把状态交给 QML。网络层是 httpx 异步客户端跑在 qasync 事件循环上，刷新令牌由 asyncio.Lock 守着单飞，过期时只刷新一次并重放请求；登录凭据经 keyring 存进 Secret Service（GNOME 密钥环 / KWallet）。原生能力接入了 freedesktop 的一整套：StatusNotifierItem 托盘、.desktop 快捷操作、D-Bus 单实例、xdg-desktop-portal 的保存框与外观设置，后端零改动，经 :9080 反代可随时切换任一后端。"
var FEAT = [
  [
    "账号与头像",
    "邮箱注册即登录；十个内置头像，昵称全站唯一。"
  ],
  [
    "写一枚胶囊",
    "标题、正文、开启时间；没有头绪时，AI 给灵感，也能代笔。"
  ],
  [
    "倒计时与自动开启",
    "没到时间只显示倒计时；归零的那一刻，胶囊自己打开。"
  ],
  [
    "胶囊广场",
    "公开的胶囊陈列在这里，可搜索、筛选，按最新或最热排序。"
  ],
  [
    "收藏与「我的」",
    "收藏任何一枚胶囊，等它开启；在「我的」里管理写过的每一枚。"
  ],
  [
    "昼夜两色",
    "明暗两套配色，默认跟随系统，也可以手动切换。"
  ]
]
var TEN = [
  [
    "规范即唯一事实源",
    "业务契约放在 spec/ 下：OpenAPI、数据库 schema、设计令牌。代码只是规范的投影，有歧义先改规范。"
  ],
  [
    "栈内地道",
    "Signals、组合式、Hooks、Runes、Compose……每个实现都用自己技术栈的惯用写法，而不是把同一份代码翻译十遍。"
  ],
  [
    "外部一致",
    "无论内部怎么写，对外的路由、JSON 形状、错误码与界面必须一致——肉眼可比，才谈得上对比。"
  ],
  [
    "黑盒验证",
    "契约用例与 UI 冒烟都从外部跑，不信任任何实现的自述；每个后端都要在 PostgreSQL 与 SQLite 上各过一遍。"
  ]
]
