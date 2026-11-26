# HelloTime Pro · 五个前端实现全面对比

> 对比对象：`frontends/` 下已完成 2.0 升级并通过 UI 冒烟验证的 5 个前端
> —— **React**（参考实现）、**Vue 3**、**Angular**、**Svelte 5**、**SolidJS**。
> **2.0 版**（2026-11-26）：在 2026-06-05 版的基础上按 2.0 升级后的源码重写——代码量与产物体积重新统计（产物为当日重新构建），
> 新增 §8「逻辑一份、视图两份：状态放在哪一层」与 §14「2.0 增量：同一份清单的五种落地」，§6、§7、§11 的示例换成 2.0 的代码，
> 并更正旧版两处与源码不符的说法（§5 Angular 的循环依赖、§12 启动时的 `/me`）。代码量为物理行（含注释空行），口径见 §4。
> 姊妹篇：后端对比见 [`backend-comparison.md`](backend-comparison.md)，全栈对比见 [`fullstack-comparison.md`](fullstack-comparison.md)；
> 打分评审见 [`frontend-review.md`](frontend-review.md)（1.x 时期）；单栈深读见各前端目录下的 `TECHNICAL_GUIDE.md`；升级清单见 [`05-upgrade-2.0.md`](05-upgrade-2.0.md) 第 2 节。

---

## 0. 这篇文章怎么读

本文的篇幅刻意做到不短于任何一份单栈技术手册，因为它要回答的是一个比「某个框架怎么用」更难的问题：

> **同一道题，五种母语，差异到底落在哪几个地方？**

如果你只想快速建立印象，读 §1～§3 就够了——§3 是全文的灵魂，把五个框架的「定位 + 一句话设计哲学 + 它在优化什么、又拿什么去换」摊开。
如果你要逐层对照源码，§5～§13 按「共享逻辑 → 响应式模型 → 状态 → 皮肤与状态归属 → 路由 → 视图语法 → 视图实战 → 数据层 → 依赖」的顺序，把每一层的五种写法并排放在一起。
§8 是 2.0 新增的主线：两套皮肤让「状态活多久」变成了每个框架都必须正面回答的问题。
§14 汇总 2.0 清单在五栈里的落地差异，§15 是「招牌坑」，§16 给出「该先读哪一个」的导航。

阅读时请始终记住一件事：**这五个前端的页面、路由、交互、视觉、DOM 结构、API 调用全都一样**，所以你看到的每一处差异，都纯粹是框架本身的取舍，而非需求不同。

---

## 1. 为什么这五个能放在一起比

和后端一样，五个前端实现的是**同一个产品**，共享同一套约束：

- 同一份 API 契约（`spec/api/openapi.yaml` 2.0.0，都打到 `:9080` 反代后的同一组后端，响应外壳 `{ success, data, message, errorCode }` 完全一致；2.0 新增 `/plaza/stats`、`/me/stats`）；
- 同一套**样式与 DOM**：两套皮肤「时笺」（`paper`）「琥珀」（`amber`）× 明暗，全部样式来自 `spec/styles`，每条规则按 `:root[data-skin=…]` 限定、两套同时加载；
  类名与 DOM 结构照 2.0 原型写，实现自己的样式只能用 `base.css` 刻度和语义令牌，`verify-design-tokens.sh` 逐家检查（1.x 的 Tailwind 与 `cy-*` 类已全部移除）；
- 同一组 **44 个 Playwright UI 冒烟用例 × 两套皮肤 = 88 条**（`verification/ui`），只依赖 `spec/ui/testids.md` 里的测试钩子与 X1–X8 交互约定；
- 同样的页面 / 路由（`/`、`/open`、`/capsules/:code`、`/create`、`/login`、`/register`、`/me/created|favorites|profile`、`/about`、404，五家已完全一致）；
- 同样的鉴权流程（access token 在内存、refresh token + user 持久化到 localStorage 并在首次渲染前恢复、并发 401 合并成一次 refresh）；
- 同一张 2.0 升级清单（`docs/05-upgrade-2.0.md` 第 2 节）：草稿按账号保存、AI 代笔可被手动编辑打断、启封轮询随视图取消、8 格输码跨皮肤保留……

于是五者之间的差异，纯粹来自**框架的响应式模型与生态选择**，而非需求差异。
全部 5 个前端均已在 PostgreSQL 与 SQLite 两套后端数据上通过 `verify-ui-smoke` **88/88**，并通过令牌检查与各自单测（复核修复后于 2026-11-25 重验）。

> 两个隐藏的强约束。其一沿用 1.x：视觉系统是共享的 CSS，**没有任何一个框架能用「样式更好写」来取巧**。
> 其二是 2.0 加码的：**DOM 结构本身也被原型钉死了**——`.almanac__cell + .almanac__cell`、`.badge + .badge`、`:nth-child` 这类选择器要求元素层级与原型逐层一致。
> 框架只要在 DOM 里多插一层（Angular 的组件宿主元素就会），样式就会错位（见 §14.1）。这把对比进一步聚焦在框架最核心的能力：**状态 → DOM 的映射方式**。

---

## 2. 技术栈速览

| 维度 | React | Vue 3 | Angular | Svelte 5 | SolidJS |
|---|---|---|---|---|---|
| 框架版本 | React 19 | Vue 3.5 | Angular 19 | Svelte 5 (Runes) | Solid 1.9 |
| 渲染模型 | 虚拟 DOM + diff | 虚拟 DOM + diff | 变更检测（zone.js）+ Signals | **编译期，无 VDOM** | **细粒度，无 VDOM** |
| 视图语法 | JSX | SFC `<template>` | 组件内联模板 | `.svelte` 模板 | JSX |
| 响应式原语 | `useState`/hooks | `ref`/`computed` | Signals(`signal`/`linkedSignal`) | Runes(`$state`/`$derived`) | Signals(`createSignal`) |
| 组件函数执行次数 | 每次渲染重跑 | `setup` 跑一次 | 类实例化一次 | 编译展开跑一次 | **只跑一次** |
| 全局状态 | Zustand 5 | Pinia 2 | NgRx Signal Store | `.svelte.ts` 单例 | 模块级 Signal/Store |
| 页面逻辑载体（§8） | 自定义 Hook | 组合式函数 + provide/inject | `@Injectable` Facade（DI） | 状态类 + context | primitive（`createXxx`） |
| 按皮肤挑视图（§8） | `pages/` 9 个入口组件 | `skinned()` 工厂 | 宿主页组件 `@if` | 路由页 `{#if}` | `<Skinned>` 组件 |
| 路由 | react-router 7 | vue-router 4 | @angular/router | svelte-routing 2 | @solidjs/router 0.16 |
| 路由懒加载 | 否 | 否 | **是（`loadComponent`，38 个 chunk）** | 否 | 否 |
| 构建 | Vite 6 | Vite 6 | Angular CLI(esbuild) | Vite 6 | Vite 6 |
| 运行时依赖数（不含 3 个 `@fontsource` 字体包） | 4 | 3 | 10 | **2** | **2** |
| 端口 | 7174 | 7173 | 7175 | 7176 | 7180 |

一句话画像（详细展开见 §3）：

- **React** — 参考实现，hooks + 单向数据流，生态最大、心智最“主流”。
- **Vue 3** — Proxy 响应式 + SFC，渐进、平衡，模板与逻辑分区清晰。
- **Angular** — 全家桶 + 依赖注入 + Signals，约定最强、运行时最重。
- **Svelte 5** — 编译期框架，Runes 让响应式像写普通变量，产物薄。
- **SolidJS** — 细粒度响应式，JSX 外形像 React、内核完全不同，产物最薄。

---

## 3. 技术栈定位与设计哲学

如果说 §2 的表格是「参数」，这一节就是「人格」。每个框架都在回答同一个问题——「状态变了，DOM 怎么跟着变？」——但它们的答案背后，是五种截然不同的世界观。

### 3.1 React —— 「UI 是状态的纯函数」

- **一句话设计哲学**：`UI = f(state)`。你只描述「某个状态对应的界面长什么样」，永不亲手碰 DOM；状态一变，整个组件函数重跑，React 用虚拟 DOM diff 算出最小补丁。
- **定位**：前端世界的「普通话」。生态最大、岗位最多、文章最全，是绝大多数人理解现代前端的默认坐标系，也因此被选作本项目的**参考实现**——其余四栈都对齐它的页面结构与逻辑层。
- **它在优化什么**：心智的**统一与可预测**。一切皆组件、一切皆函数、数据永远单向流动（父传子用 props，子影响父用回调）。没有双向绑定的隐式魔法，调试时「状态长这样 → 界面就该长这样」。
- **它拿什么去换**：**运行时开销**与**心智陷阱**。组件每次渲染都从头重跑，于是要靠 `useMemo / useCallback / React.memo` 手动止血；`useEffect` 的依赖数组、定时器里的闭包快照、StrictMode 下 effect 双触发，都是「函数每次重跑」这一设计的副作用。
- **本项目里的体现**：四个 Zustand store（auth / ui / plaza / feedback）+ 六个业务 Hook（`hooks/`）+ 两套皮肤视图（`skins/paper|amber`）+ `pages/` 里按皮肤挑视图的路由入口。Hook 状态跟着组件走，这让它在 2.0 的「切皮肤不丢状态」上要多绕一步（§8.2）。

### 3.2 Vue 3 —— 「响应式应该是自动的，结构应该是分区的」

