# HelloTime Pro · 五个移动端实现全面对比（2.0）

> 对比对象：`mobile/` 下的 5 个移动端客户端，2026-12-04 全部升级到 2.0：
> **iOS**（SwiftUI）· **Android**（Jetpack Compose）· **Flutter**（`mobile/flutter/app`）·
> **React Native**（Expo）· **微信小程序**（原生框架）。
> 升级方案见 [`docs/07-mobile-2.0.md`](07-mobile-2.0.md)；各端深度导读见其 `README.md` / `TECHNICAL_GUIDE.md`。
> 姊妹篇：[桌面端对比](desktop-comparison.md)、[Web 前端对比](frontend-comparison.md)。
> 1.x 时期（2026-07）的版本见 git 历史，那一版里 Flutter 还和桌面端共用一份工程，现在已经分开。

---

## 0. 这篇文章怎么读

五个客户端实现**同一个 App**：同样的四个底部入口（广场 / 开启 / 创建 / 我的），同样的页面和流程，同一组 2.0 接口。所以本文按**界面和流程切片**，每节取一个具体场景，把五端的做法并排放在一起：

- §2 谁定功能、谁定样子：五端的参考链
- §3 四种外观：皮肤与明暗分开存，切换不丢状态
- §4 令牌管线：一份 `skins.json`，五种产物
- §5 受保护入口：确认框加回跳
- §6 八格胶囊码：一个真编辑器，八个展示格
- §7 选时器：两套界面写同一个时刻
- §8 详情页：倒计时、服务端确认与前后台
- §9 封存与启封插画：同一套配色算法，五种画法
- §10 网络层：刷新单飞与会话版本
- §11 列表：旧响应不覆盖新查询，删除后补页
- §12 登录态存在哪
- §13 测试与验证
- §14 代码量与「该读哪一个」

**2.0 比 1.x 多了什么**（五端都做了）：

- **两套皮肤 × 明暗**：时笺（paper）与琥珀（amber），每套各有浅色和深色，四种外观。两个偏好分别持久化，冷启动恢复。
- **统计**：广场三种数量随搜索变化（`GET /plaza/stats?q=`），「我的」有六项个人统计（`GET /me/stats`）。
- **v2 头像**：头像来自 `spec/avatars/v2`，按当前皮肤着色。
- **两套选时器**：时笺用时间标尺，琥珀用十年星轨加表盘，两者写同一个开启时刻。
- **严格的时间边界**：开启时间晚于此刻加 60 秒，上限是 UTC 时间加 10 个日历年，2 月 29 日加年回退到月末。
- **每端自带 `./test`**：1.x 时五端都没有独立的测试入口。

---

## 1. 五端一览

| | ios | android | flutter | react-native | wechat |
|---|---|---|---|---|---|
| 语言 | Swift | Kotlin 2.4 | Dart 3.12 | TypeScript | JavaScript |
| UI 体系 | SwiftUI（iOS 17+） | Jetpack Compose（BOM 2026.05） | Flutter 3.44 Widget | RN 0.85 原生组件 | WXML / WXSS |
| 状态 | `@Observable` 的 `AppStore` + Environment | `StateFlow` + ViewModel + CompositionLocal | Riverpod 3 | Zustand 5 | 手写可观察 store + `setData` |
| 导航 | 四个 `NavigationStack` | Compose Navigation | go_router `StatefulShellRoute` | Expo Router 56（文件式） | 自定义底栏 + 页面栈 |
| 网络 | URLSession | OkHttp + 协程 | `package:http` | `fetch` | `wx.request` |
| 本地存储 | UserDefaults | DataStore | SharedPreferences | AsyncStorage | `wx.setStorageSync` |
| 插画 | SwiftUI `Canvas` | Compose `Canvas` | `CustomPainter` | react-native-svg | WXSS + CSS 变量 |
| 本端测试 | `swiftc` 编译的测试程序 10 项 | JVM 单测 8 项 | flutter_test 8 项 | `node --test` 9 项 + 类型检查 | `node --test` 8 项 + 令牌一致性 |
| 业务代码 | 约 3.9k 行 | 约 3.8k 行 | 约 7.3k 行 | 约 4.2k 行 | 约 2.1k 行 |

五端都是**纯 API 消费者**：经 `:9080` 反代连后端，不含服务端代码。代码量的统计口径见文末。

