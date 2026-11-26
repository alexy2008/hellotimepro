# HelloTime Pro · 五个全栈实现全面对比

> 对比对象：`fullstacks/` 下已完成 2.0 升级、且**同时**通过契约验证与 UI 冒烟验证的 5 个全栈
> —— **Next.js**、**Nuxt**、**Laravel**、**Rails**、**Spring MVC**。
> **2.0 版**（2026-11-26）：在 2026-06-10 版的基础上按 2.0 升级后的源码重写——代码量按新的分栏口径重新统计（1.x 列取 2.0 主体提交 `0c60082` 时的版本），
> 浏览器端 JS 体积为当日实测；新增 §7「服务端看不见的两样东西：皮肤与令牌」与 §12「评审共性坑在五栈里的落地」，
> 并更新 1.x 版里已经不成立的说法（Next 的 `ht_session` cookie 已移除、Rails / Spring 的同步 XHR 收藏已改为 `await fetch`）。代码量为物理行（含注释空行），口径见 §4。
> 姊妹篇：前端对比见 [`frontend-comparison.md`](frontend-comparison.md)，后端对比见 [`backend-comparison.md`](backend-comparison.md)；
> 打分评审见 [`fullstack-review.md`](fullstack-review.md)（1.x 时期）；单栈深读见各全栈目录下的 `TECHNICAL_GUIDE.md`；升级清单见 [`05-upgrade-2.0.md`](05-upgrade-2.0.md) 第 3 节。

---

## 0. 这篇文章怎么读

前端对比问的是「状态怎么变成 DOM」，后端对比问的是「同一道题五种母语怎么解」。全栈对比要问的，是一个把前两者**揉到一个进程里**之后才会出现的新问题：

> **同一个进程既要当前端又要当后端，那么前后端的边界到底画在哪里？
> ——HTML 在哪一侧生成、应用状态住在哪一侧、浏览器最终拿到多少 JavaScript？**

2.0 又给这个问题加了一道附加题：**皮肤偏好和登录令牌默认都在浏览器的 `localStorage` 里，服务端渲染第一屏时两样都看不见**。每个全栈都得想办法——让服务端也知道，或者让第一屏不依赖它。§7 专门讲这道题。

如果你只想快速建立印象，读 §1～§3 就够了——§3 把五个框架的「定位 + 一句话设计哲学 + 它在优化什么、又拿什么去换」摊开，并给出一条从「同构 JS」到「服务端模板 + 增强」的谱系。
如果你要逐层对照，§5～§10 按「双入口架构 → 渲染模型 → 皮肤与令牌 → 数据层跨库 → 鉴权桥 → 客户端增强」的顺序，把每一层的五种写法并排放在一起。
§12 汇总 2.0 静态评审的共性坑，§13 是「招牌坑」，§14 给出「该先读哪一个」的导航。

阅读时请始终记住一件事：**这五个全栈的页面、路由、交互、视觉、DOM 结构、API 契约全都一样**，所以你看到的每一处差异，都纯粹是框架对「前后端边界」的不同主张，而非需求不同。

---

## 1. 为什么这五个能放在一起比

它们实现的是**同一个产品**，共享 `spec/` 这一份单一事实来源，并且比前端/后端多扛一层约束：

- 同一份 **API 契约**（`spec/api/openapi.yaml` 2.0.0，20 个路径、22 个操作），响应外壳 `{ success, data, message, errorCode }` 完全一致；
- 同一套**数据库 schema 语义**（`spec/db/schema.sql`），每个全栈都要同时跑通 **PostgreSQL 和 SQLite**；
- 同一套**样式与 DOM**：两套皮肤「时笺」「琥珀」× 明暗，样式原样引入 `spec/styles`，类名与 DOM 结构照 2.0 原型，`verify-design-tokens.sh` 逐家检查（1.x 的 Tailwind 已全部移除）；
- 同一组 **117 个黑盒契约用例** + **44 个 Playwright UI 冒烟用例 × 两套皮肤 = 88 条**，前者验 JSON API、后者用真实浏览器验页面与交互；
- 同一张升级清单（`docs/05-upgrade-2.0.md` 第 3 节：全栈 = 后端清单 + 前端清单），服务端渲染 / 多页应用也要满足「切皮肤保留表单与筛选」（X5）与「登录回跳」（X7）。

最后两条是全栈独有的强约束，也是它与「前端」「后端」最不一样的地方：

> **每个全栈都是一个进程，却要同时长出两张脸——一张是给契约测试和浏览器 `fetch` 用的 JSON API，一张是给浏览器导航用的 HTML 页面。**

于是五者之间的差异，纯粹来自**框架对「全栈一体化」的不同实现哲学**，而非需求差异。
全部 5 个全栈均已通过 2.0 的 `verify-contract`（PG + SQLite 双驱动各 **117/117**）与 `verify-ui-smoke`（双库各 **88/88**），并做过静态评审（2026-11-24 ~ 25）。

> 两个隐藏的强约束。其一沿用 1.x：契约和视觉系统都是共享的，**没有任何一个框架能用「功能更全」或「样式更好写」来取巧**。
> 其二是 2.0 加码的：`spec/ui/testids.md` 要求非列表类的测试钩子在 DOM 里**同一时刻只有一个，隐藏的副本也不行**。
> 对 SPA 这只是一句话，对「服务端一次把两套皮肤都渲出来」的全栈却是一道真题（§7.1）。

---

## 2. 技术栈速览

| 维度 | Next.js | Nuxt | Laravel | Rails | Spring MVC |
|---|---|---|---|---|---|
| 语言 | TypeScript | TypeScript | PHP 8.5 | Ruby 4.0 | Java 21 |
| 框架版本 | Next 15.5 + React 19.3 | Nuxt 3.21 + Vue 3 | Laravel 13 | Rails 8.1 | Spring Boot 3.3 |
| 渲染模型 | **RSC 取数 + 客户端组件 SSR + 水合** | **SSR + 水合，按路由关 SSR** | Blade 可读首屏 + Alpine 挂载皮肤视图 | ERB 整页 + Turbo 片段 | Thymeleaf 整页 + HTMX 片段 |
| 视图/模板 | React 组件（`.tsx`） | Vue SFC（`.vue`） | Blade | ERB | Thymeleaf |
| 首屏皮肤从哪来（§7.1） | 偏好 Cookie（皮肤 + 明暗） | 偏好 Cookie（仅皮肤） | 浏览器挂载时选 | 两套都渲，脚本挑一套 | 两套都渲，脚本挑一套 |
| 会话载体（§7.2） | localStorage（同 SPA） | localStorage（同 SPA） | httpOnly cookie | httpOnly cookie + CSRF | httpOnly cookie |
| 受保护页守卫 | 客户端 `<AuthGate>` | 客户端路由中间件 | **服务端 302** | **服务端 302** | **服务端 302** |
| 局部刷新机制 | 客户端重渲染 | 客户端重渲染 | Alpine + `fetch` JSON | **Turbo Frame/Stream** | **HTMX** |
| 客户端交互层 | React（移植自 `frontends/react-ts`） | Vue + Pinia（移植自 `frontends/vue3-ts`） | Alpine.js 3 | Stimulus（19 个 controller） | 原生 JS（ES2023） |
| 数据访问 | Drizzle ORM | Drizzle ORM | Eloquent ORM | Active Record | Spring Data JPA |
| 跨库适配 | 双 schema + 动态驱动 | 双 schema + 动态驱动 | 自定义 Cast + `CrossDb` | AR Type + `CrossDb` | Hibernate `JdbcType` |
| 运行形态 | Node（`.next/`） | Node（`.output/`） | PHP 内置服务器（4 worker） | Puma（Rack） | 胖 JAR（JVM） |
| 端口 | 7177 | 7178 | 7182 | 7181 | 7179 |