- **一句话设计哲学**：用 Proxy 把数据「劫持」成响应式，谁读了它就自动订阅谁；模板、逻辑、样式各归各位，渐进可上手。
- **定位**：React 与 Angular 之间的**平衡点**。比 React 多了自动依赖追踪（不用写依赖数组）、比 Angular 轻得多（不背全家桶）。对从 HTML/jQuery 一路走来的开发者最友好。
- **它在优化什么**：**开发体验的平滑曲线**。SFC（单文件组件）把 `<template>` / `<script setup>` / `<style>` 收在一个文件里、各占一块，结构一眼可读；`ref` + 自动追踪让「改数据 = 更新界面」几乎无需仪式。
- **它拿什么去换**：**一点点隐式**。`.value` 要记得加、`reactive` 对象解构会丢响应性（要 `toRefs`）、DOM 更新是异步批量的（View Transition 里要等 `nextTick`，§7）。自动追踪很爽，但「为什么这里没更新」偶尔需要理解 Proxy 的脾气。
- **本项目里的体现**：Pinia setup store 与 Zustand 几乎一一对应；页面逻辑写成组合式函数（`composables/`），跨皮肤要共用的那一份用 `provide/inject` 交给两套视图；`router/skinned.ts` 一个工厂函数替代了 React 的 9 个入口组件。

### 3.3 Angular —— 「大型团队需要的是约定、结构与可治理性」

- **一句话设计哲学**：框架不是工具箱而是**平台**——路由、DI、表单、HTTP、状态、变更检测全部内建并强约定，让一百个人写出来的代码长得像一个人写的。
- **定位**：**企业级全家桶**。它不追求「最小」，追求「最可治理」：依赖注入解耦、TypeScript 优先、CLI 脚手架统一。是大团队、长生命周期项目的稳态选择。
- **它在优化什么**：**规模化与一致性**。`inject()` 让服务天然可替换、可测试；路由级懒加载是五栈里唯一开启的；NgRx Signal Store 用 `withState / withMethods / withHooks` 把状态拼装得高度声明式。
- **它拿什么去换**：**运行时重量**与**前期心智门槛**。10 个运行时依赖（`@angular/*` + ngrx + rxjs + zone.js）、五家里最大的产物（§13），以及 DI / 装饰器 / 变更检测这套需要先理解才能动手的概念。2.0 还多了一笔：组件宿主元素会破坏原型的 DOM 层级，得用属性选择器和 `display: contents` 绕开（§14.1）。
- **本项目里的体现**：2.0 里最能体现 DI 价值的一处——每个路由的宿主页在 `providers` 里提供本页的 Facade，两套皮肤视图 `inject()` 到同一个实例，Facade 的生命周期就是路由的生命周期（§8.4）。「切皮肤保留、离开页面清空」在其他栈要专门处理，在这里不需要额外判断。

### 3.4 Svelte 5 —— 「框架应该在编译期消失」

- **一句话设计哲学**：把响应式编译进代码。`$state` 写起来像普通变量，编译器在构建时就算清「哪个变量影响哪段 DOM」，运行时直接赋值更新，**没有虚拟 DOM**。
- **定位**：**编译期框架**的代表。它质疑「为什么要把一个 diff 引擎随包发给用户」，主张框架的活儿应该在打包时干完。
- **它在优化什么**：**写法的朴素**与**产物的轻盈**。Runes（`$state` / `$derived` / `$effect`）让响应式回归「赋值即更新」的直觉；只需 2 个运行时依赖（svelte + routing），状态管理是语言内置的。
- **它拿什么去换**：**编译期的隐式规则**与**生态成熟度**。`.svelte.ts` 单例必须带 `.ts` 后缀导入，否则会得到两个 store 实例；`svelte-routing` 的 `<Route>` 不能嵌套，2.0 又发现它不认 Svelte 5 的函数式组件、首帧 `navigate()` 只改地址栏（§14.5）。编译魔法省了运行时，但把一部分复杂度搬进了「你得知道编译器和路由库在背后做了什么」。
- **本项目里的体现**：页面状态写成 `.svelte.ts` 里的类（`$state` 字段 + 方法），路由页 `new` 一份放进 `createContext`；全局整秒节拍用 `createSubscriber` 做到「有人读才走表」（§6）；复用的小行为用 Svelte 5 的附件 `{@attach}`。

### 3.5 SolidJS —— 「响应式可以细到单个 DOM 节点」

- **一句话设计哲学**：组件函数**只跑一次**，建立一张「signal → DOM 节点」的订阅图；状态变了不重跑组件、不 diff，而是点对点直接命中那个要改的节点。
- **定位**：**细粒度响应式**的极致。它长着一张 React 的脸（JSX），骨子里却和 React 相反——React 是「状态变 → 重跑函数 → diff」，Solid 是「状态变 → 精确更新那一处」。是理解「细粒度响应式 vs 虚拟 DOM」最好的对照组。
- **它在优化什么**：**运行时性能**与**更新精度**。没有 VDOM、没有 diff、组件不重跑，所以产物最小（287 KB）；目录结构与 React 逐一对应（两者都是 43 个 `.tsx` + 19 个 `.ts`），是「同一份结构、两种内核」的最佳样本。
- **它拿什么去换**：**反直觉的心智**与**显式的接线**。props 不能解构、控制流要用 `<Show>` / `<For>` / `<Index>`、`createEffect` 会自动追踪同步读取的 signal、`style` 要写 kebab-case 带单位；2.0 又多了几条：JSX 类型的 prop 每读一次就新建一次节点、受控输入要手动把清洗后的值写回 DOM（§15）。
- **本项目里的体现**：页面状态是 `primitives/` 里的 `createXxx()`，在路由页创建、作为 props 交给视图——组件只跑一次，切皮肤只换视图，状态根本不会重建（§8.6）。

### 3.6 五句话速记

> - **React**：状态的纯函数——简单可预测，代价是重跑与手动止血。
> - **Vue**：自动响应 + 分区结构——平滑好上手，代价是一点点 Proxy 隐式。
> - **Angular**：可治理的平台——规模化一致，代价是重量与门槛。
> - **Svelte**：编译期消失的框架——产物薄，代价是编译期暗规则。
> - **Solid**：细到节点的响应式——运行最轻最快，代价是反直觉的接线。

---

## 4. 代码量对比

**统计口径**：仅计入各前端 `src/` 下 git 跟踪的实现源码（`.tsx / .vue / .svelte / .ts`，Svelte 的 `.svelte.ts` 计入 `.ts`），
排除单元测试（单列）、`index.html` 与 CSS（2.0 里各家自己的 CSS 只有 31–49 行胶水，全部样式来自 `spec/styles`）。
1.x 列取 2.0 主体提交 `0c60082` 时的版本，即 1.x 的最终状态（比本文 06-05 版多了之后的打磨，所以比旧表大一些）。

| 前端 | 文件数 | 1.x | **2.0** | 增量 | 单测行 | 单测数 |
|---|---:|---:|---:|---:|---:|---:|
| **Svelte** | 153（119 svelte + 34 ts） | 3 761 | **9 407** | +5 646 | 391 | 25 |
| **Vue 3** | 136（103 vue + 33 ts） | 3 697 | 9 433 | +5 736 | 288 | 17 |
| **React** | 62（43 tsx + 19 ts） | 3 934 | 9 897 | +5 963 | 215 | 11 |
| **SolidJS** | 62（43 tsx + 19 ts） | 3 949 | 10 259 | +6 310 | 275 | 20 |
| **Angular** | 148（全部 ts，模板内联） | 3 312 | **10 363** | **+7 051** | 246 | 16 |

### 分层看：两套视图占了六成

| 前端 | api + types | lib | 全局 store | 页面逻辑 | 共用部件 | 时笺视图 | 琥珀视图 | 路由入口 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| React | 474 | 364 | 460 | 1 080（hooks） | 853 | 3 038 | 3 273 | 157（pages） |
| Vue | 474 | 433 | 579 | 1 197（composables） | 728 | 2 840 | 2 954 | 137（router） |
| Angular | 445 | 460 | 521 | 1 204（pages 宿主 + Facade，core） | 1 201（shared） | 3 173 | 3 178 | 宿主页计入页面逻辑 |
| Svelte | 474 | 656 | 603 | 927（state） | 717 | 2 791 | 2 969 | 162（pages） |
| Solid | 479 | 440 | 514 | 1 061（primitives） | 939 | 3 136 | 3 322 | 217（pages） |

### 怎么读这两张表

1. **2.0 把每家都放大到约 2.5 倍，增量几乎全在视图层**。两套皮肤的视图合计 5.8k–6.5k 行，占总量六成；逻辑层（store + 页面逻辑）在五家里都是 1.5k–1.7k 行，相差无几。
   「逻辑一份、视图两份」的组织方式（§8）在数字上清清楚楚：要多写一套皮肤，代价是再写一遍视图，而不是再写一遍逻辑。
2. **Angular 从「最少」变成「最多」**。1.x 里它靠内联模板 + Signals 写得最紧凑（3 312 行），2.0 却最多（10 363 行），增量也最大（+7 051）。原因都是框架样板随文件数放大：
   两套皮肤拆出了 148 个文件，每个组件都要一段 `@Component({ selector, imports, host, template })` 元数据和一个 class；
   页面逻辑多了一层 Facade；为了贴合原型 DOM，还要写一批属性选择器组件和指令（`shared/` 1 201 行，五家最多）。
3. **Vue / Svelte 文件最多却不最长**。SFC 一个文件只能有一个组件，于是拆成 136 / 153 个小文件；但模板指令比 JSX 省字符，总行数最少。
4. **React 与 Solid 文件结构完全对应**（都是 62 个文件），Solid 多出约 360 行，主要花在显式的接线上：keyed `<Show>`、`children()` 解析、受控输入回写 DOM、`classList` 重播动画（§14、§15）。

### 一个值得玩味的对照

```
2.0 总实现行：Svelte 9407  < Vue 9433   < React 9897  < Solid 10259 < Angular 10363
2.0 JS 产物：  Solid 287KB < Svelte 321KB < Vue 341KB < React 507KB < Angular 631KB
```

1.x 时这两条排序几乎完全相反（写得最少的 Angular 跑起来最重，写得最多的 Solid 跑起来最轻），2.0 不再如此：
源码行数收敛到 ±5% 的区间里，产物却仍相差 2.2 倍。原因是 DOM 结构已被原型钉死，视图层写什么几乎没有选择余地，
「框架帮你省多少字」的差异被大量相同的标记稀释了；运行时体积则完全由框架自身决定，不受需求影响。