---

## 2. 谁定功能、谁定样子：五端的参考链

1.x 时五端各自对照 Web React 改写。2.0 换了做法：先让一个移动端定下全部功能，其余四端照着它验收。

```
Web React + 2.0 双皮肤样式规范
        │
        ▼
React Native ──── 功能参考：页面、操作、可观察结果（README 里的功能对照表）
        │
        ▼
iOS 原生 ──────── 视觉基准：两套皮肤的页面结构与动效
        │
        ├──► Android（页面与双主题交互以 iOS 为准，功能按 RN 清单）
        ├──► Flutter（页面结构与动效以 iOS 为准，业务按 RN 清单）
        └──► 微信小程序（功能对照 RN，布局和动效对照 iOS）
```

为什么先做 RN：它和 Web React 共用 React 心智模型和 Zustand，Web 的 store、API 层能最直接地平移过来，最快得到一份「手机上什么都能用」的版本。iOS 接着把两套皮肤在手机上的样子定下来，后面三端都照它画。

这条链的代价是**功能和样子分属两个参考**。Android、Flutter、小程序的 README 都同时链接 RN 和 iOS 两份文档，读的时候要两边对照。

---

## 3. 四种外观：皮肤与明暗分开存，切换不丢状态

升级方案对外观切换的要求很具体：皮肤和明暗**分别**持久化；切换时保留当前 Tab、详情、筛选、输了一半的胶囊码和没提交的表单；封存请求进行中切换外观，仍然只创建一枚胶囊。

| 端 | 两个偏好存在哪 | 切换时怎么保住页面状态 |
|---|---|---|
| ios | UserDefaults 的 `hellotime.skin` / `hellotime.theme`，`AppStore.init` 同步读回 | 四个 `NavigationStack` 和表单的视图身份不变，只换 Environment 里的 `Theme` |
| android | DataStore（`ThemeStore`） | 配色从 CompositionLocal 下发，页面状态留在导航和 ViewModel 里 |
| flutter | SharedPreferences，首帧前加载 | 导航和页面状态不随主题重建 |
| react-native | AsyncStorage 两个键，根布局等恢复完再画首屏 | 同一个路由组件读调色板，不替换导航树 |
| wechat | `wx.setStorageSync`，`App.onLaunch` 同步恢复 | 页面工厂只 `setData` 外观字段，输入、列表和动画阶段不动 |

前四端的思路相同：**外观是一份全局可观察状态，页面读它取色；切换外观不重建页面**，所以页面里的状态自然保住了。

RN 的主题 store 就是两个独立字段，各写各的键：

```ts
// mobile/react-native/src/stores/theme.ts
export const useTheme = create<ThemeState>()((set, get) => ({
  mode: "light", skin: "paper", hydrated: false,
  hydrate: async () => {
    const [mode, skin] = await Promise.all([AsyncStorage.getItem(MODE_KEY), AsyncStorage.getItem(SKIN_KEY)]);
    set({ mode: mode === "dark" ? "dark" : "light", skin: skin === "amber" ? "amber" : "paper" });
    set({ hydrated: true });                          // 根布局等到 hydrated 才画首屏
  },
  toggle: () => { /* 只改 mode，只写 MODE_KEY */ },
  setSkin: (skin) => { /* 只改 skin，只写 SKIN_KEY */ },
}));
```

**小程序**没有「组件读状态就自动订阅」的机制，也没有能挂主题类的全局根节点。它用一个页面工厂统一订阅外观，并且只推外观字段：

```js
// mobile/wechat-miniprogram/utils/page.js
function createPage(options) {
  return Page({
    ...options,
    data: { ...appearance(), ...options.data },
    onLoad(query) {
      const sync = () => {
        const state = appearance();
        this.setData(state);                 // 只推外观字段，页面自己的 data 不受影响
        if (this.visible) paintWindow(state);  // 同步改导航栏和窗口背景色
      };
      this._unsubTheme = useTheme.subscribe(sync);
      sync();
      ...
```

`paintWindow` 还要调 `wx.setNavigationBarColor` 和 `wx.setBackgroundColor`：小程序的导航栏和窗口背景归微信渲染，CSS 变量够不着，只能逐个 API 去改。