一句话画像（详细展开见 §3）：

- **Next.js** — 同构 JS 的极致：Server Component 取数，客户端组件也在服务端先渲一遍，2.0 的客户端层几乎就是 React 参考前端。
- **Nuxt** — Vue 的同构方案，公开页 SSR、登录相关页 `routeRules` 一行关掉 SSR；客户端层与 Vue 参考前端八成文件逐字相同。
- **Laravel** — Blade 给出可读的首屏，Alpine 在浏览器里挂上当前皮肤的视图；2.0 里它的客户端 JS 从 349 行涨到 3 071 行。
- **Rails** — Hotwire 哲学，把「HTML 片段」当成线缆协议，连启封轮询拿回来的都是 HTML。
- **Spring MVC** — 传统 JVM SSR，Thymeleaf + HTMX，两套皮肤一起渲出、脚本只给当前皮肤挂测试钩子。

---

## 3. 技术栈定位与设计哲学

如果说 §2 的表格是「参数」，这一节就是「人格」。每个框架都在回答同一个问题——「同一个进程同时当前后端，HTML 在哪生成、浏览器拿到多少 JS？」——但它们的答案背后，是两种世界观、五种取舍。

先把谱系画出来，后面所有差异都挂在这条轴上：

```
同构 JS（前后端同一种语言，服务端渲染后 hydration 成客户端应用）
  Next.js ───────── Nuxt
        │
        │  ← 边界越往左越「模糊」：JS 同时跑在两端，客户端要接管整棵树
        │  ← 边界越往右越「锐利」：服务端渲 HTML，浏览器只做局部增强 →
        │
  Spring MVC ─── Rails ─────────── Laravel
服务端模板 + 增强（后端语言渲 HTML，少量 JS 做交互）
        HTMX        Turbo         Alpine + fetch
       （片段）    （片段）      （孤岛为主）
```

> **2.0 让这条轴的右半边变「胖」了**。星轨时钟、时笺标尺、长按封缄、翻牌倒计时、View Transition 换肤……这些交互本质上只能在浏览器里做，
> 于是模板阵营的客户端 JS 从 1.x 的几百行涨到了两三千行（§4）。边界依然在「服务端渲 HTML、客户端做增强」之间，只是「增强」那一侧的分量重了一个数量级。

### 3.1 Next.js —— 「服务端和客户端是同一棵树的两种节点」

- **一句话设计哲学**：用 React Server Components 把「在服务端跑」变成组件的一种默认属性。`layout.tsx` / `page.tsx` 默认是 Server Component（能直接调服务层取数），需要交互的部分标 `"use client"`——**而客户端组件也会在服务端先渲染成 HTML**，到浏览器再水合接管。
- **定位**：同构全栈的**当代标准答案**。生态最大、概念最前沿，把「前端框架」长成了「全栈框架」。
- **它在优化什么**：**消除前后端的接缝**。同一份 TypeScript 类型、同一个进程、同源无 CORS；首页、详情、关于页的首屏数据由 Server Component 经 `lib/server/page-data.ts` 直接调 `services/*`（同进程函数调用，不绕 HTTP），首屏即内容。`import "server-only"` 是编译期防火墙，服务层被客户端组件引入会在 `next build` 时报错。
- **它拿什么去换**：**「这段代码到底在哪跑」的认知负担**与**水合的隐式复杂度**。客户端组件的渲染函数照样在服务端跑一遍，渲染期不能碰 `window` / `localStorage` / `Date.now()`；按请求变化的值（皮肤、渲染时刻、广场首屏）要经 Context 交给 `useSyncExternalStore` 的 `getServerSnapshot`，否则水合不一致。
- **本项目里的体现**：2.0 的 `hooks/`、`stores/`、`skins/`、`components/` 与 `frontends/react-ts` 逐文件对应（差别主要是导入路径换成 `@/lib/router` 适配层，以及 SSR 需要的 seed）；页面入口放在 `views/`（`pages/` 是 Next 的保留目录）。1.x 用来在服务端识别用户的 httpOnly `ht_session` cookie 已移除，令牌按 2.0 方案放在 localStorage，公开页一律匿名渲染。

### 3.2 Nuxt —— 「渲染方式应该能按路由逐个选」

- **一句话设计哲学**：默认开启通用渲染——页面先在服务端 SSR 出带数据的 HTML，再 hydrate 成 Vue 应用；但**每条路由都能单独选**是 SSR 还是纯客户端，由 `routeRules` 一行声明。
- **定位**：Vue 生态的**同构全栈方案**，与 Next.js 几乎一一对应（Nitro 对 Next Server、`useAsyncData` 对 RSC 取数）。比 Next 少了 Server Component 这一等公民，多了「自动导入」与「按路由切渲染」的 DX。
- **它在优化什么**：**渲染策略的细粒度可调**。广场和详情走 SSR，`useAsyncData` 发起同源 `$fetch`，服务端渲染时 Nitro 在本进程直接执行对应的 API 处理器；`/create`、`/login`、`/register`、`/me/**` 用 `routeRules: { ssr: false }` 退回客户端渲染，绕开「服务端看不见 localStorage 里的令牌」这个难题（§7.2）。
- **它拿什么去换**：**SSR 的「两端都要能跑」约束**与**一批暗规则**。`window`/`document` 必须守卫，`.client.ts` 后缀对插件 / 组件有效、对路由 middleware 无效；皮肤 Cookie 与 localStorage 不一致时，要等 `app:suspense:resolve`（页面接管完成）再切视图。
- **本项目里的体现**：客户端层从 `frontends/vue3-ts` 移植，131 个同路径文件里 80 个逐字相同；评审后补了全栈里最完整的多标签页刷新方案（Web Locks + `storage` 事件）并恢复惰性刷新（§7.2）。

### 3.3 Laravel —— 「服务端把数据备好、把 HTML 渲完，浏览器只点睛」

- **一句话设计哲学**：一次请求进来，Controller 把数据准备好，Blade 在服务端渲出 HTML；需要即时反馈的局部，才用 Alpine.js 在客户端补一撮状态。
- **定位**：PHP 现代全栈的**最佳代表**。约定优于配置、电池全包（路由/ORM/模板/校验），是「服务端渲染 + 渐进增强」这条老而弥坚路线的当代标杆。
- **它在优化什么**：**直觉与一致性**。API 与页面**共用同一套 Service**；受保护页面由控制器直接 302 到 `/login?redirect=…`，第一帧就是对的；Eloquent ORM（模型 + 关系 + Cast）是 Laravel 的招牌。
- **它拿什么去换**：**复杂局部交互要自己拼**。没有 Turbo / HTMX 那种「HTML 片段协议」，2.0 的双皮肤视图全部交给 Alpine 在浏览器里挂载：Blade 先输出一段与皮肤无关、可直接阅读的首屏（`data-server-rendered`），Alpine 初始化后用 `<template x-if>` 挂上当前皮肤的视图，再把那段首屏移除。
- **本项目里的体现**：每个页面的业务状态（搜索与防抖、8 格输码、草稿与提交锁、表单、启封轮询）都放在外层 `x-data`，两套皮肤视图挂在它下面，切皮肤只换内层 DOM；客户端 JS 拆成 `ht-core` / `ht-plaza` / `ht-create` / `ht-capsule-account` 四个模块，无构建直出。