**抽象的成本不会消失，只会换地方出现**这条结论仍然成立，只是在 2.0 里换了一种表现：Angular 的抽象在 1.x 里藏在运行时，在 2.0 里连源码也一起变重了（这一点和后端 ORM 的结论同源，见 [backend-comparison](backend-comparison.md) §6）。

---

## 5. 共享逻辑层：契约驱动解耦的实证

把 `api/`（fetch 封装 + 自动 refresh）、`types/`（契约类型）和 `lib/` 里四个纯函数文件（`fmt` 时间说法、`avatars` 头像、`palette` 专属色、`redirect` 登录回跳）单独拿出来比：

| 文件 | React | Vue | Svelte | Solid | Angular |
|---|---:|---:|---:|---:|---:|
| `api/client.ts` | 270 | 270（逐字相同） | 270（逐字相同） | 275 | 241（`ApiService` 类） |
| `types/index.ts` | 204 | 204（逐字相同） | 204（逐字相同） | 204（逐字相同） | 204（逐字相同） |
| `lib/` 四个纯函数文件 | 237 | 237（逐字相同） | 237（逐字相同） | 244 | 238 |
| **合计** | **711** | **711** | **711** | **723** | **683** |

React、Vue、Svelte 三家的这 711 行**逐字相同**；契约类型 `types/index.ts` 在五家里（包括 Angular）全部逐字相同。
它不依赖任何框架，可以原样搬运——这正是契约驱动多栈项目想证明的事：**业务逻辑与框架是可以彻底解耦的**，框架只负责「把状态渲染成 DOM」。
2.0 里四个页面的业务逻辑（Hook / composable / Facade / 状态类 / primitive）也高度同构，只是因为要接各自的响应式原语，没法逐字复用。

两个偏离点都有原因：

- **Solid 的 `client.ts` 多 5 行**：refresh 单飞按 refresh token 区分（`refreshing = { token, request }`），刷新回来时若当前令牌已经变了（登出或换账号）就丢弃结果、也不触发 `onAuthLost`。这是 Solid 复核时补的会话约束，其他三家还是「一个模块级 Promise」。
- **Angular 是一个可注入的类**：`@Injectable({ providedIn: 'root' }) class ApiService`，方法即 `login()` / `plaza()`……，少掉了导出函数的那层包装，所以短 29 行。

### 一个值得展开的细节：循环依赖怎么破

`api/client.ts` 要读 access token，但 token 在 auth store 里；而 auth store 又要 import `api` 来发登录/refresh 请求——天然的循环依赖。五栈用的是**同一招**：**client 只留回调，由 auth store 注册进去**。

```ts
// api/client.ts —— 不 import 任何 store，只留可被注入的回调
let getAccessToken: () => string | null = () => null;
export function configureApi(opts: { getAccessToken: () => string | null; /* getRefreshToken / onTokensRefreshed / onAuthLost */ }) {
  getAccessToken = opts.getAccessToken;
}

// stores/auth.* —— 模块加载时注册一次，把 store 的 getter 交给 client
configureApi({ getAccessToken: () => /* 各栈读 token 的方式 */ });
```

**Angular 也是这一招，只是换了 DI 的外衣**（本文 06-05 版说 Angular「用 `inject(AuthStore)` 拿状态、不需要这一招」，与源码不符，1.x 时就已经是下面的写法）：
`AuthStore` 在 `withMethods` 里 `inject(ApiService)` 发请求，再在 `withHooks.onInit` 里调 `api.configure({ getAccessToken: () => store.accessToken(), … })` 把回调交回去。
如果反过来让 `ApiService` 也 `inject(AuthStore)`，两个可注入对象互相依赖，注入器在运行时会直接报循环依赖错误。
**DI 解决的是「谁来创建、谁来持有」，解决不了「两个对象互相需要」**——这一层环，五家都得靠回调手动断开。

---

## 6. 响应式模型：最根本的分野

这是五个框架最深层的差异，也是其余一切（为什么 props 不能解构、为什么读值要加 `.value` 或 `()`）的根因。

| 框架 | 组件函数执行 | 更新机制 | 依赖追踪 |
|---|---|---|---|
| **React** | **每次渲染重跑** | 状态变 → 重跑组件 → 产出新 VDOM → diff → 打补丁 | 手写依赖数组 |
| **Vue 3** | `setup` 跑一次 | Proxy 拦截读写 → 标记脏 → 异步批量重渲染受影响组件 → VDOM diff | 自动（Proxy） |
| **Angular** | 类实例化一次 | Signal 变 / zone 捕获事件 → 标记组件 → 变更检测 → 更新绑定 | 自动（Signal）+ zone |
| **Svelte 5** | 编译期展开，跑一次 | 编译器把 `$state` 写成赋值即更新，直接改 DOM，无 VDOM | 编译期分析 + Runes |
| **SolidJS** | **只跑一次** | signal 变 → 直接定位到订阅该 signal 的 DOM 节点去改，无 VDOM、无 diff | 自动（运行时收集） |

可以分成三大阵营：

- **虚拟 DOM / 变更检测阵营（React / Vue / Angular）**：状态变化触发「重渲染 → 计算差异 → 打补丁」。React 最纯粹（整组件重跑），Vue/Angular 用响应式系统缩小重渲染范围。
- **编译期阵营（Svelte）**：没有运行时 VDOM，编译器在构建时就把「哪个变量影响哪段 DOM」算好，运行时直接赋值更新。
- **细粒度阵营（Solid）**：组件函数只跑一次，建立一张「signal → DOM 位置」的订阅图，更新时点对点命中，连 diff 都不需要。

### 同一个整秒节拍，五种「有人订阅才走表」

2.0 的首页、详情、开启页上可能同时有十几个倒计时。五家都写了一个**全局整秒节拍**：所有倒计时共用一个定时器、对齐到整秒（`1000 - Date.now() % 1000 + 4` 毫秒后触发），
有人用时才启动，最后一个使用者离开就停表。算法逐字相同，差别只在「怎么知道有人在用」——这恰好是五种响应式系统各自的订阅协议：

```ts
// React —— useSyncExternalStore：React 订阅外部数据源的官方协议
const subs = new Set<() => void>();
function subscribe(fn: () => void) { subs.add(fn); if (subs.size === 1) loop(); return () => { subs.delete(fn); if (!subs.size) clearTimeout(timer); }; }
export function useNow() { return useSyncExternalStore(subscribe, () => now); }

// Vue —— 模块级 ref + 使用计数，调用方的作用域销毁时减一
export function useNow() {
  if (++users === 1) loop();
  onScopeDispose(() => { if (--users === 0) clearTimeout(timer); });
  return readonly(now);
}

// Angular —— 根级服务持有 signal，调用方的 DestroyRef 负责减一
use(destroyRef: DestroyRef): Signal<number> {
  if (++this.users === 1) this.loop();
  destroyRef.onDestroy(() => { if (--this.users === 0) clearTimeout(this.timer); });
  return this.tick.asReadonly();
}
export function injectNow() { return inject(Clock).use(inject(DestroyRef)); }

// Svelte —— createSubscriber：有 effect 读 clock.now 时才执行启动函数，读者全走后执行清理
class Clock {
  #subscribe = createSubscriber((update) => { /* loop 里 this.#now = Date.now(); update(); */ return () => clearTimeout(timer); });
  get now() { this.#subscribe(); return this.#now; }
}

// Solid —— 模块级 signal + 使用计数，靠当前 owner 的 onCleanup 减一
export function useNow() {
  if (!getOwner()) return now;
  if (subs++ === 0) loop();
  onCleanup(() => { if (--subs === 0) clearTimeout(timer); });
  return now;
}
```

**一眼能看出的分组**：React 和 Svelte 是「**读的时候订阅**」——React 由 `useSyncExternalStore` 在渲染时登记订阅者，Svelte 的 `createSubscriber` 在 getter 被 effect 读到时登记，
调用方完全不用管生命周期，读 `clock.now` 就够了；Vue、Angular、Solid 是「**调用的时候计数**」——`useNow()` / `injectNow()` 本身就是一次登记，靠调用方所在的作用域（Vue 的 effect scope、Angular 的注入上下文、Solid 的 owner）在销毁时减一。
所以 Angular 的 `injectNow()` 只能在字段初始化或构造函数里调用，Solid 的版本要先 `getOwner()` 判断有没有归属。

1.x 版这里用的例子是「卡片每秒刷新倒计时」：React 要造一个无意义的 tick 逼组件重跑，其余四家直接改响应式值。2.0 把节拍提到全局后，React 也变成了「读一个外部值」，差异从「怎么触发重渲染」转移到了「怎么登记订阅」。

> 心智迁移最大的坑都来自这张表：React 老手到 Solid 会以为组件会重跑（不会）；
> Vue 的 `ref.value`、Solid 的 `signal()`、Angular 模板里的 `signal()` 调用，本质都是「读操作要显式，才能被追踪」。

---

## 7. 状态管理：同一个 store 的五种写法

状态层是框架个性最浓的地方。先看**功能完全相同**的界面 store（`stores/ui`，五家 112–118 行）：皮肤与明暗两个维度，写在 `<html data-skin data-theme>` 上并持久化，切换时用 View Transition 包一层。
`save()` / `syncMeta()` / `transition()` 这些辅助函数五份几乎逐字相同，差异只在「响应式状态怎么声明、怎么写回」：