**iOS 的一个小细节**：时笺皮肤隐藏系统 Tab Bar，换成自绘的 `PaperTabBar`；琥珀沿用系统的。同一个 App 里，导航外壳也随皮肤变化。

---

## 4. 令牌管线：一份 `skins.json`，五种产物

两套皮肤的颜色、渐变、圆角都在 `spec/tokens/skins.json`（由 `spec/styles/build_tokens.py` 从 Web 的 CSS 生成）。2.0 前，Android、Flutter、RN、小程序的构建脚本还调用读旧 `spec/tokens/tokens.json` 的公共生成器；这次各端把生成器搬进了自己的目录，不再改公共脚本。

| 端 | 生成器 | 产物 | 什么时候跑 |
|---|---|---|---|
| ios | 无（运行时解析） | XcodeGen 把 `skins.json` 放进应用资源，`Tokens.swift` 启动时读取 | — |
| android | `scripts/gen-tokens.mjs` | `Tokens.kt`：四套 Kotlin 语义色板 + 头像配色 | `./build` 生成，`./test` 检查一致性 |
| flutter | `scripts/gen-tokens.mjs` | `tokens.dart` | 同上 |
| react-native | `scripts/gen-tokens.mjs` | `src/theme/tokens.ts`，再由 `theme/index.ts` 把 CSS 语义转成原生颜色和圆角 | 同上 |
| wechat | `scripts/generate.mjs` | `tokens.wxss`（CSS 变量）+ `palette.js`（JS 色板）+ 按皮肤着色的 v2 头像 PNG | `./test` 先跑 `--check` |

iOS 是唯一不做代码生成的一端：Swift 读 JSON 很方便，直接在运行时解析。代价是令牌写错要到运行时才发现；其他四端的 `./test` 都会先检查生成物和规范是否一致。

小程序多了一步**头像预烘焙**：`<image>` 组件不认 SVG，生成器用 `rsvg-convert` 把 10 个 v2 头像按两套皮肤各渲染一份 PNG，放进 `assets/avatars/`。其他四端直接拿服务端的 SVG 在运行时着色。

---

## 5. 受保护入口：确认框加回跳

「创建」和收藏需要登录。2.0 统一成一种交互：**匿名用户主动点创建或收藏时，先弹确认框；确认后去登录或注册，完成后回到原来要去的地方**。直接打开受保护页面（比如从外部跳进「我的」）则直接进登录页，并带上回跳地址。

RN 把这两条路径分开写：

```tsx
// mobile/react-native/src/components/AuthGate.tsx
// 路径一：直接访问受保护路由 → 重定向到登录，带上 redirect
export function AuthGate({ children }) {
  if (!hydrated) return null;                // 会话还没恢复完，先不判
  if (user) return <>{children}</>;
  return <Redirect href={{ pathname: "/login", params: { redirect: path } }} />;
}

// 路径二：主动点击 → 先确认，再去登录
export function useLoginPrompt() {
  function requireLogin(path, title, proceed) {
    if (useAuth.getState().user) proceed?.();
    else setPrompt({ path, title });         // 弹 ConfirmDialog：「去登录」/「再逛逛」
  }
  ...
}
```

注意 `if (!hydrated) return null`：冷启动时会话从本地存储恢复需要一点时间。如果不等，已登录用户也会被闪一下踢到登录页。升级方案把这条列为必查项：「冷启动等会话恢复再判权限」。

**小程序的变化最大。** 1.x 用的是 `app.json` 里的原生 `tabBar`，底栏由微信渲染，应用拿不到「Tab 即将切换」的事件，只能让页面切过去后自己显示一张「请先登录」卡片。2.0 改用**自定义底栏**（`custom-tab-bar/`），点击事件回到了应用手里，于是也能先拦截、先确认：

```js
// mobile/wechat-miniprogram/custom-tab-bar/index.js
switchTab(e) {
  const tab = e.currentTarget.dataset.name;
  if (tab === "create") openCreate();                       // 创建走拦截
  else wx.switchTab({ url: `/pages/${tab}/index` });
}

// mobile/wechat-miniprogram/utils/navigation.js
function openCreate() {
  if (useAuth.getState().user) wx.switchTab({ url: CREATE });
  else confirmLogin("create", "登录后创建", "登录或注册后即可封存胶囊。");  // wx.showModal
}
```