### 3.4 Rails —— 「HTML 本身就是 API，片段就是线缆协议」

- **一句话设计哲学**：Hotwire 的主张——服务端继续渲染 HTML，把「局部更新」也变成 HTML：Turbo Frame 替换一个框、Turbo Stream 推送「更新这一段」的 HTML 指令。浏览器不解析 JSON 再渲染，而是**直接吞服务端发来的 HTML 片段**。Stimulus 只管那些 HTML 表达不了的小交互。
- **定位**：「HTML over the wire」哲学的**旗手**。它质疑「为什么局部更新一定要在客户端用 JSON 重渲染一遍」，主张把渲染权牢牢留在服务端。
- **它在优化什么**：**用最少的客户端基础设施拿到接近 SPA 的体验**。零前端构建（Importmap + Propshaft，浏览器直接加载 ES Module）；广场网格、个人列表、胶囊正文是 Turbo Frame，封存回执由 Turbo Stream 回送；五家里源码总量最少（§4）。
- **它拿什么去换**：**片段协议的心智**与**约定的厚度**。要理解 Turbo Drive / Frame / Stream 各管什么；Rails 的「约定优于配置」对新手是黑魔法。2.0 的仪式感交互仍需 19 个 Stimulus controller（2 313 行 JS）。
- **本项目里的体现**：服务端一次输出两套皮肤（`data-skin-only="paper|amber"`），`lib/skin_view.js` 只给当前皮肤的元素挂上 `data-testid`；倒计时归零后轮询的是服务端渲好的正文片段，确认开启后直接换进 `turbo-frame`；`CookieTokenBridge` Rack 中间件把同源 cookie 注入成 Bearer。

### 3.5 Spring MVC —— 「传统 JVM SSR，用 HTMX 给老架构补上局部刷新」

- **一句话设计哲学**：经典的 `@Controller` + Thymeleaf 服务端渲染整页，再用 HTMX 这个「HTML 属性扩展」把局部刷新声明在标签上，服务端返回 HTML 片段，HTMX 负责换进 DOM。
- **定位**：**企业级 JVM SSR 的当代形态**。在「Spring Boot 全家桶 + 模板引擎」这套最稳的大型团队架构上，用 HTMX 这味轻量调料补齐现代交互，而不引入完整前端框架。
- **它在优化什么**：**可治理性与渐进现代化**。类型系统、依赖注入、Spring Data JPA、统一异常处理——大型团队要的结构和约束都在；HTMX 让旧 SSR 应用不重写就能有局部刷新（`/ui/plaza/grid`、`/ui/plaza/overview`、`/ui/capsules/{code}/opened`、`/ui/me/{kind}/rows` 四个片段端点）。
- **它拿什么去换**：**运行时重量**与**抽象在边界处的反咬**。JVM 冷启动最慢、胖 JAR 最重；JPA/Hibernate 抽象最厚，跨库时要一路下沉到自定义 `JdbcType`；2.0 的交互让它写了五家里最多的手写 JS（3 932 行原生 JS）。
- **本项目里的体现**：`@RestController` 承载 JSON 契约、`@Controller` + Thymeleaf 渲页、`FragmentController` 返回 HTMX 片段；`CookieTokenFilter` 做 cookie→Bearer 桥；`CookieAuthService.rotateOnce` 是五家里唯一的**跨请求** refresh 单飞（§7.2）。

### 3.6 五句话速记

> - **Next.js**：服务端组件取数、客户端组件也先在服务端渲——同构最彻底，代价是「这段在哪跑」的认知负担与水合。
> - **Nuxt**：渲染方式按路由可选——混合渲染最灵活，代价是 SSR 两端兼容的暗规则。
> - **Laravel**：服务端备好数据、Alpine 挂上皮肤——心智最直觉，代价是复杂交互全压在 Alpine 上。
> - **Rails**：HTML 即协议——源码最省、局部刷新优雅，代价是片段协议与约定的厚度。
> - **Spring MVC**：JVM SSR + HTMX 补刷新——最可治理，代价是运行时重量、跨库下沉与最多的手写 JS。

---

## 4. 代码量对比

**统计口径**：仅计入 git 跟踪的实现源码，排除依赖与构建产物、压缩过的第三方脚本（`alpine.min.js`、`htmx.min.js`）、测试、迁移 SQL 与 CSS（2.0 里各家自己的 CSS 只有 22–65 行胶水）。分三栏：
**服务端**（业务 + API + 页面控制器）、**模板/视图**（Blade / ERB / Thymeleaf）、**客户端**（浏览器里运行的 JS；Next / Nuxt 的 `.tsx` / `.vue` 既是服务端渲染的模板又是客户端组件，归在这一栏）。
1.x 列按同样的分栏重算（取 2.0 主体提交 `0c60082` 时的版本），所以与本文 06-10 版的表不能逐格对照。

| 全栈 | 服务端 1.x → 2.0 | 模板/视图 1.x → 2.0 | **客户端 1.x → 2.0** | 共享类型 | **合计 2.0**（1.x） | 测试 2.0 |
|---|---:|---:|---:|---:|---:|---:|
| **Next.js** | 2 321 → 2 608 | （RSC 页面）1 502 → 178 | **2 321 → 10 241** | 238 | **13 265**（6 333） | 仅 `tsc` 类型检查 |
| **Nuxt** | 2 163 → 2 097 | — | **3 663 → 9 542** | 212 | 11 851（6 019） | 107 |
| **Spring MVC** | 3 567 → **4 324** | 744 → 3 877 | 600 → **3 932** | — | 12 133（4 911） | 271 |
| **Laravel** | 2 190 → 2 937 | 675 → **4 495** | 349 → 3 071 | — | 10 503（3 214） | 499 |
| **Rails** | 2 118 → 2 378 | 792 → 1 865 | 700 → 2 313 | — | **6 556**（3 610） | 350 |

### 怎么读这张表

1. **服务端几乎没动，增量全在页面一侧**。2.0 的接口增量（两个统计端点 + 收藏 / 删除 / 日历年 / 字面匹配 / 路径 UUID 规则）让服务端变化在 −66 ～ +757 行之间（Nuxt 甚至少了 66 行）；页面一侧却普遍翻了几倍。这与后端对比的结论一致：分层清楚时，新规则落在各自的 service 里，不需要动骨架。
2. **同构阵营的客户端层就是 SPA 参考前端**。Next 的客户端 10 241 行，React 参考前端 9 897 行；Nuxt 的客户端 9 542 行，Vue 前端 9 433 行。Nuxt 与 `frontends/vue3-ts` 同路径的 131 个文件里 80 个逐字相同；Next 与 `frontends/react-ts` 同路径的 46 个文件里 9 个逐字相同，其余差别主要是导入路径换成 `@/lib/router` 适配层、SSR 需要的 seed 与少数文案。
   1.x 时 Next 有 1 502 行 RSC 页面、页面逻辑写在服务端组件里；2.0 页面入口只剩 178 行，页面主体全部变成「参与 SSR 的客户端组件」——**这是同构框架面对「复杂交互 + 两套皮肤」时的自然选择：直接复用 SPA**。