```ts
// React / Zustand —— create() 工厂 + set，组件用 selector 订阅
export const useUi = create<UiState>()((set, get) => ({
  skin: root().dataset.skin === "paper" ? "paper" : "amber",
  setSkin: (skin) => transition(() => { root().dataset.skin = skin; save(SKIN_KEY, skin); set({ skin }); }, "is-skinning"),
}));
// 组件：const skin = useUi((s) => s.skin);

// Vue / Pinia —— defineStore + ref，.value 读写
export const useUiStore = defineStore("ui", () => {
  const skin = ref<Skin>(root().dataset.skin === "paper" ? "paper" : "amber");
  function setSkin(next: Skin) { return transition(() => { /* … */ skin.value = next; }, "is-skinning"); }
  return { skin, theme, setSkin, toggleTheme };
});

// Angular / NgRx Signal Store —— withState + withMethods + patchState，组件读 ui.skin()
export const UiStore = signalStore({ providedIn: 'root' },
  withState({ skin: (root().dataset['skin'] === 'paper' ? 'paper' : 'amber') as Skin, /* theme */ }),
  withMethods((store) => ({ setSkin(next: Skin) { return transition(() => { /* … */ patchState(store, { skin: next }); }, 'is-skinning'); } })),
);

// Svelte 5 / Runes —— class 字段上写 $state，导出单例，读写像普通属性
class UiStore {
  skin = $state<Skin>(root().dataset.skin === "paper" ? "paper" : "amber");
  setSkin(next: Skin) { return transition(() => { /* … */ this.skin = next; }, "is-skinning"); }
}
export const ui = new UiStore();

// SolidJS / 模块级 Signal —— 顶层 createSignal + 导出 getter + 动作函数，读 skin()
const [skin, setSkinSignal] = createSignal<Skin>(root().dataset.skin === "paper" ? "paper" : "amber");
export function setSkin(next: Skin) { return transition(() => { /* … */ setSkinSignal(next); }, "is-skinning"); }
```

### View Transition：「新画面」什么时候算画好

`document.startViewTransition(cb)` 会先拍下旧画面，执行 `cb`，等 `cb` 返回的 Promise 完成后再拍新画面、做交叉淡入。
如果拍新画面时框架还没把 DOM 改完，用户看到的就是「旧皮肤淡入旧皮肤」。于是同一个 `transition()`，五家在回调里做的事各不相同——这是五种渲染时机最直观的一次并排：

| 框架 | 回调里改完状态之后 | 为什么 |
|---|---|---|
| React | 什么都不做 | Zustand 经 `useSyncExternalStore` 触发的是同步优先级更新，React 在当前任务的微任务里提交，早于浏览器拍新画面（冒烟 X5 实测通过） |
| Vue | `return nextTick()` | DOM 更新是异步批量的，要等这一轮刷新完成 |
| Angular | `appRef.tick()` | 手动跑一遍变更检测，回调返回前 DOM 已更新 |
| Svelte | `await tick()` | 等编译器生成的更新落地 |
| Solid | 什么都不做 | 信号写入同步落到 DOM，回调返回时新画面已就绪 |

> 同一个需求，Vue / Angular / Svelte 需要显式「冲刷」，Solid 天生同步，React 则依赖调度优先级。
> 一个细节：Angular / Svelte / Solid 的 `setSkin` 在 `finally` 里多了一行判断——转场中途又切了一次皮肤时，不删掉新写入的 `data-skin-dir`；React 参考与 Vue 没有这行。

### 鉴权 store：同一套 hydrate / setTokens 的五种风格

鉴权 store（access token 在内存、refresh + user 持久化、`configureApi` 注入回调）才是试金石。五栈的 `hydrate()` 逻辑相同（读 localStorage → 写状态 → 标记 `hydrated`），区别只在「状态怎么声明、怎么写回」：

- **React**：`create((set, get) => ({...}))`，`set` 浅合并触发订阅，组件用 selector `useAuth((s) => s.user)` 细订阅；`main.tsx` 在 `createRoot` 之前调 `useAuth.getState().hydrate()`。
- **Vue / Pinia**：组合式 `defineStore`，`user / accessToken / refreshToken / hydrated` 各是一个 `ref`；`main.ts` 装好 Pinia 后、装路由之前恢复。
- **Angular / NgRx**：`signalStore(withState<AuthState>(…), withMethods((store) => { const api = inject(ApiService); … }), withHooks({ onInit() { api.configure(…) } }))`；`provideAppInitializer` 保证第一次导航前已恢复。
- **Svelte**：`class AuthStore { user = $state(...); … }`，导出 `new AuthStore()`；**必须带 `.ts` 后缀 import**，否则两个实例。
- **Solid**：模块级 `createStore` 持有对象，导出只读的 `auth` + 一组 `setTokens` / `logout` 动作函数。

2.0 又给鉴权 store 加了一条要求：**`/me` 单飞且绑定会话**。启动时的登录态校验、守卫、资料刷新可能同时要 `/me`，Svelte 和 Solid 让 `refreshMe()` 共用进行中的请求，
并记下发起时的会话，登出或换账号后旧响应不再写入用户信息；React / Vue / Angular 的 `refreshMe()` 仍是直接请求（见 §12）。

### 全局 store 的规模

| 前端 | stores 总行数 | 个数 | 风格特征 |
|---|---:|---:|---|
| React (Zustand) | **460** | 4 | `create` + `set/get` + selector；表单值另放在 `hooks/useAccount` 里的 `useForms` store |
| Solid | 514 | 4 | `createSignal` / `createStore` + 显式动作函数 + 闭包序列号 |
| Angular (NgRx) | 521 | 5 | `withState/withMethods/withHooks` 声明式拼装，多一个 draft store |
| Vue (Pinia) | 579 | 6 | 组合式 `defineStore`；草稿、表单各有独立 store |
| Svelte | **603** | 7 | Runes class 单例；连整秒节拍（clock）与 health 都做成了 store |

1.x 时 Svelte 的 store 最少、React 最多；2.0 正好倒过来。原因不在写法，而在**放了什么**：Svelte / Vue 把草稿、表单、节拍这类「跨皮肤要活下来」的状态放进全局 store，
React 把节拍放在 Hook、把表单放在 Hook 文件里，Solid 和 Angular 则把大部分页面状态放在路由页（§8）。比 store 行数，其实是在比「状态归属的设计」。

### 并发请求的「序列号」守卫：跨栈同构的一招

广场快速切换 sort/filter/q 会连发多个请求，响应顺序不保证。五栈用**完全相同的思路**：一个序列号变量，只有「最新发起」的请求才能写回结果。2.0 的广场 store 至少有 `listSeq` 和 `countSeq` 两个（Solid 还有总览与精选，共 4 个）。放在哪里，泄露了各栈的风格：

```ts
// React / Solid：模块级 let，刻意「不」放进响应式状态
let listSeq = 0;
async function fetchList() { const my = ++listSeq; /* … */ if (my !== listSeq) return; }

// Vue：defineStore 的 setup 闭包里；Angular：withMethods 的闭包里
// Svelte：class 的私有字段 #listSeq
```

> 序列号是一个只在异步回调里比较、从不渲染的值。**把不该是响应式的东西放进响应式容器，是一种性能错误**——在细粒度框架里尤其如此，它会凭空多出一组订阅。五家都把它放在响应式系统之外。

搜索防抖也是一个对照点：React 参考把正在输入的 `qInput` 放在 `usePlazaHome` 的局部 `useState`、在视图里 `setTimeout`；Vue / Svelte / Solid 把输入值和 300ms 计时器都放进广场 store（`typeQ()`）；
Angular 用 `rxMethod` + `switchMap(timer(300))`，可取消的防抖由 RxJS 表达。放进 store 的好处是输入后不到 300ms 就切皮肤也不丢字（升级指南第 2 节第 7 条）。

---

## 8. 逻辑一份、视图两份：状态放在哪一层（2.0 新增）

2.0 的两套皮肤不是换颜色，而是两套**结构不同**的视图（时笺是信封、邮戳、标尺；琥珀是星空、胶囊插画、星轨时钟）。
五家都按「逻辑一份、视图按皮肤分」组织：业务逻辑写一份，两套视图各写一份，路由入口按当前皮肤挑一个渲染。随之而来的是一对互相拉扯的要求：

- **切皮肤不能丢状态**（X5）：视图整个换掉，但填了一半的表单、已输的 4 位胶囊码、正在进行的封存请求和成功回执都得留下；
- **离开页面要清空**：从登录页走开再回来，表单应该是空的；换了账号，上一个人的草稿不能出现。

两条合起来就是一个问题：**页面状态的生命周期该绑在谁身上？** 绑在视图上，切皮肤就丢；绑在全局 store 上，离开页面不会清。答案只能是「路由」——五个框架把状态挂到路由上的方式各不相同。

### 8.1 总表

| 框架 | 按皮肤挑视图 | 页面状态的归属 | 视图怎么拿到它 | 离开页面怎么清空 |
|---|---|---|---|---|
| React | `pages/XxxPage` 读 `useUi().skin` 二选一 | 创建页、输码：Hook 在路由入口调用；表单值：全局 `useForms` store；其余页面：Hook 在视图里调用 | props（`f={f}`）或 `CodeOpenContext` | 路由入口卸载即丢；表单要在卸载时判断 `location.pathname` 已变才清 |
| Vue | `skinned(name, { paper, amber }, { setup })` 工厂 | 创建页、输码：路由组件 `setup` 里 `provide`；表单、草稿：Pinia store | `inject` | 路由组件卸载即丢；表单靠 `onBeforeRouteLeave` / `onBeforeRouteUpdate` 清 |
| Angular | 宿主页模板 `@if (ui.skin() === 'paper')` | 每页一个 Facade，宿主页 `providers: [XxxFacade]` | `inject(XxxFacade)` | 宿主页销毁 → Facade 销毁，无需判断 |
| Svelte | 路由页 `{#if ui.skin === "paper"}` | 每页一个状态类，路由页 `createContext` 放入 | context 的 getter | 路由页销毁 → 状态丢弃，无需判断 |
| Solid | `<Skinned paper={…} amber={…} />` | 每页一个 primitive，路由页 `createXxx()` | props | 路由页 owner 销毁 → 一并清理，无需判断 |

### 8.2 React：Hook 跟着组件走，于是要把状态「提」出去