同一个需求，小程序在 1.x 只能做到页面层，2.0 换了自定义底栏才回到导航层。框架给了多少控制权，决定了这个逻辑能放在哪一层；这也说明，不够用时可以换个组件把控制权拿回来。

---

## 6. 八格胶囊码：一个真编辑器，八个展示格

胶囊码是 8 位，界面上按 4 + 4 分组显示。五端的结构完全一致：**一个真正的文本输入框承接键盘、输入法和粘贴，八个格子只负责显示**。不做八个独立输入框，因为那样的焦点跳转、退格和整码粘贴都很难做对（2.0 前端复核时 Web 端就在整码粘贴上出过问题）。

iOS：

```swift
// mobile/ios/Sources/Views/CapsuleCodeInput.swift（节选）
TextField("", text: Binding(get: { code }, set: update))   // update 里做大写、过滤、截断到 8 位
    .focused($focused).submitLabel(.go).onSubmit(open)
...
ForEach(range, id: \.self) { index in
    Text(index < char.count ? String(char[index]) : "·")    // 展示格只读 code
```

小程序：

```xml
<!-- mobile/wechat-miniprogram/components/code-input/index.wxml -->
<view class="cells" aria-hidden="true">
  <view wx:for="{{cells}}" wx:key="i"
        class="code-cell {{index === 4 ? 'group-gap' : ''}} {{index === code.length ? 'next-cell' : ''}}">
    {{item.char || '·'}}
  </view>
</view>
<input class="code-editor" value="{{code}}" maxlength="-1" aria-label="八位胶囊码" bindinput="input" />
```

**查询结果交接**是 2.0 新增的细节。在开启页输满 8 位，客户端已经查过一次 `GET /capsules/{code}`，确认存在后才跳详情。详情页如果再查一遍，就是重复请求。五端都在跳转时把这次结果交给详情页，只能用一次，而且必须是同一个会话：

```ts
// mobile/react-native/src/api/capsuleHandoff.ts
let checked: { capsule: CapsuleDetail; session: number; expires: number } | null = null;

export function takeCheckedCapsule(code: string, session: number) {
  const result = checked;
  checked = null;                                    // 只能取一次
  if (!result || result.session !== session ||       // 换过账号就作废
      result.expires < Date.now() ||                 // 5 秒内有效
      result.capsule.code !== code.toUpperCase()) return null;
  return result.capsule;
}
```

各端的交接方式随平台走：Android 放进当前返回栈条目，Flutter 和小程序在同会话内传递（小程序是 `utils/handoff.js`），iOS 让下一页消费一次。

---

## 7. 选时器：两套界面写同一个时刻

开启时间的选择器是两套皮肤差别最大的控件：时笺是**时间标尺**，琥珀是**十年星轨 + 表盘**，两者都配日历微调。升级方案要求：切换皮肤时，选好的时刻不能变，日期、时分、时区含义都不能变。

五端的做法一致：**两套界面只是同一个值的两种视图**。

| 端 | 共享的值 | 组件 |
|---|---|---|
| ios | `Date` | `OpeningTimePicker`：SwiftUI 日历 + 时笺标尺 + 琥珀星轨和拖动表盘（表盘越过零分时小时进退） |
| android | `Instant` | `OpeningTimePicker.kt`：日历、标尺、星轨 |
| flutter | 同一个开启时刻 | `widgets/date_time_picker.dart`：时笺标尺、琥珀表盘 |
| react-native | Unix 毫秒数 | `DateTimeField`：时笺标尺、琥珀十年星轨、日历和表盘，表盘支持拖动和按钮微调 |
| wechat | 一份本地时分 | `components/opening-time`：标尺、星轨、日历和时钟 |

**时区**：五端都按本地时区显示和选日，提交给 API 时转成 UTC。

**上限**：上限是「UTC 时间加 10 个日历年」，不是 3650 天。1.x 的 iOS 用的就是固定 3650 天，这次改了。日历年加法要处理闰日：

```ts
// mobile/react-native/src/utils/openTime.ts（节选）
const month = d.getUTCMonth();
d.setUTCFullYear(d.getUTCFullYear() + years);
if (d.getUTCMonth() !== month) d.setUTCDate(0);   // 2 月 29 日加年溢出到 3 月 1 日 → 回退到 2 月末
```