3. **模板阵营被 2.0 逼出了几千行 JS**。Laravel 的客户端 JS 从 349 行涨到 3 071 行（×8.8），Spring 从 600 到 3 932（×6.6），Rails 从 700 到 2 313（×3.3）。
   星轨时钟、标尺、长按封缄、换肤转场、启封动画都只能在浏览器里做，HTML 片段协议帮不上忙。**Rails 涨得最少**，因为广场网格、个人列表、胶囊正文、封存回执这些「数据变了要重渲」的部分都还是 Turbo 片段，JS 只做纯浏览器行为。
4. **Rails 总量最少、Next 最多**。Rails 6 556 行，约为 Next 的一半：Ruby 的表达力 + 片段协议把「列表渲染」留在服务端、只写一份。Spring 的服务端 4 324 行仍是五家最多，Java 的类型样板与后端对比里的 Spring Boot 一脉相承。

### 浏览器实际拿到多少 JS

代码行数只说明「写了多少」，浏览器下载量才说明「运到客户端多少」。2026-11-26 实测（gzip 为逐个文件压缩后求和；Laravel / Rails / Spring 自写的 JS 是未压缩的源码直出）：

| 全栈 | 浏览器 JS | gzip | 说明 |
|---|---:|---:|---|
| Rails | 241 KB | **72 KB** | Turbo 106 KB + Stimulus 46 KB + 自写 25 个 ES Module 89 KB |
| Laravel | 163 KB | **50 KB** | Alpine 46 KB + 自写 4 个模块 116 KB |
| Spring MVC | 209 KB | **58 KB** | HTMX 51 KB + 自写 `app.js` / `create.js` 158 KB |
| Nuxt | 469 KB（43 个 chunk） | 178 KB | 入口 chunk 211 KB / gzip 79 KB，其余按路由懒加载 |
| Next.js | 1 103 KB（51 个 chunk） | 345 KB | `next build` 报告的首屏 JS：`/` 133 KB、`/create` 135 KB、`/login` 138 KB（均为 gzip），共享部分 103 KB |

```
浏览器 JS（gzip，按页）：Laravel 50 < Spring 58 < Rails 72  <<  Nuxt ~79+ < Next 133
```

这条排序仍是 §3 那条谱系轴的数字投影：**越靠「服务端模板」端，运到浏览器的 JS 越少；越靠「同构」端，客户端越重**。
差距从 1.x 的「190 行 vs 2 647 行」收窄到 2.0 的「约 50–70 KB vs 130 KB」：模板阵营自己的 JS 变多了，同构阵营则一直要多带一个完整的框架运行时（React 或 Vue + 水合逻辑）。
另外，五家都带着同一份两套皮肤的样式（压缩后约 750 KB），在这个项目里它比任何一家的 JS 都大（见前端对比 §13）。

---

## 5. 双入口架构：一个进程，两套接口

这是全栈区别于「纯前端」「纯后端」的结构性特征，五栈**无一例外**地共享同一个骨架：

> **同一个进程，同时暴露两张脸：一张 `/api/v1/*` 的 JSON API（给契约测试 + 浏览器 `fetch`），一张 HTML 页面（给浏览器导航）。两张脸共用同一套业务 Service。**

| 全栈 | JSON API 入口 | 页面入口 | 页面怎么取数 | 共用业务层 |
|---|---|---|---|---|
| Next.js | `app/api/v1/**/route.ts` | `app/**/page.tsx`（RSC）→ `views/*` | Server Component 经 `lib/server/page-data.ts` 直接调服务层 | `src/services/*` |
| Nuxt | `server/api/v1/**.<method>.ts` | `pages/**.vue` | `useAsyncData` 发同源 `$fetch`，SSR 时 Nitro 在本进程执行 API 处理器 | `server/services/*` |
| Laravel | `routes/api.php` → `HelloTimeApiController` | `routes/web.php` → `Web/*Controller` + Blade | 控制器调 Service，首屏内容写进 HTML；当前用户、头像表等经 `window.__HT_*__` 交给 Alpine | `app/Services/*` |
| Rails | `Api::V1::*Controller` | 页面控制器 + ERB，片段 `/ui/*` | 控制器调 Service，片段同样由控制器渲染 | `app/services/*` |
| Spring MVC | `@RestController` | `@Controller` + Thymeleaf，片段 `FragmentController` `/ui/*` | 控制器调 Service | `service/*` |

**为什么必须有两张脸？** 因为 117 个契约用例是黑盒打 JSON API 的，而 88 条 UI 冒烟是真浏览器点页面的。**把两张脸粘在一起、不让行为分叉的，是「共用同一套 Service」这条铁律**：
无论是 `POST /api/v1/capsules` 还是在创建页提交表单，最终都落到同一个创建逻辑。业务逻辑只有一份，这是全栈相对「前端 SPA + 独立后端」的最大结构红利。

页面取数的方式也是一条小谱系：Next 与模板阵营**直接调服务层**（同进程函数调用），Nuxt **走一遍自己的 API 处理器**（`$fetch` 在服务端被 Nitro 短路成函数调用，不经网络，但经过同一套校验与响应外壳）。
后者的好处是页面与 API 天然同口径，代价是取数要按 HTTP 语义组织。

---

## 6. 渲染模型：HTML 到底在哪里生成

这是五个框架最深层的差异，也是其余一切（客户端 JS 多少、状态住哪、首屏与 SEO、怎么做局部刷新）的根因。按「HTML 生成位置」可分成三大阵营：

### ① 同构 SSR + 水合（Next / Nuxt）

服务端先把带数据的 HTML 渲出来，送到浏览器后再 hydrate 成一个完整的前端应用接管交互。HTML 在**两端都会生成**：首屏在服务端，之后的更新在客户端。

- **Next**：Server Component 取首屏数据（广场第一屏、筛选数量、年鉴、精选；详情含 `generateMetadata` 生成的标题与描述），客户端组件在服务端渲成 HTML，水合后翻页、筛选、搜索、收藏都走 `/api/v1`。两套皮肤切换只在客户端用同一份数据重渲，不请求服务端。
- **Nuxt**：公开页 SSR、登录相关页 `ssr: false`。按路由选，是 Nuxt 区别于 Next 最直观的一点。

### ② HTML-over-the-wire 片段（Rails / Spring）

整页由服务端模板渲染；**局部刷新也由服务端渲染成 HTML 片段**，浏览器收到后直接换进 DOM，不在客户端用 JSON 重渲染。

- **Rails / Turbo**：Turbo Drive 接管站内导航；广场网格（`plaza-grid`）、个人列表（`my-list`）、胶囊正文（`capsule-body`）是 Turbo Frame；封存回执由 Turbo Stream（`update` / `replace`）回送。
- **Spring / HTMX**：`hx-boost` 接管导航，`htmx.ajax` 拉取 `/ui/*` 片段，`hx-swap-oob` 顺带更新页面其他位置（如筛选数量）。

### ③ 服务端可读首屏 + 客户端挂载视图（Laravel）

Blade 渲出整页，其中有一段与皮肤无关、可直接阅读和提交的首屏内容（广场的搜索表单、列表与分页链接都是普通 HTML）；
两套皮肤的视图以 `<template x-if>` 随页面下发，Alpine 初始化时只实例化当前皮肤那一份、移除首屏那一段。需要契约行为时 `fetch /api/v1/*`。
它比 ② 更少依赖「服务端发 HTML 片段」，更多是「Blade 产出模板、Alpine 在浏览器里实例化」——2.0 的 Laravel 在渲染模型上其实离 ① 更近了一步。