```tsx
// pages/CreatePage.tsx —— Hook 在路由入口调用，结果作为 prop 交给两套视图
function CreateForm() {
  const skin = useUi((s) => s.skin);
  const f = useCreateCapsule();
  return skin === "paper" ? <PaperCreatePage f={f} /> : <AmberCreatePage f={f} />;
}
// 外层：<CreateForm key={user.id} />，换账号整份重建
```

Hook 的状态属于调用它的组件。如果 `useCreateCapsule()` 在视图里调用，切皮肤时视图卸载，提交锁和回执就跟着没了。所以创建页和输码（`useRouteCodeOpen` + `CodeOpenContext.Provider`）都把 Hook 提到了路由入口。
登录 / 注册 / 资料页走的是另一条路：Hook 留在视图里，但**表单值放进全局 `useForms` store**，再用 `useClearOnLeave` 在卸载时判断「地址栏已经不是这一页」才清空——
因为切皮肤也会卸载视图，只有「卸载时路由变了」才算真的离开。两种做法并存，是 React 在这个问题上没有现成生命周期可借的写照。

### 8.3 Vue：一个工厂函数 + provide/inject

```ts
// router/index.ts
{ path: "/create",
  component: skinned("CreatePage", { paper: PaperCreatePage, amber: AmberCreatePage }, { needsUser: true, setup: provideCreateForm }) }

// router/skinned.ts —— 生成一个路由组件：setup 里先 provide，渲染函数按皮肤挑视图
setup() { opts.setup?.(); return () => (opts.needsUser && !auth.user ? null : h(views[ui.skin])); }

// composables/useCreateCapsule.ts
export function provideCreateForm() { provide(createFormKey, createForm()); }
export function useCreateForm() { return inject(createFormKey)!; }
```

React 需要 9 个入口组件，Vue 用一个 `skinned()` 工厂就生成了全部路由组件。表单值与草稿放在 Pinia 的 `forms` / `draft` store，离开时用路由守卫钩子清空：
`onBeforeRouteLeave` 判断「真的离开」比卸载时看地址栏更贴 Vue 的路子；但 `/me/created ↔ /me/profile` 是同一条路由的参数变化，不触发 leave，资料表单还要配 `onBeforeRouteUpdate`。

### 8.4 Angular：Facade 的生命周期就是路由的生命周期

```ts
@Component({
  selector: 'app-create-page',
  imports: [PaperCreateComponent, AmberCreateComponent],
  providers: [CreateFacade],                       // ← 本页逻辑由宿主页提供
  host: CONTENTS,                                  // ← 宿主元素不参与布局（§14.1）
  template: `@if (auth.user()) { @if (ui.skin() === 'paper') { <app-paper-create /> } @else { <app-amber-create /> } }`,
})
export class CreatePage { protected readonly ui = inject(UiStore); protected readonly auth = inject(AuthStore); }
// 两套视图里：protected readonly f = inject(CreateFacade);
```

元素级注入器正好就是要找的那个作用域：`providers` 里的服务随宿主组件创建、随它销毁；子组件 `inject()` 时沿 DOM 树向上找，两套视图拿到同一个实例。
切皮肤时宿主不动，Facade 还在；离开页面时宿主销毁，Facade 随之销毁，表单自然清空。登录、注册、资料、详情、开启……每个页面都是同一个模式，**完全不需要「判断是不是真的离开」的代码**。
这是全文里 DI 价值兑现得最干脆的一处。

### 8.5 Svelte：状态类 + context

```svelte
<!-- pages/CreatePage.svelte -->
<script lang="ts">
  import { ui } from "@/stores/ui.svelte.ts";
  import { provideCreateForm } from "@/state/create-form.svelte.ts";
  provideCreateForm();
</script>
{#if ui.skin === "paper"}<PaperCreatePage />{:else}<AmberCreatePage />{/if}
```

```ts
// state/create-form.svelte.ts
class CreateForm { title = $state(""); /* 字段、校验、AI 推荐与代笔、提交锁与回执 */ }
const [get, set] = createContext<CreateForm>();
export const provideCreateForm = () => set(new CreateForm());
export const useCreateForm = get;
```

思路与 Angular 相同（状态挂在路由页上，子视图从上下文取），工具换成了 Svelte 5 的 `createContext`（返回一对类型安全的 get/set）和 `$state` 字段的类。
写入时顺手清错误这类逻辑写成类的 getter / setter，视图里直接 `bind:value={f.title}`。换账号重建靠外层 `<AuthGate>` 的 `{#key authStore.user.id}`。

### 8.6 Solid：组件只跑一次，状态天然不重建

```tsx
export function CreatePage() {
  return <Show when={auth.user?.id} keyed>{(id) => <CreateForm owner={id} />}</Show>;   // 换账号整份重建
}
function CreateForm(_props: { owner: string }) {
  const f = createCapsuleForm();
  return <Skinned paper={<PaperCreatePage f={f} />} amber={<AmberCreatePage f={f} />} />;
}
// pages/Skinned.tsx
export function Skinned(props: { paper: JSX.Element; amber: JSX.Element }) {
  return <Show when={skin() === "paper"} fallback={props.amber}>{props.paper}</Show>;
}
```

外形和 React 的 `CreateForm` 几乎一样，语义却不同：React 的 `CreateForm` 每次皮肤变化都会重跑（Hook 状态靠 React 按调用顺序保留），
Solid 的 `CreateForm` 只运行一次，`createCapsuleForm()` 只执行一次，皮肤变化只让 `<Skinned>` 里那个 `<Show>` 换掉分支。所以 Solid 把登录、注册、资料、密码、输码、创建的状态全部建在路由页上，离开路由时随 owner 一起销毁。
唯一要小心的是「我的」三个页签共用一个路由组件：每个页签的状态建在一个 `createMemo` 里，建状态时的读取要用 `untrack` 圈住，否则 `refreshMe` 改了 `auth.user` 会把正在编辑的资料表单整份重建。

### 8.7 小结：谁替你管生命周期

- **Angular、Svelte、Solid** 有一个天然的「路由级作用域」（元素注入器 / context / owner），状态挂上去就同时满足「切皮肤保留、离开清空」两条要求，不需要额外判断；
- **Vue** 有 provide/inject 可用，但表单与草稿放在了 Pinia store，所以离开时要用路由钩子清一次；
- **React** 的 Hook 状态只属于组件，没有组件之外的作用域可挂，只能「提到路由入口」或「放进全局 store + 卸载时看地址栏」。

这和 §5 的结论是一回事：**框架提供的作用域越多，你需要手写的生命周期判断就越少**；反过来，作用域越少的框架越透明，代价是这些判断要你自己写。

---

## 9. 路由对比

| 前端 | 路由库 | 布局方式 | 守卫方式 | 懒加载 |
|---|---|---|---|---|
| React | react-router 7 | `createBrowserRouter` + `Layout` 里的 `<Outlet>` | `<AuthGate>` 组件；登录页 `useGuestRedirect` | 否 |
| Vue 3 | vue-router 4 | `App.vue` 里的 `<RouterView>` | 全局 `beforeEach` + `meta.requiresAuth / guestOnly` | 否 |
| Angular | @angular/router | `AppComponent` 里的 `<router-outlet>` | 函数式 `CanActivateFn` 返回 `UrlTree` | **是** |
| Svelte | svelte-routing 2 | **平铺 `<Route>`**（不可嵌套），`App.svelte` 统一套布局 | `<AuthGate>` / `<GuestOnly>` 组件包住路由内容 | 否 |
| SolidJS | @solidjs/router 0.16 | `Router` 的 `root` 是总布局 | `<AuthGate>`：双层 `<Show>` 声明式守卫 | 否 |

### 守卫：两种形态，两种策略

守卫的要求一致：**已登录放行；未登录跳 `/login?redirect=<当前路径>`；只剩 refresh token（整页刷新后 access token 丢了）时不能误判为未登录**。
表达方式分成「守卫是组件」（React / Svelte / Solid）和「守卫是函数」（Vue / Angular）两派；而处理「只剩 refresh token」时，又分成两种策略：

```tsx
// 乐观放行（React / Solid）：有 refresh token 就先进页面，接下来的接口调用会自动 refresh
export function AuthGate({ children }: { children: ReactNode }) {
  if (!hydrated) return null;
  if (user || refreshToken) return <>{children}</>;
  return <Navigate to={loginPath(location.pathname + location.search)} replace />;
}
```

```ts
// 先续期再判断（Vue / Angular / Svelte）：只剩 refresh token 时先 await refreshMe()，拿到 user 再决定
export const authGuard: CanActivateFn = async (_route, state) => {
  const auth = inject(AuthStore);
  if (!auth.user() && auth.refreshToken()) await auth.refreshMe();
  return auth.user() ? true : inject(Router).parseUrl(loginPath(state.url));
};
```

两种策略各有道理：乐观放行不阻塞首屏，但页面要能处理「user 暂时为空」（React 的创建页 `if (!user) return null`）；先续期再判断让页面拿到的永远是完整的登录态，代价是首次进入受保护页要多等一个 `/me`。
Svelte 的 `<AuthGate>` 虽是组件，走的却是第二种：`refreshMe()` 结束前不渲染内容。

### 差异点

- **Angular 唯一做路由级懒加载**（`loadComponent: () => import(…).then(m => m.XxxPage)`），产物被切成 38 个 chunk，首屏只加载约 351 KB 的 JS（§13）。
- **svelte-routing 的 `<Route>` 不能嵌套**（必须平铺，否则 `effect_update_depth_exceeded`），2.0 又发现 `<Route component={…}>` 不能传 Svelte 5 组件（库把非 class 当懒加载函数调用），改用插槽写法 `<Route path="…" let:params>…</Route>`。
- **「我的」三个页签**：React / Svelte / Solid 用 `/me/:tab` 在组件里兜底；Vue 用正则参数 `/me/:tab(created|favorites|profile)`；Angular 用 `meTabGuard` 只认三个页签。
- **查询串编码**（X7 要求 `redirect=%2Fcreate` 原样保留）：Vue Router 默认会把守卫返回的字符串重新编码成 `redirect=/create`，Vue 自定义了 `stringifyQuery`；Angular 用 `router.parseUrl()` 生成 `UrlTree`，序列化时保持 `%2F`。
- **路由已统一**：1.x 里 Svelte 用 `/capsules/:code`、其余四家用 `/c/:code`，冒烟脚本不得不写实现感知的特判；2.0 五家统一为 `/capsules/:code`，特判已删除。