这个坑和后端评审时 `timegm` 把 2 月 29 日滚到 3 月 1 日是同一个问题（见 `docs/05-upgrade-2.0.md` §1）。iOS、RN、小程序的本端测试直接用 2 月 29 日做了用例，Android 测了 UTC 日历年上下限。Android 和小程序还在两端各留了一点**操作余量**：选在离上下限太近的时刻，等请求到达服务端时可能已经越界。

---

## 8. 详情页：倒计时、服务端确认与前后台

封存中的胶囊在详情页显示倒计时。规则五端一致，来自 Web 端复核时总结的清单：

1. **倒计时归零不等于开启**：归零后向服务端复核，收到 `isOpened=true` 才显示正文。
2. **重试要退避**：Android 和小程序写明从 1 秒起步，最长 5 秒。
3. **404 停止轮询**：作者删了胶囊，显示「查无此码」并停止，不再重试。
4. **离开就作废**：离页、改码、进后台时取消请求和轮询；回到前台时再向服务端复核一次。

第 4 条是移动端特有的。Web 页面在后台标签里计时器会被降频，但不会被杀；手机 App 进后台后可能被系统挂起，回来时本地时间已经跳过很久。各端接的是自己平台的生命周期：

| 端 | 用什么感知前后台 |
|---|---|
| ios | SwiftUI 的 `scenePhase` 与会话 |
| android | 只在可交互的生命周期里观察到期 |
| flutter | 离页或进后台暂停观察，回前台复核 |
| react-native | 离页或进后台取消当前请求和轮询 |
| wechat | 页面 `onHide` 停止计时，`onShow` 复核 |

两套皮肤的倒计时数字动画不同。RN 和 Android 的 README 写明：时笺是数字平移淡入，琥珀是翻页。确认开启后先播启封动画（时笺拆信封、琥珀开舱），再显示正文。系统开了「减少动态效果」时，动画直接跳到完成态，正文照样显示。

---

## 9. 封存与启封插画：同一套配色算法，五种画法

时笺的火漆信封、琥珀的舱体、信纸，都按**胶囊码**取色：同一枚胶囊在五端、在 Web 上是同一种颜色。算法是 FNV-1a 哈希取色相，再用 OKLCH 推出几个色阶，五端各写了一份：

```swift
// mobile/ios/Sources/Theme/CapsuleColors.swift
let hash = code.utf16.reduce(UInt32(0x811c9dc5)) { ($0 ^ UInt32($1)) &* 0x01000193 }
hue = Double(hash % 360)
companion = Double((hash % 360 + 40 + ((hash >> 9) % 41)) % 360)
...
var deep: Color { color(0.63, 0.19, hue) }        // OKLCH(L, C, h) → 线性 sRGB
```

```ts
// mobile/react-native/src/theme/capsuleColors.ts
let hash = 0x811c9dc5;
for (let i = 0; i < code.length; i++) hash = Math.imul(hash ^ code.charCodeAt(i), 0x01000193);
```

这两段放在一起看，正好能看出语言差异：Swift 用 `&*` 显式声明溢出乘法；JavaScript 的数字是双精度浮点，必须用 `Math.imul` 才能得到 32 位整数乘法，最后还要 `>>> 0` 转成无符号。写成 `hash * 0x01000193`，结果会在几位之后悄悄跑偏。

**画法各不相同**：

| 端 | 怎么画 |
|---|---|
| ios | SwiftUI `Canvas` |
| android | Compose `Canvas`，绘制信封、火漆、舱体和信纸 |
| flutter | `CustomPainter`，绘制火漆信封、舱体、信纸和进度尺 |
| react-native | `react-native-svg`（`Svg`、`Path`、`LinearGradient`），配合 `Animated` |
| wechat | 不画：组件算出颜色写进 CSS 变量（`--cap-light` 等），形状全由 WXSS 拼出来 |

小程序也有 Canvas，但它的 Canvas 是独立的原生层，和普通视图混排、做动画都不方便，所以干脆用 CSS 变量加样式拼出插画。这是五端里最「Web」的一种做法。

---

## 10. 网络层：刷新单飞与会话版本

访问令牌过期时，多个并发请求会同时收到 401。五端都保证**只发一次刷新请求**，其余请求等它的结果再重放。2.0 又加了一层**会话版本**：退出或换账号之后，旧会话里还在途的请求（包括刷新本身）结果作废，不能写回新会话。