### 同一个「到点开启」，两种载荷

胶囊倒计时归零后，五家都要**以服务端 `isOpened` 为准**：未确认时按 1s、2s… 退避重试（≤5s），胶囊已被删除（404）就停下。这个需求把渲染模型的差异放在了显微镜下——**轮询拿回来的是什么**：

| 全栈 | 轮询端点 | 载荷 | 确认开启后 |
|---|---|---|---|
| Next / Nuxt / Laravel | `GET /api/v1/capsules/{code}` | JSON | 客户端用数据重渲正文（React / Vue / Alpine） |
| Rails | 详情页的正文片段 | **HTML** | 整段换进 `turbo-frame`；404 时 `Turbo.visit` 重载本页 |
| Spring MVC | `/ui/capsules/{code}/opened` | **HTML 片段** | 换进页面；404 / 422 时停止轮询 |

> 同一个「等服务端点头」，同构阵营拿数据回来自己渲，片段阵营直接拿渲好的 HTML。秒级跳动的倒计时则五家都在客户端（服务端不可能每秒重渲整页）。
> 评审中的一条共性坑也出在这里：**片段接口对已删除的胶囊必须返回 404**，返回 500 会让前端每 5 秒轮询到天荒地老（spring-mvc 评审后修复，§12）。

---

## 7. 服务端看不见的两样东西：皮肤与令牌（2.0 新增）

2.0 的两个客户端状态都存在 `localStorage`：皮肤与明暗（`hellotime.skin` / `hellotime.theme`），以及 refresh token 与用户信息。SPA 不在乎，因为 HTML 本来就是浏览器生成的。
全栈却要在服务端生成第一屏——**服务端渲染时读不到 `localStorage`**。五家对这两样东西给出了不同的答案。

### 7.1 皮肤：第一屏渲哪一套

首帧前，五家的 `<head>` 内联脚本都会从 `localStorage` 写好 `<html data-skin data-theme>`，保证样式不闪。难的是**DOM**：两套皮肤的结构不同，服务端得决定输出哪一套，而测试钩子又不允许同时存在两份。

| 全栈 | 服务端输出 | 浏览器怎么对齐 | 代价 |
|---|---|---|---|
| Next.js | **只输出一套**：读偏好 Cookie（`ht-skin` / `ht-theme`，切换时与 localStorage 同步写） | Cookie 与 localStorage 不一致时首帧脚本打上 `data-skin-pending` 暂藏内容，水合后换成本地皮肤并校正 Cookie | 偏好多存一份；不一致时有约 100–170ms 的空白 |
| Nuxt | **只输出一套**：读皮肤 Cookie（只记皮肤，明暗只在本地） | 不一致时等 `app:suspense:resolve`（页面接管完成）再换视图 | 同上 |
| Laravel | **不输出皮肤 DOM**：只给一段与皮肤无关的可读首屏，两套皮肤视图作为 inert 的 `<template x-if>` 下发 | Alpine 按 `$store.ui.skin` 只实例化一套，并移除首屏那一段 | 有皮肤的界面要等 Alpine 初始化才出现 |
| Rails | **两套都输出**（`data-skin-only="paper|amber"`），CSS 按 `<html data-skin>` 显示一套 | `syncSkinHooks()` 只给当前皮肤的元素写 `data-testid`（源值存在 `data-view-testid`） | HTML 体积约翻倍；换肤零网络往返 |
| Spring MVC | **两套都输出**（`data-skin-view="paper|amber"`），CSS 按 `<html data-skin>` 显示一套 | `syncSkinDom()` 把非激活皮肤的钩子暂存到 `data-ht-testid` 并移除原属性，换肤与每次 `htmx:afterSwap` 后重跑 | 同上；每个片段换入后都要重新同步 |

三种思路：**让服务端知道**（Next / Nuxt 用 Cookie 传话）、**让服务端不必知道**（Laravel 把皮肤视图推迟到浏览器）、**两套都给、让浏览器挑**（Rails / Spring）。
最后一种最「服务端」，也最受测试钩子唯一性规则的折磨——两家各自写了一段「搬运 `data-testid`」的脚本，Spring 还要在每次 HTMX 换入片段后重跑一次。

> 切换皮肤时保留状态（X5）在五家里也对应三种做法：Next / Nuxt 沿用 SPA 的共享 store；Laravel 把状态放在外层 `x-data`、皮肤视图挂在里层；
> Rails / Spring 两套 DOM 一直都在，切皮肤只是换显隐，不存在「视图被销毁」这回事；代价是两套 DOM 各有一份表单，跨皮肤延续表单状态要专门处理（Rails README 迁移笔记第 2 条）。

### 7.2 令牌：服务端认不认得你

| 全栈 | 会话存在哪 | 服务端渲染时认得用户吗 | 受保护页守卫 | refresh 单飞的范围 |
|---|---|---|---|---|
| Next.js | localStorage（access 在内存） | 不认得：公开页一律匿名渲染，收藏状态等「个人投影」水合后补取 | 客户端 `<AuthGate>` | 本标签页（模块级 Promise）；启动时仍主动 `refreshMe()` |
| Nuxt | localStorage | 不认得：公开页匿名 SSR；登录相关页 `ssr: false` | 客户端路由中间件 | **跨标签页**：Web Locks 串行刷新，进锁后先取其他标签页刚换出的令牌；`storage` 事件同步登出 / 换号；惰性刷新 |
| Laravel | httpOnly cookie `ht_access` / `ht_refresh` | 认得（只认 access cookie） | **服务端 302** | 浏览器脚本调 `/api/v1/auth/refresh` 时本标签页单飞；页面请求不轮换 |
| Rails | httpOnly cookie + Rails CSRF | 认得；access 缺失或过期时在页面请求里用 refresh 轮换 | **服务端 302** | 页面请求里直接轮换，没有跨请求合并 |
| Spring MVC | httpOnly cookie | 认得；同上 | **服务端 302** | **跨请求**：`rotateOnce` 按 refresh 哈希做进程内单飞并缓存结果几秒 |

两大阵营的取舍很清楚：

- **localStorage 阵营（Next / Nuxt）** 直接复用了 SPA 的鉴权代码，契约与客户端逻辑零改动；代价是服务端永远以匿名身份渲染，「我收藏过没有」这类个人信息要水合后再补，守卫也只能在客户端做（Svelte 那种「首帧跳转只改地址栏」的坑在 Next 里不会出现，因为 `<Navigate>` 在服务端不输出、只在水合后执行）。
- **cookie 阵营（Laravel / Rails / Spring）** 让服务端认得用户，守卫在服务端 302、第一帧就是对的；代价是要多维护一套 cookie 的种植、清除与轮换，而且**轮换发生在服务端**，并发问题从「多个标签页」变成了「多个请求」。