---

## 10. 视图语法与组件模式

**控制流的五种写法**（渲染一个列表 + 空态）：

| 框架 | 列表 | 条件 |
|---|---|---|
| React | `items.map(c => <Card key={c.id} .../>)` | `cond && <X/>` / 三元 |
| Vue | `<Card v-for="c in items" :key="c.id"/>` | `v-if` / `v-else` |
| Angular | `@for (c of items(); track c.id)` | `@if (cond)` |
| Svelte | `{#each items as c (c.id)}…{/each}` | `{#if}…{:else}` |
| Solid | `<For each={items}>{c => <Card/>}</For>` | `<Show when={}>` |

两类阵营：**JSX 派（React / Solid）** 把控制流当普通 JS 表达式（`map` / `&&`），代价是啰嗦；
**模板派（Vue / Angular / Svelte）** 用指令（`v-for` / `@for` / `{#each}`），更省字符、更声明式。
React/Vue/Svelte 列表项给稳定 `key`，Angular 用 `track`，Solid 的 `<For>` 按引用 keyed、定长按位场景（8 格胶囊码）则用 `<Index>`。

**Props / 插槽**（以表单字段尾部的小部件为例，如昵称输入框右侧的「可用 / 已被占用」提示）：

| 框架 | 写法 |
|---|---|
| React | `trail` prop 传 ReactNode |
| Vue | `#trail` 具名插槽 |
| Angular | 内容投影 `<ng-content select="[appTrail]">` + `contentChild(TrailDirective)` |
| Svelte | `trail` 片段（`{#snippet trail()}…{/snippet}`，Svelte 5 取代 slot 的原语） |
| Solid | `trail` prop 传 JSX，但要用 `children(() => p.trail)` 解析一次再用（否则每读一次就新建一份节点，§15） |

### 表单：受控 vs 双向绑定

- **React / Solid**：受控组件，`value={x}` + `onChange/onInput` 手动写回——单向数据流的体现。Solid 只在信号值变化时才写 `input.value`，输码框里被丢弃的非法字符要手动从 DOM 清掉。
- **Vue**：`v-model`、`defineModel()`，以及「写入时顺手清错误」的可写 `computed`。
- **Angular**：组件用 `model()` 支持 `[(value)]`；需要写入时顺手清错误的字段改成显式的 `[value]` + `(valueChange)`。
- **Svelte**：`bind:value`，可以绑到类的 getter / setter，也可以用函数绑定 `bind:value={() => plaza.qInput, (v) => plaza.typeQ(v)}` 把输入直接接到 store 的动作。

提交时五者都阻止整页 POST，调同一个 `api.*`，成功后跳到 `redirect` 或默认页，失败把 `ApiError.details` 映射到字段——这部分逻辑因为共享 `api/client.ts` 而高度一致。

---

## 11. 视图层实战：同一个收藏按钮的五种写法

前面都是分层概述，这一节把显微镜对准一个**真实组件**——`FavButton`（五家 98–124 行），看五栈如何写同一段交互。
它的业务逻辑五家几乎相同：本地维护 `on / count` 两个状态和一组动画状态；匿名点击先弹确认框、确认后带 `?redirect=` 去登录；
已登录则乐观更新、调 `api.favorite/unfavorite`、成功后 `patchFavorited` 同步广场 store，失败回滚并提示。2.0 起任何胶囊都能收藏，按钮在两套皮肤里是同一份标记（`.fav`），只写一份。

### 接缝一：外部数据驱动的本地状态

`on / count` 由 props 传入，但点击后要本地乐观更新，外部数据变了（列表刷新、另一处收藏）又要跟上。这是「派生，但可写」的状态，五家的写法分成了新旧两代：

```tsx
// React —— useState + useEffect，依赖数组列出要监听的 props
const [on, setOn] = useState(capsule.favoritedByMe);
useEffect(() => { setOn(capsule.favoritedByMe); setCount(capsule.favoriteCount); },
          [capsule.id, capsule.favoritedByMe, capsule.favoriteCount]);
```
```ts
// Vue —— ref + watch，显式 getter 列依赖
const on = ref(props.capsule.favoritedByMe);
watch(() => [props.capsule.id, props.capsule.favoritedByMe, props.capsule.favoriteCount] as const,
      ([, f, n]) => { on.value = f; count.value = n; });
```
```tsx
// Solid —— createSignal + createEffect(on(...))，defer 跳过首次
const [on_, setOn] = createSignal(props.capsule.favoritedByMe);
createEffect(on(() => [props.capsule.id, props.capsule.favoritedByMe, props.capsule.favoriteCount] as const,
                ([, fav, n]) => { setOn(fav); setCount(n); }, { defer: true }));
```
```ts
// Angular —— linkedSignal：源变了就重置，本地也能 set
protected readonly on = linkedSignal(() => this.capsule().favoritedByMe);
protected readonly count = linkedSignal(() => this.capsule().favoriteCount);
```
```svelte
<!-- Svelte —— 可写的 $derived：依赖变了重新计算，也可以直接赋值覆盖 -->
let on = $derived(capsule.favoritedByMe);
let count = $derived(capsule.favoriteCount);
```

**React / Vue / Solid 是「状态 + 同步副作用」**：先声明一个普通状态，再写一个 effect / watch 在 props 变化时把它改回来——两步，中间有一帧是旧值。
**Angular 与 Svelte 用的是专门为这个场景设计的新原语**：`linkedSignal`（Angular 19 新增）和可写的 `$derived`（Svelte 5 的后续版本允许给派生值临时赋值），一行声明同时表达「从源派生」和「本地可改」。
1.x 版这里五家都还是「状态 + 同步」的写法，2.0 的 Angular / Svelte 换成了新原语——这正是框架在吸收「同步 effect 是反模式」这一共识的痕迹。

> Solid 用 `on(…, { defer: true })` 跳过首次执行，因为初值已经在 `createSignal` 里给过了。但 Solid 复核时也踩到了 `defer` 的另一面：被跳过的那一次不记录旧值，
> 用它监听「换账号」时，第一次登出拿到的旧 id 是 `undefined`，清草稿就漏了（§15）。

### 接缝二：读全局 user 的语法

匿名判断 `if (!user)` 一行，五种读法：

| 框架 | 读 user | 说明 |
|---|---|---|
| React | `const user = useAuth((s) => s.user)` | selector 订阅，user 变才重渲染 |
| Vue | `auth.user`（`const auth = useAuthStore()`） | Pinia store 本身是 reactive 对象，点属性即追踪；解构才需要 `storeToRefs` |
| Angular | `inject(AuthStore)` → `this.auth.user()` | DI 拿 store，signal 当函数调 |
| Svelte | `authStore.user`（导入单例直接读） | class 字段，读写如普通属性 |
| Solid | `auth.user`（导入 store 直接读） | store 代理，读即订阅 |

### 接缝三：视图模板

同样是「`on` 决定按钮状态和图标」：

```tsx
// Solid —— JSX 表达式，signal 要调用；classList 分别切换两个类
<button class={`fav fav--${md() ? "md" : "sm"}`} classList={{ "is-on": on_(), "is-pop": pop() }} aria-pressed={on_()} onClick={toggle}>
```
```vue
<!-- Vue —— 模板指令 + 事件简写 @click，模板里 ref 自动解包；:key="pop" 让每次收藏重建按钮 -->
<button :key="pop" :class="['fav', `fav--${size}`, { 'is-on': on, 'is-pop': pop }]" :aria-pressed="on" @click="toggle">
```
```ts
// Angular —— [属性]/(事件) 绑定 + signal() 调用；*appKey 是自写的结构型指令，作用同 key
<button *appKey="pop()" class="fav" [class]="'fav--' + size()" [class.is-on]="on()" [class.is-pop]="pop() > 0" [attr.aria-pressed]="on()">
```

> Solid 的 `on_()`、Angular 的 `on()`、Vue 的 `on`（模板里自动解包 `.value`）——三种「在视图里读响应式值」的语法差异，又一次回到 §6 的根：**值是不是要显式调用，取决于框架怎么追踪它**。
> 收藏成功时的「心跳」动画（`is-pop`）也值得一看：React（`key={pop}`）、Vue（`:key="pop"`）、Angular（`*appKey="pop()"`）都靠让按钮节点重建来重播，
> Solid 则用 `classList` 先摘掉、强制回流（读一次 `el.offsetWidth`）再加回，不重建按钮、不丢焦点（§14.3）。

### 这个组件的跨栈共性

无论语法多不同，五栈在这个组件上做了**完全相同的三件正确的事**：

1. **乐观更新 + 跨 store 联动**：点完立刻本地改 `on/count`，成功后 `patchFavorited` 同步广场 store——从「我收藏的」取消后切回广场，那条不会还显示已收藏。
2. **匿名不静默失败**：未登录先弹 `confirm-dialog` 引导登录（X7），确认后带 `?redirect=` 跳转，而不是默默吞掉点击。
3. **外部变化不陈旧**：列表刷新、详情页换码后，本地状态会跟着刷新（接缝一）。Svelte 还多做了一步：请求发出时记下当前账号，回来时账号变了就不写回。

---

## 12. 数据层与鉴权：共享逻辑如何被五种方式「接上」

§5 说了 `api/client.ts` 在三家里逐字相同，这里补足「它怎么和各栈的状态层接上」。核心是同一条自动 refresh 链路：