| 端 | 单飞靠什么 | 拿什么判断「同一个会话」 |
|---|---|---|
| ios | 缓存一个 `Task<String?, Never>` | `(session, task)` 元组里的会话号 |
| android | `Mutex`，进锁后再看一眼令牌是否已被别人刷新 | 会话版本号 `version` |
| flutter | 缓存一个 `Future<String?>` | `revision` |
| react-native | 缓存一个 `Promise` | 发起刷新时用的那个 refresh token |
| wechat | 缓存一个 Promise | `epoch` |

Android 是唯一用**锁**而不是**共享 future** 的一端。Kotlin 协程里 `Mutex` 很自然，但锁本身只保证「一次只有一个人在刷」，不保证「只刷一次」，所以必须进锁后复查：

```kotlin
// mobile/android/.../data/ApiClient.kt
private suspend fun tryRefresh(prevAccess: String?, version: Long): String? = refreshMutex.withLock {
    ensureSession(version)
    val current = getAccessToken()
    if (current != null && current != prevAccess) return current   // 别人刚刷新过，直接用
    val token = getRefreshToken() ?: return null
    withContext(NonCancellable) { ... }   // 旋转完成后必须保存新令牌，即使触发请求的页面已经离开
}
```

注意 `NonCancellable`：后端用的是 refresh token 轮换（每次刷新都作废旧的）。如果刷新请求发出去了、用户恰好离开页面导致协程被取消，新令牌没存下来，旧令牌又已作废，用户就被踢下线了。其他四端的共享 future 不会因为某个等待者离开而取消，天然没有这个问题。

小程序的写法最短，结构和其他端一样：

```js
// mobile/wechat-miniprogram/utils/api.js
function refresh(session) {
  const { epoch, refreshToken } = session;
  if (refreshing && refreshing.epoch === epoch) return refreshing.task;   // 同一会话共享
  const task = wxRequest({ url: `${BASE}/api/v1/auth/refresh`, ... })
    .then(({ data }) => {
      if (epoch !== auth.current().epoch) return null;                    // 会话变了，结果作废
      ...
    })
    .finally(() => { if (refreshing && refreshing.task === task) refreshing = null; });
  refreshing = { epoch, task };
  return task;
}
```

---

## 11. 列表：旧响应不覆盖新查询，删除后补页

这两条都是 Web 端复核时总结的坑，五端照搬了规则：

- **广场**：列表和统计（以及精选）并发请求，每次查询带递增序号，晚到的旧响应直接丢弃，避免快速打字时旧结果盖掉新结果。统计跟着搜索词变化：三种状态数量随查询变，但「最远 / 最近开启时间」保持全局口径，可以为空。Flutter 还给关键词加了防抖。
- **「我的」**：删除胶囊或取消收藏后，后面的条目会前移一位。如果只把本地那一条删掉，下一次「加载更多」会漏掉恰好跨到上一页的那一条。五端都按已加载的条数算出受影响的边界页重新读取，再按 ID 去重合并。

---

## 12. 登录态存在哪

五端的策略一致：**访问令牌只放内存，refresh token 和用户信息存本地**，冷启动时用 refresh token 恢复会话。存的地方都是各平台**普通的**键值存储：

| 端 | refresh token 存在 |
|---|---|
| ios | UserDefaults |
| android | DataStore |
| flutter | SharedPreferences |
| react-native | AsyncStorage |
| wechat | `wx.setStorageSync` |

没有一端用钥匙串、Android Keystore 或 `expo-secure-store` 这类加密存储。作为教学项目这是有意的取舍（见项目的质量策略）。做生产应用时，这是五端都需要补的第一件事。对照：本仓库的原生桌面端里，SwiftUI 用了钥匙串，WinUI 3 用了 PasswordVault，Flutter 桌面用了 `flutter_secure_storage`。

---

## 13. 测试与验证

**本端测试**（`./test`，不需要后端）：