最后一点是全栈评审里最重要的一条发现：同一个 refresh token 被两个并发请求各轮换一次，第二次会被当成重放 → 整族吊销 → 误登出。
localStorage 阵营的并发来自多个标签页（Nuxt 用 Web Locks 解决，Next 尚未处理，与五个 SPA 一样记在升级指南「已知未修」）；
cookie 阵营的并发来自同一浏览器的多个请求（多标签页同时恢复、连点、预取）——cookie 本身在标签页之间是共享的，旧标签页下一次请求自然带上新 cookie，所以问题只剩「真正同时在途的请求」。
Spring 用 `rotateOnce` 在进程内合并；从代码看，Rails 的 `refresh_session` 在每个页面请求里直接调 `AuthService.refresh`，没有跨请求合并，并发恢复时仍可能触发重放判定（未实测）。
Laravel 的页面请求只认 access cookie、从不轮换，续期全靠浏览器脚本；从代码看，access cookie 过期后若先直接导航到受保护页，服务端会先 302 到登录页（未实测）。

---

## 8. 数据层与跨库：同一道难题的五种解法

每个全栈都要让**同一份业务代码同时支持 PG 与 SQLite**，而两者在 **UUID**、**时间戳**和布尔上语义不同。这与后端对比 §6 是**同一道题**。

| 全栈 | 数据访问 | 跨库适配机制 | SQLite 写事务 | PG 加锁 |
|---|---|---|---|---|
| Next.js | Drizzle ORM | 双 schema + 按 `DB_DRIVER` 动态 import 驱动；`lib/server/ids.ts` 同时匹配两种 UUID 写法 | 进程内队列 + `BEGIN IMMEDIATE`（`withTx`） | 事务内 `SELECT … FOR UPDATE` 锁胶囊行 |
| Nuxt | Drizzle ORM | 双 schema + 动态驱动；`records.ts` 统一输出格式 | 单独的串行写连接，进事务先取写锁 | Drizzle 事务内先锁胶囊行 |
| Laravel | Eloquent ORM | `CrossDbBoolean` Cast + `HasCrossDbKey` + `CrossDb` 边界换算 | 连接配置 `transaction_mode = IMMEDIATE`、`busy_timeout = 5000` | `lockForUpdate()`，先锁胶囊再动收藏 |
| Rails | Active Record | 自定义 SQLite UUID / 时间类型 + `StoredUuid` + `CrossDb` | Active Record 事务 | `rel.lock` |
| Spring MVC | Spring Data JPA | Hibernate `CrossDbUuidJdbcType` / `CrossDbOffsetDateTimeJdbcType` + 自实现 `ValueBinder` | JPA 事务 | Repository 方法上的 `FOR UPDATE` |

**两端规律一致**（呼应后端结论）：Drizzle 贴近 SQL，跨库 = 两份 schema + 动态选驱动，直白；Eloquent / Active Record 在 ORM 类型层加适配器（Cast / Type），中等成本；
Spring 的 JPA 抽象最厚，平时最省心，跨库时必须一路下沉到 Hibernate 的 `JdbcType` / `ValueBinder` 这种底层 SPI——抽象帮你挡住的复杂度，在边界处原样还回来。

### 2.0 在数据层加的几道题

- **种子主键是 32 位 hex、应用新建的是带连字符格式**：五家都在 SQLite 下「查找时两种都匹配、写外键时用查到的原始主键、对外统一输出带连字符」。Laravel 与 Rails 的经验相同：**id 在模型里保持存储格式，只在边界换算**，不要让 ORM 的 UUID cast 把关系绑定的值改掉。
- **时间戳文本比较**：PG 的 `timestamptz` 用 Drizzle `mode: "string"` 读回来是 `2026-01-01 00:00:00+00`，不是 ISO（Next 输出前统一 `toISOString()`）；Laravel 写入改成 6 位微秒 UTC，Rails 比较时补齐小数秒，都是为了同一秒内的整秒与小数秒能正确排序。
- **better-sqlite3 的事务只接受同步回调**（Next / Nuxt 共同的坑）：async 回调会在第一个 `await` 之前就提交，所以两家都没有直接用 Drizzle 的 SQLite 事务，而是自己串行化写操作。
- **删除连带收藏**：五家都在同一事务里先删收藏再删胶囊，不依赖 SQLite 默认关闭的外键级联；Nuxt / Rails / Spring / Laravel 的测试里都有「关闭外键后删除」的回归用例。

---

## 9. 鉴权桥：Bearer 契约 + cookie 页面的双重身份

全栈鉴权比纯后端难，难就难在 §5 的「双入口」：同一个用户，在契约测试眼里是 `Authorization: Bearer <token>`，在 cookie 阵营的浏览器眼里却是一个 httpOnly cookie。
cookie 阵营的解法是同一个模式——**cookie → Bearer 桥**：

| 全栈 | 桥 | 形态 |
|---|---|---|
| Spring MVC | `CookieTokenFilter` | Servlet Filter，在过滤器链最前把 cookie 注入成 `Authorization` 头 |
| Rails | `CookieTokenBridge` | Rack 中间件，只对 `/api/v1/*`、且请求里没有 `Authorization` 头时注入 |
| Laravel | `AuthService::currentUser` 双读 | 先读 `Authorization`，没有再读 `ht_access` cookie；登录 / 注册 / 刷新 / 登出 / 改密的 API 响应同步种植或清除 cookie |
| Next.js / Nuxt | 不需要 | 浏览器与契约测试一样发 Bearer（令牌在 localStorage），1.x 的 Next `ht_session` cookie 已移除 |

> 这套「桥」的精妙之处：**JSON API 那一侧完全不用为浏览器特殊处理**——它永远只认 Bearer，cookie 的事在更外层（Filter / 中间件）就翻译完了；
> 桥只在「没有 `Authorization` 头」时介入，所以契约里「无鉴权 → 401」的用例不受影响。
> 2.0 里两个同构全栈干脆不再需要这座桥：它们放弃了「服务端认得用户」，换来与 SPA 完全相同的鉴权路径（§7.2）。

五栈底层都是同一套 **JWT(HS256) + refresh token 家族轮换**（`refresh_tokens` 表的 `family_id` / `revoked_at`），与十个后端一致。
一个跨栈细节：Laravel 13 的 `BcryptHasher` 只认 PHP 的 `$2y$` 前缀，而种子（Python）与其他栈写入的是 `$2a$` / `$2b$`，默认的 `Hash::check()` 会抛异常；Laravel 关掉了 `bcrypt.verify` 并直接用 `password_verify()`。**共用一个数据库的多栈项目，连密码哈希的前缀都是契约的一部分。**

---

## 10. 客户端增强：从「整个框架」到「一撮属性」

§4 量化了差异，这里看它们各自的形态——同一个「点一下有反应」的需求，五种增强机制：

| 全栈 | 客户端增强机制 | 2.0 里承担的事 |
|---|---|---|
| Next.js | React 客户端组件（参与 SSR） | 全部交互，与 React 参考前端相同 |
| Nuxt | Vue 组件 + Pinia | 全部交互，与 Vue 参考前端相同 |
| Laravel | Alpine.js `x-data` / `$store` | 全部交互 + 两套皮肤视图的挂载；页面状态都在外层 `x-data` |
| Rails | Stimulus controller（19 个） | 防抖搜索、8 格输码、倒计时与启封、长按封缄、时笺标尺与日历、琥珀星轨时钟、草稿记忆；列表与正文仍是 Turbo 片段 |
| Spring MVC | HTMX 属性 + 原生 JS | 换肤、星空画布、8 格码、倒计时、创建页仪式；列表与揭晓仍是 HTMX 片段 |

### 一个被 2.0 推翻的教训：收藏为什么不再用「同步 XHR」