```text
fetch → 401 + UNAUTHORIZED → tryRefresh()
                                ├── 拿到新 accessToken → 重放原请求（带 _retry 防死循环）
                                └── refresh 也失败 → onAuthLost() 清状态 → 守卫把用户弹回登录
```

并发去重也一致：一波 401 同时发生时只发一次 refresh，其余 `await` 同一个 Promise（React / Vue / Svelte 是模块级 `let refreshing`，Angular 是 `ApiService` 的私有字段，Solid 额外按 refresh token 区分并校验会话，§5）。

**四栈（React/Vue/Svelte/Solid）**：`api` 是一组导出的函数，auth store 在模块加载时 `configureApi({ getAccessToken, getRefreshToken, onTokensRefreshed, onAuthLost })` 把能力注入进去。
**Angular**：`ApiService` 是根级可注入类，组件、守卫、store 用 `inject(ApiService)` 取得；回调由 `AuthStore` 的 `withHooks.onInit` 调 `api.configure(…)` 注册（§5）。

> 同一段网络逻辑，函数式四栈「导出函数 + 注入回调」，Angular「可注入服务 + 注入回调」。DI 省掉了手动传递实例，但没省掉回调——环是业务关系决定的，不是模块系统决定的。

### 启动时的 `/me` 与两个已知问题

五家的根组件都有同一段启动逻辑：登录态恢复后，如果本地有 refresh token，就调一次 `refreshMe()` 校验登录态（React 在 `App.tsx` 的 effect 里，Vue 在 `App.vue`，Angular 在 `AppComponent` 的 effect 里，Svelte 在 `App.svelte`，Solid 在 `App.tsx`）。
整页加载后 access token 只在内存里、已经没了，这个 `/me` 必然先 401 再 refresh，于是**每次整页加载都会轮换一次 refresh token**。

升级指南第 5 节「已知未修」记了两个相关问题：一是这种「启动即刷新」重新打开了 1.x 修过的「整页 reload 序列误登出」窗口（`docs/dev-notes.md` §3.7）；
二是多标签页：refresh token 存在 localStorage、单飞只在本标签页内生效，新标签页轮换后，旧标签页拿旧令牌刷新会被判为重放 → 整族吊销 → 全部登出。
指南把前者记在 React 名下，但从源码看，其余四家都照搬了 React 的启动逻辑，五家都有；后者五家也都有（Solid 的按令牌单飞只解决同一标签页内的会话串扰）。
全栈 nuxt 已用 Web Locks + `storage` 事件和惰性刷新修复，可作参照。

---

## 13. 依赖与运行时重量

产物为 2026-11-26 用各自的 `./build` 重新构建后的 `dist/`，KB 按 1000 字节计；gzip 为逐个文件压缩后求和。

