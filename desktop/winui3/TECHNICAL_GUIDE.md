# WinUI 3 原生桌面端 · 技术指南

## 1. 结构

```
desktop/winui3/
  HelloTime.Core/          逻辑层（纯 net8.0，不依赖 WinUI，Mac 上可编译、单测）
    Models.cs              2.0 契约的模型（record）、ApiError、JSON 选项
    ApiClient.cs           HttpClient 封装：解信封、带令牌、401 单飞刷新并重放
    TokenStores.cs         ITokenStore + 内存 / 文件实现
    Stores.cs              Session / PlazaStore / MyListStore / MyStatsStore / CapsuleLoader / HealthMonitor
    CreateModel.cs         写一枚（草稿、边界、AI 代笔打字机、提交锁）+ CodeOpener（凭码开启）
    Fmt.cs                 时间与数字的说法、表单校验
    Export.cs              导出 JSON（保序、JSON.stringify 同款转义）/ Markdown
  HelloTime.Core.Tests/    xUnit，HttpMessageHandler 桩
  HelloTimePro/            WinUI 3 应用（非打包 exe）
    Program.cs             自定义 Main：单实例重定向（跳转列表再次启动 exe 时把参数转给已在运行的窗口）
    App.xaml(.cs)          启动、异常记录、启动参数
    MainWindow.xaml(.cs)   Mica、自绘标题栏、NavigationView、Frame、轻提示、快捷键
    Themes/Theme.xaml      语义色（夜 / 晨）与公共样式
    Controls/              SkyView（天幕）、CapsuleCard、CardGrid、CodeInput、HorizonDial（地平线拨盘）、AvatarView、MeHeader、Tween…
    Views/                 首页、广场、详情、开启、写一枚、我创建的 / 我收藏的、账号设置、关于
    Services/              AppModel（单例）、Dialogs、Exporter、TrayService、JumpListService、VaultTokenStore、Prefs、SnapshotTour
  prototype/               视觉方案原型（HTML）
  build / run / test       远程构建、远端运行、本机单测
```

状态类继承 CommunityToolkit.Mvvm 的 `ObservableObject`，字段加 `[ObservableProperty]` 由源生成器生成属性与通知。页面在 `OnNavigatedTo` 订阅 `PropertyChanged`、`OnNavigatedFrom` 退订。所有 await 都在 UI 线程上发起，续体回到 UI 线程（`DispatcherQueueSynchronizationContext`），状态直接驱动界面；ApiClient 内部一律 `ConfigureAwait(false)`。

## 2. 与 React 参考前端的对应

| react-ts | 这里 |
|---|---|
| `api/client.ts`（模块级 `refreshing` Promise 单飞） | `ApiClient`：一把锁守着共享的 `Task<string?>`，并发 401 都 await 同一个刷新 |
| `stores/auth.ts` / `stores/plaza.ts` | `Session` / `PlazaStore`（序号防旧请求覆盖新结果） |
| `hooks/useCapsule.ts`（归零后等服务端确认） | `CapsuleLoader.AwaitOpened`：1s、2s…最多 5s 退避，404 停 |
| `hooks/useAccount.tsx` 的 `useMyList` | `MyListStore`：下一页按实际条数推算，边界页重读去重 |
| `hooks/useCreateCapsule.ts` | `CreateModel`：只清提交的那份草稿；用户一动手就打断 AI 打字机 |
| `hooks/useCodeOpen.ts` | `CodeOpener` |

## 3. 视觉与动效的做法