1.x 版本文记了一个「反直觉但正确」的取舍：Rails 和 Spring MVC 的收藏按钮用**同步 XHR**，因为「点收藏 → 立刻导航到 /me/favorites」时，异步请求会被导航 `abort`，跳过去看不到刚收藏的那条。
2.0 两家都改成了 `await fetch` 确认落库后再更新按钮状态与计数（Spring README 迁移笔记第 5 条；Rails 的 `favorite_controller.js` 同样是 `await api(…)`）。
同步 XHR 会阻塞主线程，2.0 的星空画布、翻牌倒计时这些动画在它面前会整体卡住；而「等确认再更新」本身就消除了「乐观更新先于事务提交触发跳转」的窗口——**问题的根源是更新时机，不是请求是否同步**。

Laravel 遇到的是同源的另一类时序问题：登出时如果先把 `$store.auth.user` 置空，`nav-login` 立刻可见，但 `POST /api/v1/auth/logout` 的 `Set-Cookie` 还没落盘，紧接着的路由访问仍带着旧 cookie。修复是 `await api.logout()` 等 cookie 清完再更新界面。

> 这些坑的共同主题：**当「服务端渲染 + cookie 会话」遇上「客户端导航」，时序就会咬你一口**。同构阵营靠客户端路由器统一调度规避，模板阵营则要在「服务端状态 vs 在途请求」的接缝处手动处理。

---

## 11. 依赖与运行形态

| 全栈 | 运行时 | 构建产物 | `./run` 做什么 | 冷启动直觉 |
|---|---|---|---|---|
| Laravel | PHP 内置服务器（macOS / Linux 默认 4 个 worker） | 无需编译 | 同步静态资源（字体、`spec/styles` 拷贝）后启动 | 快 |
| Rails | Puma（Rack） | 无需编译（Importmap + Propshaft） | 直接启动 | 快 |
| Spring MVC | JVM | 胖 JAR | 源码有变更才增量打包，然后 `java -jar` | 打包时最慢；不需重打包时就绪约 1–2s |
| Next.js | Node | `.next/` | **每次都 `next build` 再 `next start`**（dev 的懒编译会撞穿 Playwright 超时） | 慢（构建占大头） |
| Nuxt | Node | `.output/server/index.mjs`（普通 Node 应用） | 构建 Nitro 产物后启动 | 中 |

- **Laravel / Rails 在「轻启动」上是一类**：解释型语言、无构建步骤，改完即跑。Laravel 开 4 个 worker，是为了让等待外部 AI 服务的请求不阻塞页面访问——PHP 内置服务器默认单进程串行。
- **Spring 2.0 把冷启动问题换了个位置**：`./run` 检测到源码未变就直接跑现成的 JAR，就绪从数十秒降到约 1–2 秒；但 `verify-ui-smoke` 仍为 JVM 全栈保留 120s 的 readiness 等待（首次或改动后要打包）。
- **Next 是反过来的**：1.x 时 dev 模式启动快、首次访问慢，2.0 为了冒烟稳定改成每次生产构建，启动成了五家里最慢的一个（构建期间若数据库不可用，SSR seed 会报连接错误但不影响构建）。
- **字体是最大的「依赖」**：`@fontsource/noto-serif-sc` 约 86 MB。Laravel 在构建 / 启动时同步到被忽略的 `public/fonts/`，Rails 由 Propshaft 同源提供，Spring 由 `WebConfig` 直接挂载 `node_modules/@fontsource`，Next / Nuxt 走各自的 CSS 管线。

---

## 12. 评审共性坑在五栈里的落地（2.0 新增）

全栈 2.0 静态评审（2026-11-24 ~ 25）提炼出 6 条共性坑（`docs/05-upgrade-2.0.md` 第 3 节），冒烟都测不出来。按「哪家踩过、怎么修的」整理：

| 共性坑 | 实质 | 落地情况 |
|---|---|---|
| **刷新令牌要跨请求 / 跨标签页单飞** | 同一个 refresh token 被并发轮换两次 → 重放判定 → 整族吊销 | Spring：`rotateOnce` 进程内单飞 + 短时缓存；Nuxt：Web Locks + `storage` 事件；Next：仍只在本标签页内单飞（已知未修）；Rails / Laravel 见 §7.2 |
| **不要启动即刷新** | 整页加载时主动 `/me` 让每次导航都轮换 refresh token | Nuxt 已恢复惰性刷新；Next 仍保留（已知未修）；cookie 阵营由服务端按需轮换，不涉及 |
| **页面错误分 404 与其他** | 只有 404 显示「查无此页 / 查无此码」，400 / 500 显示可重试的出错页 | Spring：`GlobalExceptionHandler` 限定为 `@RestControllerAdvice(annotations = RestController.class)` 只管 JSON，新增 `ViewErrorController` 处理页面；Laravel：查无此码返回 HTTP 404 + `detail-not-found`；Next：`not-found.tsx` 返回 HTTP 404 |
| **轮询要认得「已删除」** | 片段 / 详情接口对被删胶囊必须返回 404，前端据此停止 | Spring 评审后修复（404 / 422 停止）；Rails 收到 404 时 `Turbo.visit` 重载本页；同构阵营与 Laravel 沿用 API 的 404 |
| **自动续页失败不能自动重试** | 「我的」列表删空当前页后自动补读，失败要停下改为手动，否则请求与 toast 死循环 | Spring 评审后修复；Nuxt / Next 用 `ListStatus` 显示 `list-error` / `list-retry` |
| **封存成功只清本次提交的草稿版本** | 请求在途时输入框仍可编辑，成功后比对快照或版本号 | Spring 评审后修复；Nuxt 用草稿版本号；Next 与 React 参考相同 |

**规律**：前四条全部和「服务端 + 浏览器两侧的状态如何对齐」有关——令牌在哪轮换、错误由哪一层渲染、轮询何时停。这正是全栈比 SPA 多出来的那一层复杂度，也是 Spring MVC 这次修得最多的原因：
它是五家里服务端渲染最「重」的一个（两套皮肤都渲、片段最多、cookie 会话），接缝也最多。

---

## 13. 各框架的「招牌坑」（来自各实现 README 的「2.0 迁移笔记」、评审与项目记忆）