| 前端 | 运行时依赖 | 全局状态 | JS（压缩后） | JS gzip | CSS / gzip |
|---|---:|---|---:|---:|---:|
| SolidJS | 2（solid-js + router） | 内置（signals） | **287 KB** | **92 KB** | 752 / 252 KB |
| Svelte | 2（svelte + routing） | 内置（runes） | 321 KB | 108 KB | 752 / 252 KB |
| Vue 3 | 3（vue + router + pinia） | 外置（Pinia） | 341 KB | 122 KB | 752 / 252 KB |
| React | 4（react + dom + router + zustand） | 外置（Zustand） | 507 KB | 154 KB | 752 / 252 KB |
| Angular | 10（@angular/* + ngrx + rxjs + zone.js） | 外置（NgRx） | 631 KB（首屏 351） | 203 KB（首屏 114） | 667 / 180 KB |

（另外五家都带 3 个 `@fontsource` 字体包，产出的字体文件各家相同，不计入上表。）

- **排序与 1.x 一致**：Solid < Svelte < Vue < React < Angular。Svelte / Solid 各只需 2 个运行时依赖，因为状态管理是语言 / 编译器内置的；React 偏大的部分主要来自 react-dom。
  1.x 版的数字是当时 `dist/` 下全部 `.js` 的总和，口径与本次不完全一致（Angular 一项尤其偏大），这里不逐项相比。
- **Angular 是唯一切了 chunk 的**：38 个 chunk，首屏只加载 351 KB（gzip 114 KB），比 React 的整包还小；其余页面按路由懒加载。它的构建预算也因两套皮肤的样式被迫从默认 1 MB 调到 1.5 MB 警告 / 2.5 MB 报错。
- **2.0 里 CSS 比 JS 大**：两套皮肤的样式全量加载，压缩后约 752 KB（gzip 252 KB），比任何一家的 JS 都大。也就是说，在这个项目里**下载量的大头已经不是框架**，而是「同时带着两套皮肤」这个产品决定。
  Angular 的 CSS 小一截（667 KB），是 Angular CLI 的样式优化器对同一份 `spec/styles` 合并压缩得更狠，不是内容不同。

> 把这张表和 §4 叠起来看：源码行数五家相差不到 10%，JS 产物相差 2.2 倍。运行时重量是框架选择直接决定的，与需求无关；而在 2.0 这种「样式重、逻辑轻」的产品里，它又被 CSS 盖过了一头。

---

## 14. 2.0 增量：同一份清单的五种落地

2.0 给前端加了一张统一清单（`docs/05-upgrade-2.0.md` 第 2 节），五家对着同一张清单各自实现，又是一组「同题异解」的样本。§8 已经讲了最大的一题，这里汇总其余几处。

### 14.1 DOM 要与原型逐层一致：宿主元素问题

| 框架 | 组件在 DOM 里留下什么 | 怎么对齐原型 |
|---|---|---|
| React / Solid | 什么都不留（组件只是函数，多根用 Fragment） | 照原型写 JSX 即可 |
| Vue | 什么都不留（支持多根片段） | 照原型写模板；挂载点 `#app` 不参与布局 |
| Svelte | 什么都不留 | 照原型写模板；挂载点 `#app` 用 `display: contents` |
| Angular | **每个组件一层 `<app-xxx>` 宿主元素** | 单根部件用属性选择器直接长在原型元素上（`<article appPaperCard>`、`<svg appIcon="pen">`、`<header appAmberHeader>`），其余宿主统一 `host: CONTENTS`（`display: contents`） |

宿主元素会破坏 `body` 的纵向 flex、`.almanac__cell + .almanac__cell`、`.badge + .badge`、`.code__cell:nth-child(n)` 这些依赖层级的选择器。
Angular 的组件长在 `<svg>` 上时，模板里的图形还要写 `<svg:path>` 前缀，否则会被创建成 HTML 命名空间的元素、画不出来。这是 2.0「DOM 也是契约」之后，Angular 独有的一笔成本。

### 14.2 可复用的小行为：五种「把一段 DOM 行为挂到元素上」

分段控件 / 页签 / 导航的滑块定位、按 `/` 聚焦搜索框、年鉴数字滚动、出错抖一下、把浮层挪到 `<body>`——这类「元素级行为」五家各有惯用载体：

| 框架 | 载体 | 例子 |
|---|---|---|
| React | 自定义 Hook + `useRef` + `useLayoutEffect` | 滑块定位分散在四处 `useLayoutEffect` |
| Vue | 组合式函数 + `useTemplateRef` | `useSlider`（`watch(…, { flush: "post" })`）、`useShake` |
| Angular | **指令** | `appSliderThumb`、`appSlashFocus`、`appCountUp`、`appShake`、`appPortal`、`appCreateLink` |
| Svelte | **附件** `{@attach}`（Svelte 5 后续版本新增，取代 `use:` 动作） | `slider`、`slashFocus`、`countUp`、`portal`、`autofocus`、星空画布启停 |
| Solid | 普通函数 + `ref` 回调 | `createSlider(box, selector, deps)` |

Angular 的指令与 Svelte 的附件是「框架专门为此设计的原语」，元素一出现就挂上、元素销毁就清理；React / Vue / Solid 则用通用的状态与副作用原语自己拼。

### 14.3 重建节点：重播动画与换码

两个场景都需要「让一段 DOM 重新来过」：翻牌倒计时的数字变了要重播翻页动画；从 `/capsules/A` 跳到 `/capsules/B`，旧请求和启封轮询要一起作废。

| 框架 | 重播动画 | 同一路由换参数 |
|---|---|---|
| React | 改 `key` | 视图 `key={code}`，整份重建 |
| Vue | `:key` | **不重建**：`useCapsuleByCode(code)` 接收 getter，`watch` 到 code 变化就重新取数 |
| Angular | 结构型指令 `*appKey="value"`（`ViewContainerRef.clear()` + `createEmbeddedView()`） | **不重建**：`code` 是 `toSignal(paramMap)`，`effect` 里检测变化并作废旧请求 |
| Svelte | `{#key}` 块 | `{#key params.code}`，整份重建 |
| Solid | keyed `<Show when={digit}>`；收藏心跳用 `classList` + 强制回流 | keyed `<Show>`，整份重建 |

「整份重建」和「原地响应」都能做对，差别在于取消逻辑写在哪：重建派把取消交给组件卸载（React 用 `gen` 计数 + `AbortSignal`，卸载时作废），原地派要在 watch / effect 里自己比较新旧 code。
Angular 在开发模式下若用 `@for (k of [x]; track k)` 模拟 key，会刷 `NG0956` 警告，所以写了 `*appKey` 指令。

### 14.4 确认框的正文：不能用 innerHTML

删除确认框的正文里有用户写的标题，必须转义。正文由调用方传入、由全局的 `DialogHost` 渲染，五家的「可传递的视图片段」各不相同：

- **React**：直接传 ReactNode。
- **Vue**：函数式组件 `() => h("p", [...])`，`<component :is>` 渲染。
- **Angular**：传「组件类 + 输入」，`*ngComponentOutlet` 渲染。
- **Svelte**：传「组件 + props」，当动态组件渲染。
- **Solid**：传**函数** `body: () => <p>…</p>`，由 `DialogHost` 在自己的组件树里调用。在点击回调里直接写 JSX 的话，其中的动态表达式没有归属的 owner，不会被清理还会报开发期告警。

### 14.5 「挂载即执行」的副作用与首帧跳转

- **首帧守卫跳转**（Svelte）：svelte-routing 的 `Router` 在自己的 `onMount` 里才开始监听 history，而子组件的 effect 先于父组件运行。直接打开 `/create` 时立刻 `navigate()`，只有地址栏变了，页面停在原处。冒烟只断言 URL，测不出来。统一改为 `lib/nav` 的 `redirect()`：先 `await tick()` 再跳。
- **挂载时先跑一次的 effect 要跳过初值**：Svelte 的 `$effect`、Solid 的 `createEffect` 都会在挂载时执行一次，Vue 的 `watch` 默认不会。「出错次数加一就抖动」「校验失败就滚到出错字段」如果不跳过初值，换皮肤后新视图一挂载就会抖、会滚——切皮肤正是一次「挂载新视图」，这个坑只在 2.0 才暴露。
- **琥珀输码框整码填入**：粘贴、自动填充和 Playwright 的 `fill` 都会在一次输入事件里带进完整 8 位码，要从头填入而不是接在已有字符后面（从 `InputEvent.data` 判断）。其他实现靠 350ms 后的自动聚焦先发生而过关；Svelte 换皮肤是同步的，测试步骤快于 350ms，暴露了这个时序依赖。

### 14.6 星轨时钟：五家最大的单个组件

琥珀创建页的开启时间选择器（十年星轨 + 日历 + 机械表式昼夜表盘 + 精确倒计时，2026-11-22 定稿）是五家里最大的单个组件：
Vue 640 行、React 641 行、Svelte 657 行、Solid 680 行、Angular 733 行。规格要求表盘指针的角度累加、展开时把面板滚进视口、动画结束（`transitionend` + 约 500ms 定时兜底，只执行一次）后再补滚一次、收起时清理 document 上的监听——
这些「命令式 DOM 编排」在五家里写法最接近，差异基本只剩响应式原语的语法。这也说明：**越是贴近 DOM 的交互，框架之间的差别越小**。

---

## 15. 各框架的「招牌坑」（来自项目记忆、各实现 README 的「2.0 迁移笔记」与 `docs/dev-notes.md`）

| 框架 | 1.x 就有的坑 | 2.0 新踩的坑 | 规避 |
|---|---|---|---|
| **React** | StrictMode 开发期 effect 双触发（LLM 请求会被打两次）；定时器闭包拿到过期 state | Hook 状态属于组件，切皮肤即丢；表单要放 store 并在卸载时判断路由是否已变 | 幂等化 / 用 ref 去重；`setX(prev => …)`；把需要跨皮肤的状态提到路由入口或 store（§8.2） |
| **Vue** | 解构 `reactive`/`props` 丢响应性；忘了 `.value` | 守卫返回的跳转串被重新编码（`%2F` 变 `/`）；View Transition 要等 `nextTick`；同一路由换参数不触发 `onBeforeRouteLeave`；给 `<RouterLink>` 加 `@click` 拦不住跳转 | `toRefs` / 始终 `.value`；自定义 `stringifyQuery`；补 `onBeforeRouteUpdate`；用 `RouterLink` 的 `custom` 插槽 |
| **Angular** | 模板里 signal 要当函数调用；方法 vs `computed()`（方法每次变更检测都重算） | 宿主元素破坏原型 DOM 层级；`<svg>` 上的组件要写 `svg:` 前缀；信号输入在构造函数里还没绑定；`@if` 里的节点「先创建后插入」，挪到 `<body>` 要等 `afterNextRender`；初始包超 1 MB 默认预算 | 派生值用 `computed()`；属性选择器 + `display: contents`；读输入放 `ngOnInit` / `afterNextRender`；调预算 |
| **Svelte** | `.svelte.ts` 单例导入必须带 `.ts` 后缀；`<Route>` 不可嵌套；不要全局开 `runes: true` | `<Route component>` 不认 Svelte 5 组件；首帧 `navigate()` 只改地址栏；名为 `state` 的 prop 撞上 `$state`；`$effect` 挂载即执行；`$props.id()` 只能做顶层初始化 | 显式 `.ts` 后缀；路由平铺 + 插槽写法；`await tick()` 再跳；解构时改名；记住上一次的值、只在变化时动作 |
| **SolidJS** | `createEffect` 自动追踪导致重复请求；props 不可解构；`style` 用 kebab-case 带单位 | `on(…, { defer: true })` 丢掉第一次的旧值；JSX 类型的 prop 每读一次新建一份节点；事件回调里写 JSX 没有 owner；受控输入不会自动纠正 DOM；同一路由换参数不重建组件 | `untrack()`；`props.x`；监听换账号不用 defer；`children()` / `createMemo` 只读一次；正文写成函数；`onInput` 里回写 `el.value`；keyed `<Show>` |

> 这些坑的共同主题，仍然是 §6 的响应式模型：**每个框架「在哪里、以什么粒度追踪依赖」，决定了它会在哪里咬你一口。**
> React 在「函数重跑 + 闭包」处咬你，Vue 在「Proxy 边界与异步批量」处咬你，Svelte 在「编译期与路由库的时序」处咬你，Solid 在「自动追踪的范围与 owner」处咬你，Angular 在「变更检测的时机与宿主元素」处咬你。
> 2.0 新踩的坑里，有一大半是「切皮肤 = 卸载旧视图 + 挂载新视图」引出来的：挂载即执行的 effect、组件级状态丢失、同步换肤暴露的时序依赖。两套皮肤像一台压力测试机，把每个框架的生命周期细节都抖了出来。

---

## 16. 横向总结与「该读哪一个」

| 你是… | 推荐先读 | 会学到 |
|---|---|---|
| 想要主流标准答案 | **React** | 参考实现，hooks + 单向数据流；以及没有组件外作用域时，状态归属要怎么手工安排 |
| 喜欢结构清晰、渐进 | **Vue 3** | SFC 分区 + Proxy 响应式 + Pinia；`skinned()` 工厂与 provide/inject |
| 企业/大团队规范 | **Angular** | DI + Facade + Signals + 懒加载；元素注入器如何天然解决「状态活多久」；宿主元素的代价 |
| 想体验编译期框架 | **Svelte 5** | Runes、状态类 + context、`createSubscriber`、附件；编译期与路由库的时序坑 |
| 想理解细粒度响应式 | **SolidJS** | 组件只跑一次 + 无 VDOM + 点对点更新；与 React 结构逐文件对应，最适合对照阅读 |

**最有价值的对照读法**：挑同一个文件，在 2–3 家之间并排读——

- **状态归属**：`react-ts/src/pages/CreatePage.tsx` ↔ `angular/src/app/pages/create/create.page.ts` ↔ `solid/src/pages/CreatePage.tsx`——同一个「切皮肤保留、离开清空」，三种生命周期模型（§8）。
- **订阅协议**：五家的整秒节拍（`useNow` / `injectNow` / `clock.now`），同一个算法、五种「有人在用」的判断方式（§6）。
- **渲染时机**：五家 `stores/ui` 里的 `transition()`，看谁需要在 View Transition 回调里显式冲刷（§7）。
- **派生但可写**：五家的 `FavButton`，看 `linkedSignal` / 可写 `$derived` 如何替代「状态 + 同步 effect」（§11）。

**贯穿全文的三条主线**：

1. **业务逻辑与框架可以彻底解耦**——`api/types/lib` 那 711 行在 React/Vue/Svelte 间逐字相同，契约类型在五家里逐字相同；框架真正决定的只是「状态层 + 视图层」。
2. **响应式模型是一切差异的根**——「组件函数跑几次、依赖怎么追踪、更新何时落到 DOM」决定了状态怎么写、节拍怎么订阅、View Transition 要不要冲刷、切皮肤时状态会不会丢。读懂 §6 那张表，五栈的脾气就都解释得通了。
3. **抽象的成本只会换地方出现**——Angular 的 DI 让 §8 的生命周期问题迎刃而解，代价是最大的产物和最多的源码；React 最透明，代价是那些判断要你自己写。2.0 里源码行数趋同、产物差距依旧，说明需求定了以后，框架之间真正拉开差距的是运行时，而不是写法。

这正是这套多栈教学项目想让你亲手摸到的东西——和后端的 ORM 谱系，是同一个道理的一体两面。

---

### 附：复现本文数据

```bash
# 实现源码行数（§4；以 solid 为例，扩展名按框架替换：tsx / vue / svelte / ts）
cd frontends/solid
git ls-files src | grep -v -E '\.(test|spec)\.' | grep -E '\.(tsx|ts)$' | xargs wc -l | tail -1
# 1.x 末版（2.0 主体提交 0c60082 时）
git ls-tree -r --name-only 0c60082 src | grep -v -E '\.(test|spec)\.' | grep -E '\.(tsx|ts)$' \
  | while read f; do git show 0c60082:frontends/solid/$f | wc -l; done | awk '{s+=$1} END{print s}'
# 分层行数（§4、§7）：把路径换成 src/api、src/types、src/stores、src/primitives、src/skins/paper …
git ls-files src/stores | grep -v test | xargs wc -l | tail -1
# 共享逻辑层是否逐字相同（§5）
diff ../react-ts/src/api/client.ts src/api/client.ts
diff ../react-ts/src/types/index.ts src/types/index.ts
# 产物体积（§13；先 ./build）
for f in $(find dist -name '*.js'); do echo "$(wc -c <$f) $(gzip -c $f | wc -c)"; done | awk '{r+=$1; g+=$2} END{print r, g}'
# UI 冒烟（44 个用例 × 两套皮肤）与令牌检查
cd ../.. && ./verification/scripts/verify-ui-smoke.sh <react|vue|angular|svelte|solid>
./verification/scripts/verify-design-tokens.sh <react|vue3-ts|angular|svelte|solid>
```