- **天幕 `SkyView`**：夜空渐变 + 晨光层 + 地平线暖光 + 太阳（带光晕）+ 地面 + 可选窗棂。`Progress` 决定太阳在地平线下抬到多高、暖光多亮；`Dawn` 是晨光层不透明度；`Risen` 单独控制太阳升起（最后一小时天先亮、太阳仍压在地平线上，开启时才升起）。明暗各一套颜色，`ActualThemeChanged` 时重建。圆角裁剪用 Composition 的圆角矩形几何裁剪。
- **开启**（详情页，约 3 秒，点一下跳过）：倒计时淡出 → 逐帧补间把 `Dawn` / `Risen` 拉到 1（日出要重新排版太阳位置，交给 `CompositionTarget.Rendering`）→ 光芒楔形以 Composition 动画淡入并旋转 25° → 两扇窗用 Composition 绕外侧边沿 `RotationAxis = Y` 转 78°，父容器的 `TransformMatrix` 带透视（M34 = −1/1400），转起来近大远小 → 晨光信笺放大淡入，正文逐段上滑显现。
- **封存**：信笺从上方落进一扇小窗并缩小 → 两扇窗合上 → 日落（`Dawn` / `Progress` 回落）→ 强调色的锁从大到小扣上 → 回执 `ContentDialog`，胶囊码字符滚动后定格。
- **地平线拨盘 `HorizonDial`**：半圆弧，左地平线 = 1 分钟后，天顶附近 = 1 年，右地平线 = 10 年后；相邻锚点间按对数插值（与 SwiftUI 刻度尺同一套锚点）。弧线渐变用绝对坐标铺，颜色随角度固定（黄昏 → 深夜）。整刻度附近磁吸并 `ElementSoundPlayer.Play`；方向键 / 滚轮一小格，PageUp / PageDown 一个锚点。
- **卡片**：Composition 隐式进场（按序号错开 40ms 上滑淡入）、悬停上抬 2px，一团径向高光跟着光标（原型里写的 PointLight 换成了这个：XAML 元素用 Composition 光照要走 `XamlLight` 子类，收益不大）。
- **收藏**：心形 Composition 缩放关键帧（先缩后弹）+ 8 个小点向外散开。（原型写的 `AnimatedIcon` 只有系统自带的几个动画源，没有心形，故改成这样。）
- **颜色走样式**：代码里拼的元素一律用 `Theme.xaml` 里写了 `ThemeResource` 的样式取色。在代码里直接取 `Application.Current.Resources["…Brush"]` 拿到的是应用级明暗的画刷，用户在 app 里手动切换明暗后不会跟着变。
- **减少动态效果**：`Motion.Reduced` 跟随系统「动画效果」开关（`UISettings.AnimationsEnabled`），可用 `HT_MOTION=full|reduced` 覆盖；打开时所有招牌时刻直接到终态。

## 4. 原生能力

| 能力 | 做法 |
|---|---|
| 窗口材质 | `MicaBackdrop`；对话框、浮层、信笺用 Acrylic |
| 标题栏 | `ExtendsContentIntoTitleBar` + 自绘返回键 / 图标 / 名称，系统三键颜色随明暗改 `AppWindow.TitleBar` |
| 导航 | `NavigationView` 左侧模式，汉堡按钮收成 48px 窄栏；收起状态存 `prefs.json`；窄栏时给每项挂 ToolTip；选中项的竖条指示器在 `Theme.xaml` 里设为透明，只留底色 + 强调色图标 |
| 快捷键 | `KeyboardAccelerator`：Ctrl+N 写一枚、Ctrl+O 开启胶囊、Ctrl+E 导出 |
| 跳转列表 | 非打包 exe 用不了 `Windows.UI.StartScreen.JumpList`，直接走 Shell COM 接口 `ICustomDestinationList` + `IShellLinkW`（标题经 `IPropertyStore` 写 `PKEY_Title`）；`SetCurrentProcessExplicitAppUserModelID` 与之对齐 |
| 单实例 | `AppInstance.FindOrRegisterForKey`，第二个实例用 `RedirectActivationToAsync` 把参数转给主实例后退出 |
| 托盘 | H.NotifyIcon.WinUI（2.3.2，2.4 起只支持 net10）：左键打开主窗口；右键原生弹出菜单，每次右键前按最新数据重建 |
| 登录凭据 | `PasswordVault`；不可用时退到应用数据目录 |
| 导出 | `FileSavePicker`（`InitializeWithWindow` 交窗口句柄）；PNG 是把卡片挂到离屏 Canvas，`RenderTargetBitmap` 按 2 倍像素渲染后 `BitmapEncoder` 编码 |