| 框架 | 招牌坑 | 规避 |
|---|---|---|
| **Next.js** | `src/pages/` 是 Pages Router 保留目录；`"use client"` 组件也在服务端执行，渲染期不能碰浏览器 API 与 `Date.now()`；zustand 水合时读 `getInitialState()`，模块顶层恢复登录态在 SSR 下无效；better-sqlite3 事务不接受 async 回调；`timestamptz` 的 string 模式不是 ISO | 页面入口改名 `views/`；按请求变化的值经 Context 交给 `getServerSnapshot`；水合后 layout effect 恢复；自写 `withTx` 串行化；输出前 `toISOString()` |
| **Nuxt** | `window`/`document` 在 SSR 期无定义；`.client.ts` 对路由 middleware 无效；皮肤 Cookie 与本地不一致时过早切换会水合不一致；多标签页共用 refresh token | 守卫浏览器 API；登录相关页 `ssr: false`；等 `app:suspense:resolve` 再切；Web Locks + `storage` 事件 |
| **Laravel** | Alpine 把值为 `false` 的属性直接移除（`aria-pressed="false"` 消失）；SVG 里的 `<template x-for>` 会破坏子树；登出先改 UI 后清 cookie 的竞态；`BcryptHasher` 拒绝 `$2a$` / `$2b$`；Eloquent 的标准 UUID cast 让关系绑定用错值；PDO pgsql 布尔返回 `'t'/'f'` | 显式绑定字符串 `'true' : 'false'`；SVG 节点在 Blade 里 `@for` 输出；`await api.logout()`；关 `bcrypt.verify` 用 `password_verify()`；id 不 cast、边界换算；`CrossDbBoolean` |
| **Rails** | 两套皮肤同时在 DOM 里，测试钩子必须唯一；SQLite 里种子、旧 Rails 行与其他栈写出的行 UUID 表示不同；同秒内整秒与小数秒的文本比较 | `syncSkinHooks()` 只给当前皮肤挂钩子；`StoredUuid` 保留原始键值；比较时补齐小数秒 |
| **Spring MVC** | 两套皮肤同时在 DOM 里，且 HTMX 换入的片段也要处理；`@RestControllerAdvice` 不限定范围会把页面异常吞成 500 JSON；同一 SSR 请求重复读用户会重复轮换 refresh；`UUID.fromString("1-1-1-1-1")` 能解析；JPA 跨库要下沉到 `JdbcType` | `syncSkinDom()` + `htmx:afterSwap` 重跑；advice 限定 `RestController` + `ViewErrorController`；request attribute 缓存 + `rotateOnce`；先正则再解析；集中在 `CrossDb*JdbcType`，改 db 脚本后双驱动复验 |

> 这些坑的共同主题，仍然是 §6 的渲染模型：**每个框架「把前后端边界画在哪」，决定了它会在哪里咬你一口。**
> 同构阵营在「服务端没有浏览器 API / 水合不一致」处咬你，模板阵营在「两套 DOM 共存 / cookie 会话的时序 / ORM 跨库」处咬你。2.0 新增的坑里，多数都落在 §7 那两样「服务端看不见的东西」上。

---

## 14. 横向总结与「该读哪一个」

| 你是… | 推荐先读 | 会学到 |
|---|---|---|
| 想要同构全栈的当代标准 | **Next.js** | Server / Client 组件分工、水合一致性（`getServerSnapshot` + seed）；以及「把 SPA 原样搬进 SSR」要改哪些地方 |
| Vue 背景 / 想要可调渲染 | **Nuxt** | 通用渲染 + `routeRules` 混合渲染；全栈里最完整的多标签页刷新方案 |
| 想要直觉的服务端渲染 | **Laravel** | 「数据→模板→HTML」+ Eloquent；Blade 产出模板、Alpine 在浏览器实例化的双皮肤做法 |
| 想体验「HTML 即协议」 | **Rails** | Hotwire（Turbo Frame/Stream + Stimulus），源码最少的全栈；连轮询都拿 HTML |
| Java / 企业团队 | **Spring MVC** | JVM SSR + HTMX + JPA；cookie 会话的跨请求刷新单飞；「重型 ORM 在跨库边界的代价」 |

**最有价值的对照读法**：挑同一件事，在 2–3 家之间并排读——

- **服务端看不见皮肤**：`fullstacks/next/src/lib/preferences.ts`（Cookie 传话）↔ `fullstacks/laravel/resources/views/layouts/app.blade.php`（`<template x-if>`）↔ `fullstacks/spring-mvc/src/main/resources/static/js/app.js` 的 `syncSkinDom`（两套都渲）（§7.1）。
- **刷新令牌的并发**：`fullstacks/nuxt/api/client.ts`（Web Locks，跨标签页）↔ `fullstacks/spring-mvc/.../CookieAuthService.java` 的 `rotateOnce`（跨请求）↔ `fullstacks/next/src/api/client.ts`（本标签页）（§7.2）。
- **到点开启**：Next 的 `hooks/useCapsule.ts`（JSON）↔ Rails 的 `countdown_controller.js`（HTML 片段换进 `turbo-frame`）（§6）。

**贯穿全文的三条主线**：

1. **全栈的本质是「把前后端边界收进一个进程」**——而这条边界画在哪，是这五栈最大的分野。同构阵营（Next / Nuxt）让边界模糊到同一种语言、同一棵树，2.0 里干脆把 SPA 参考前端整份搬了进来；模板阵营（Laravel / Rails / Spring）让边界锐利地落在「服务端渲 HTML / 客户端做增强」之间，只是 2.0 的增强那一侧重了一个数量级。
2. **服务端看不见的东西，决定了全栈要多写什么**——2.0 把皮肤和令牌放进 `localStorage`，SPA 零成本，全栈却各自付出了代价：Cookie 传话、推迟到浏览器挂载、两套都渲再搬运测试钩子；以及「服务端不认得你」或「服务端替你轮换令牌、于是要处理并发」。这是全栈版独有的、比前端 / 后端都更上位的那个变量。
3. **抽象的成本只会换地方出现**（与前端 §4、后端 §6 同源）——同构框架省掉了「前后端分离」的接缝，换来客户端运行时的体量与水合的复杂度；模板框架省掉了客户端的重量，换来两套 DOM 共存与 cookie 会话的时序；JPA 省掉了平时的 SQL，换来跨库时下沉到底层 SPI。没有免费的午餐，只有不同的账单。

这正是这套多栈教学项目想让你亲手摸到的东西——全栈、前端、后端三篇对比，是同一个道理的一体三面。

---

### 附：复现本文数据

```bash
# 分栏行数（§4）：在仓库根目录对各目录求和，排除测试与 *.min.js（以 rails 为例）
git ls-files fullstacks/rails/app/javascript | xargs wc -l | tail -1          # 客户端
git ls-files fullstacks/rails/app/views | xargs wc -l | tail -1               # 模板
git ls-files fullstacks/rails/app/{controllers,services,models,lib} fullstacks/rails/lib \
  fullstacks/rails/config/routes.rb fullstacks/rails/config/initializers | xargs wc -l | tail -1   # 服务端
# 1.x 列：把上面的文件换成 git ls-tree -r --name-only 0c60082 <目录>，逐个 git show 0c60082:<文件> | wc -l 求和

# 同构全栈与参考前端的相似度（§4）
for f in $(cd frontends/vue3-ts/src && git ls-files composables stores skins components lib api types); do
  [ -f fullstacks/nuxt/$f ] && diff -q frontends/vue3-ts/src/$f fullstacks/nuxt/$f >/dev/null && echo same; done | wc -l

# 浏览器 JS（§4；Next / Nuxt 先 ./build，next build 的输出里有每条路由的 First Load JS）
for f in $(find fullstacks/nuxt/.output/public/_nuxt -name '*.js'); do echo "$(wc -c <$f) $(gzip -c $f | wc -c)"; done | awk '{r+=$1; g+=$2} END{print r, g}'

# 契约验证（双库各 117 用例；会重置 DB_URL 指向的库，用独立验证库）
DB_URL=<独立 PG 库> ./verification/scripts/verify-contract.sh <next|nuxt|laravel|rails|spring-mvc>
DB_DRIVER=sqlite DB_URL=sqlite:////tmp/hellotime-contract-<name>.db ./verification/scripts/verify-contract.sh <…>
# UI 冒烟（44 个用例 × 两套皮肤）与令牌检查
./verification/scripts/verify-ui-smoke.sh <next|nuxt|laravel|rails|spring-mvc>
./verification/scripts/verify-design-tokens.sh <…>
```