| 端 | 跑什么 | 覆盖 |
|---|---|---|
| ios | `swiftc` 把模型和工具代码与 `Tests/main.swift` 一起编译成一个测试程序直接运行，10 项 | 日期边界、整码粘贴、Unicode、统计解码 |
| android | 令牌一致性检查 + JVM 单测，8 项 | UTC 日历年上下限、整码清洗、Unicode、统计、草稿序列化 |
| flutter | 静态分析 + flutter_test 单测与 Widget 测试，8 项 | 含「加载第二页、删除后补齐前移的边界」「换肤保留半截码」 |
| react-native | `tsc` 类型检查 + `node --test`，9 项 | 日期边界、输码、查询交接 |
| wechat | 令牌与头像一致性 + `node --test`，8 项 | 逻辑层（`wx` 打桩） |

iOS 的做法值得一提：没有用 XCTest，而是用 `swiftc` 把不依赖 UI 的源文件直接编译成命令行程序来跑，几秒就完成，不用启动模拟器。RN 和小程序都用 Node 自带的测试运行器，不需要额外装测试框架。

**设备旅程**：iOS 和 RN 各有一组 Maestro 用例（`Tests/maestro/`、`tests/maestro/`），覆盖广场、创建、「我的」，能在模拟器上自动跑完。

**实测记录**（详见各端 README）：

| 端 | 环境 | 数据库 |
|---|---|---|
| react-native | iPhone 17 Pro 模拟器（Expo Go）、Android 36 模拟器 | PostgreSQL、SQLite |
| ios | iPhone 17 Pro 模拟器 · iOS 26.3 | PostgreSQL、SQLite |
| android | HelloTimePro AVD · Android 16 | PostgreSQL、SQLite |
| flutter | iPhone 17 Pro 模拟器、Android 16 模拟器 | SQLite 跑完核心流程；PostgreSQL 只核对了广场和关于页 |
| wechat | 微信开发者工具（游客模拟器与正式 AppID） | PostgreSQL、SQLite |

写入类测试都用**独立的测试库**，不动 `:9080` 上的共享开发库。各端都给出了把客户端指向独立后端端口的方法（`BACKEND_PROXY`、`EXPO_PUBLIC_API_PORT` 等），并在「关于」页显示实际连上的后端版本和数据库，用来确认没连错。

**跨端互验**做了一部分：Android 读取并收藏过 RN 创建的未公开胶囊；iOS 收藏过其他作者的未公开胶囊，并在作者删除后确认旧码返回 404。

**还没验证的**：真机（含小程序真机联网和转发）、真实 AI 模型（各端都用本地模拟模型）、Flutter 在 PostgreSQL 上的完整流程、五端轮换的跨端互验。

---

## 14. 代码量与「该读哪一个」

| 端 | 业务代码 | 说明 |
|---|---|---|
| wechat | 约 2.1k 行 | 最少：没有类型、没有框架层，样式大量交给 WXSS |
| android | 约 3.8k 行 | 页面集中在少数几个大文件里 |
| ios | 约 3.9k 行 | SwiftUI 声明简洁，含运行时解析令牌的 `Tokens.swift` |
| react-native | 约 4.2k 行 | Expo Router 文件式路由，一个页面一个文件 |
| flutter | 约 7.3k 行 | 最多：Widget 树层层嵌套，选时器和插画都是手绘 |

**该读哪一个**：

- **会 Web React，想看移动端**：读 **RN**。Store、API 层和 `frontends/react-ts` 几乎一样，差别集中在视图层和导航；它也是另外四端的功能参考。
- **想看平台原生的样子**：读 **iOS**。它是另外三端的视觉基准，SwiftUI 也是五端里最简洁的。
- **想看一份工程同时出 iOS 和 Android**：读 **Flutter** 或 **RN**，对比自绘引擎和原生组件桥接两条路。
- **想看并发和生命周期处理得最仔细的**：读 **Android**：`Mutex` 加进锁复查、`NonCancellable` 保护令牌轮换、按生命周期观察到期。
- **想看平台限制怎么逼出不同写法**：读 **小程序**：页面工厂、自定义底栏、CSS 变量拼插画、头像预烘焙。

---

### 附：复现本文数据

```bash
# 本端测试（§13）
for d in ios android flutter react-native wechat-miniprogram; do (cd mobile/$d && ./test); done

# 代码量（§14）：Swift / Kotlin / Dart / TS / JS / WXML / WXSS，
# 排除 node_modules、build 和生成的令牌文件（Tokens.kt、tokens.dart、tokens.ts、小程序 tokens/）；
# iOS 的 Tokens.swift 是手写的，计入。
```