## 5. 截图巡检（仅 Debug 构建）

```bash
HT_SNAPSHOT_DIR=/tmp/shots HT_SNAPSHOT_EMAIL=<演示邮箱> HT_SNAPSHOT_PASSWORD=<演示密码> \
HT_SNAPSHOT_APPEARANCE=dark HT_SNAPSHOT_WRITE=1 ./run
```

- `./run` 把这些变量写成远端用户级环境变量，app 启动后走一遍各页面，每页用 `RenderTargetBitmap` 渲染自己的窗口内容存 PNG（不截屏幕），走完自己退出；`./run` 把远端 `%LOCALAPPDATA%\HelloTime Pro\shots` 打包拉回本机，再把这些变量（含密码）从远端清掉。
- 演示账号见 `spec/db/seed_demo.py`，密码只经环境变量传，不要写进命令历史或文档。
- `HT_SNAPSHOT_WRITE=1`：封存一枚 70 秒后开启的私密胶囊 → 封存动画与回执 → 最后一分钟 → 到点自动开启 → 删除。
- Mica 渲染不进位图，巡检时窗口底垫一层接近 Mica 的实色；对话框在弹出层里，用 `VisualTreeHelper.GetOpenPopupsForXamlRoot` 单独渲染。
- `tour.log` 里有每步的时间戳；账号设置页会额外打印一份元素宽度与位置，用来排查版面。

## 6. 踩过的坑

- **CS1705 WinRT.Runtime 版本**：SettingsControls 与 H.NotifyIcon 用 CsWinRT 2.2 编译，SDK 投影 `10.0.26100.38` 自带 2.1。显式引用 `Microsoft.Windows.CsWinRT` 会触发投影生成（要完整 Windows SDK 的 Platform.xml）；正确做法是把 `WindowsSdkPackageVersion` 抬到 `10.0.26100.57`。
- **`AppWindow.Resize` 用的是物理像素**：200% 缩放的屏上要乘 `GetDpiForWindow / 96`，否则窗口只有一半大。
- **Composition 子通道动画**：对 `"Translation.Y"` 做动画或 `StopAnimation` 前，属性集里必须已有 `Translation`（`SetIsTranslationEnabled` 之后再 `Properties.InsertVector3("Translation", …)`），否则抛「找不到属性」。统一走 `Motion.EnableTranslation`。
- **XAML 的 Opacity 与 Composition 的 Opacity 是两层**：元素的 `Opacity = 0` 之后，再对 Visual 做不透明度动画拉不回来；要隐藏后再淡入，只动 Visual 那一层。
- **远程桌面关动画**：RDP 会话里 `UISettings.AnimationsEnabled` 为 false，见上文 `HT_MOTION`。
- **类型重名**：`Path`（`System.IO` 与 `Shapes`）、`Colors`（`Microsoft.UI` 与 `Windows.UI`）要别名；导航枚举不能叫 `Page`（与 `Microsoft.UI.Xaml.Controls.Page` 冲突），这里叫 `Section`。
- **`Border` 是密封类**：出图卡片用工厂方法拼。
- **XamlCompiler WMC9999（空引用）**：通常是 C# 层的编译错误或程序集加载失败连锁出来的，先修 CS 错误。
- **页面居中的 MaxWidth 面板**：账号设置页里，`ScrollViewer` 里 MaxWidth 小于视口的 StackPanel 被安排在比视口还宽的区域里居中，右侧被裁掉；改成左对齐（与 Win11 设置页一致）。
- 远程构建通用的坑（RID + self-contained、macOS tar 的 `._*` 文件、`cmd /c` 多层引号用 `-EncodedCommand`）见脚本注释。
