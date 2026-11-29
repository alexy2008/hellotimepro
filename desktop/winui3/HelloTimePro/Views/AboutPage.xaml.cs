using System.ComponentModel;
using HelloTime.Core;
using HelloTimePro.Controls;
using HelloTimePro.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media.Imaging;
using Microsoft.UI.Xaml.Navigation;

namespace HelloTimePro.Views;

public sealed partial class AboutPage : Page
{
    private static AppModel M => AppModel.Shared;

    private static readonly Dictionary<string, string> RoleLabel = new()
    {
        ["language"] = "语言", ["framework"] = "框架", ["database"] = "数据库", ["orm"] = "ORM", ["runtime"] = "运行时",
        ["styling"] = "样式", ["build"] = "构建", ["state"] = "状态管理", ["ui"] = "界面", ["network"] = "网络",
    };

    /// 本实现（前端）的技术栈
    private static readonly StackItem[] FrontendStack =
    [
        new("language", "C#", "12 / .NET 8"),
        new("ui", "WinUI 3", "Windows App SDK 2.2"),
        new("state", "CommunityToolkit.Mvvm", "ObservableObject"),
        new("network", "HttpClient", "async/await"),
    ];

    /// 本实现的技术栈说明：篇幅与各后端 /health 的 stack.summary 相当（照 react-ts 关于页 FRONTEND_SUMMARY 的写法）
    private const string FrontendSummary =
        "基于 C# 12 + .NET 8 + WinUI 3（Windows App SDK）核心骨架，面向 Windows 11，界面用 XAML 与代码搭建，窗口底采用 Mica、浮层与信笺采用 Acrylic，导航是可收成图标窄栏的 NavigationView，设置页沿用 Win11 的 SettingsCard，封存、倒计时与开启等动效由 Composition API 编排，推窗是带透视的 Y 轴旋转。" +
        "工程拆成 HelloTime.Core 逻辑库与 WinUI 应用两层：模型、API 客户端、广场与「我的」等状态全部放在纯 net8.0 的类库里，用 CommunityToolkit.Mvvm 的 ObservableObject 源生成器实现属性通知，逻辑层可脱离界面、在 Mac 上单独测试。" +
        "网络层是 HttpClient 封装的客户端，统一解包响应信封，访问令牌过期时由共享任务单飞刷新并重放请求；登录凭据存 Windows 凭据保险箱（PasswordVault）。" +
        "原生能力方面接入了快捷键、任务栏跳转列表、通知区域图标与系统保存框导出，后端零改动，经 :9080 反代可随时切换任一后端。";

    private static readonly Dictionary<string, string> TechNote = new()
    {
        ["C#"] = ".NET 生态的核心，多范式静态语言", ["WinUI 3"] = "Windows 原生 UI 框架；Mica、Acrylic 与 Composition 动画都由它驱动",
        ["CommunityToolkit.Mvvm"] = "源生成器实现属性通知，状态类只写字段", ["HttpClient"] = ".NET 自带的 HTTP 客户端，async/await 调用",
        ["Python"] = "优雅、动态的通用语言，类型注解让大项目也安心", ["FastAPI"] = "基于 Starlette + Pydantic 的现代异步框架",
        ["PostgreSQL"] = "功能丰富的开源关系型数据库", ["SQLAlchemy"] = "Python 生态里最严谨的关系映射库",
        ["Java"] = "运行在 JVM 上的强类型语言，一次编写处处运行", ["Spring Boot"] = "Java 生态最主流的企业级框架，约定优于配置",
        ["Go"] = "简洁与并发是其核心的编译型语言", ["Gin"] = "Go 生态最流行的高性能 HTTP 框架",
        ["Bun"] = "把运行时、打包器、测试器合而为一的 JS 运行时", ["Elysia"] = "为 Bun 量身打造的类型安全框架",
        ["Node.js"] = "基于 V8 的服务端 JavaScript 运行时", ["NestJS"] = "Angular 风格的 Node.js 企业级框架",
        ["ASP.NET Core"] = "微软跨平台高性能 Web 框架", ["Vapor"] = "Swift 原生 Web 框架，类型安全且性能出色",
        ["Swift"] = "Apple 设计的现代安全语言", ["Rust"] = "没有 GC 的系统级语言，所有权模型保证内存安全",
        ["Axum"] = "基于 Tokio + Tower 的异步 Web 框架", ["C++"] = "零开销抽象的系统级语言", ["Drogon"] = "C++ 异步 HTTP 框架，性能极限选手",
        ["Kotlin"] = "JetBrains 打造的现代 JVM 语言", ["Ktor"] = "JetBrains 出品的 Kotlin 异步框架",
    };

    private static readonly Dictionary<string, string> Glyphs = new()
    {
        ["C#"] = Glyph.Code, ["WinUI 3"] = "", ["CommunityToolkit.Mvvm"] = "", ["HttpClient"] = Glyph.Globe,
        ["language"] = Glyph.Code, ["framework"] = "", ["database"] = Glyph.Database, ["orm"] = Glyph.Branch, ["runtime"] = Glyph.Cpu,
    };

    private static readonly (string Glyph, string Title, string Text)[] Feats =
    [
        (Glyph.Contact, "账号与头像", "邮箱注册即登录；十个内置头像，昵称全站唯一。"),
        (Glyph.Edit, "写一枚胶囊", "标题、正文、开启时间；没有头绪时，AI 给灵感，也能代笔。"),
        (Glyph.Hourglass, "倒计时与自动开启", "没到时间只显示倒计时；归零的那一刻，胶囊自己打开。"),
        (Glyph.Globe, "胶囊广场", "公开的胶囊陈列在这里，可搜索、筛选，按最新或最热排序。"),
        (Glyph.Heart, "收藏与「我的」", "收藏任何一枚胶囊，等它开启；在「我的」里管理写过的每一枚。"),
        (Glyph.Theme, "昼夜两色", "明暗两套配色，默认跟随系统，也可以手动切换。"),
    ];

    private static readonly (string, string)[] TenetList =
    [
        ("规范即唯一事实源", "业务契约放在 spec/ 下：OpenAPI、数据库 schema、设计令牌。代码只是规范的投影，有歧义先改规范。"),
        ("栈内地道", "Signals、组合式、Hooks、Runes、Compose……每个实现都用自己技术栈的惯用写法，而不是把同一份代码翻译十遍。"),
        ("外部一致", "无论内部怎么写，对外的路由、JSON 形状、错误码与界面必须一致——肉眼可比，才谈得上对比。"),
        ("黑盒验证", "契约用例与 UI 冒烟都从外部跑，不信任任何实现的自述；每个后端都要在 PostgreSQL 与 SQLite 上各过一遍。"),
    ];

    public AboutPage()
    {
        InitializeComponent();
        for (int i = 0; i < 3; i++) Features.ColumnDefinitions.Add(new ColumnDefinition());
        for (int i = 0; i < 2; i++) Features.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        for (int i = 0; i < Feats.Length; i++)
        {
            var (g, t, d) = Feats[i];
            var sp = new StackPanel { Spacing = 6 };
            sp.Children.Add(Ui.Icon(g, 20, "NightIcon"));
            sp.Children.Add(new TextBlock { Text = t, Style = Ui.Style("BodyStrongTextBlockStyle") });
            sp.Children.Add(new TextBlock { Text = d, Style = Ui.Style("TextSecondary") });
            var card = Ui.Card(sp);
            card.MinHeight = 120;
            Grid.SetColumn(card, i % 3);
            Grid.SetRow(card, i / 3);
            Features.Children.Add(card);
        }
        for (int i = 0; i < TenetList.Length; i++)
        {
            Tenets.ColumnDefinitions.Add(new ColumnDefinition());
            var sp = new StackPanel { Spacing = 4 };
            sp.Children.Add(new TextBlock { Text = TenetList[i].Item1, Style = Ui.Style("BodyStrongTextBlockStyle") });
            sp.Children.Add(new TextBlock { Text = TenetList[i].Item2, Style = Ui.Style("TextSecondary") });
            Grid.SetColumn(sp, i);
            Tenets.Children.Add(sp);
        }
    }

    protected override async void OnNavigatedTo(NavigationEventArgs e)
    {
        M.Health.PropertyChanged += OnHealth;
        Render();
        await M.Health.Check();
    }

    protected override void OnNavigatedFrom(NavigationEventArgs e) => M.Health.PropertyChanged -= OnHealth;

    private void OnHealth(object? s, PropertyChangedEventArgs e) => Render();

    private void Render()
    {
        bool offline = M.Health.Online == false;
        HealthDot.Style = Ui.Style(offline ? "OfflineDot" : "OnlineDot");
        HealthDot.Width = HealthDot.Height = 7;
        HealthText.Text = offline ? "后端离线 ·" : "后端在线 ·";
        Stacks.Children.Clear();
        var fe = StackCard("Frontend", "前端", "desktop/winui3", FrontendStack, FrontendSummary);
        Stacks.Children.Add(fe);
        UIElement be;
        if (M.Health.Health is { } h && !offline)
            be = StackCard("Backend", $"后端 · {M.Health.BackendName ?? "后端"}", h.Stack.Kind, h.Stack.Items, h.Stack.Summary);
        else
        {
            var sp = new StackPanel { Spacing = 6 };
            sp.Children.Add(new TextBlock { Text = "BACKEND", Style = Ui.Style("Eyebrow") });
            sp.Children.Add(new TextBlock { Text = "后端离线", Style = Ui.Style("SubtitleTextBlockStyle") });
            sp.Children.Add(new TextBlock { Text = $"没能连上 {M.Api.BaseUrl}，确认服务已启动后会自动恢复。", Style = Ui.Style("TextSecondary") });
            var b = new Button { Content = "重试" };
            b.Click += async (_, _) => await M.Health.Check();
            sp.Children.Add(b);
            be = Ui.Card(sp, 18);
        }
        Grid.SetColumn((FrameworkElement)be, 1);
        Stacks.Children.Add(be);
    }

    private static Border StackCard(string en, string kind, string path, IEnumerable<StackItem> items, string lead)
    {
        var sp = new StackPanel();
        sp.Children.Add(new TextBlock { Text = en.ToUpperInvariant(), Style = Ui.Style("Eyebrow") });
        var head = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, Margin = new Thickness(0, 2, 0, 0) };
        head.Children.Add(new TextBlock { Text = kind, Style = Ui.Style("BodyStrongTextBlockStyle"), FontSize = 16 });
        head.Children.Add(new TextBlock { Text = path, Style = Ui.Style("Mono"), FontSize = 12, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, 0, 2) });
        sp.Children.Add(head);
        // 正文是要读的：14px、行距放宽、不截断
        sp.Children.Add(new TextBlock { Text = lead, FontSize = 14, LineHeight = 24, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 10, 0, 10), Opacity = 0.9 });
        foreach (var it in items)
        {
            sp.Children.Add(new Microsoft.UI.Xaml.Shapes.Rectangle { Style = Ui.Style("DividerLine") });
            var row = new Grid { ColumnSpacing = 10, Padding = new Thickness(0, 7, 0, 7) };
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            row.ColumnDefinitions.Add(new ColumnDefinition());
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            row.Children.Add(TechIcon(it));
            var mid = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            var name = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
            name.Children.Add(new TextBlock { Text = it.Name, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold });
            if (it.Version is { } v) name.Children.Add(new TextBlock { Text = v, Style = Ui.Style("Mono"), FontSize = 11, VerticalAlignment = VerticalAlignment.Center });
            mid.Children.Add(name);
            if (TechNote.TryGetValue(it.Name, out var note)) mid.Children.Add(new TextBlock { Text = note, Style = Ui.Style("TextTertiary"), FontSize = 12 });
            Grid.SetColumn(mid, 1);
            row.Children.Add(mid);
            var role = new TextBlock { Text = RoleLabel.GetValueOrDefault(it.Role, it.Role), Style = Ui.Style("TextTertiary"), FontSize = 12, VerticalAlignment = VerticalAlignment.Center };
            Grid.SetColumn(role, 2);
            row.Children.Add(role);
            sp.Children.Add(row);
        }
        return Ui.Card(sp, 18);
    }

    /// 技术栈图标：后端给了 iconUrl 就用（SVG，SvgImageSource 原生渲染），否则用 Segoe Fluent 字形
    private static FrameworkElement TechIcon(StackItem it)
    {
        var box = new Border { Width = 28, Height = 28, CornerRadius = new CornerRadius(6), Style = Ui.Style("SubtleBox") };
        if (it.IconUrl is { } url && Uri.TryCreate(M.Api.BaseUrl, url, out var abs))
            box.Child = new Image { Source = new SvgImageSource(abs) { RasterizePixelWidth = 40, RasterizePixelHeight = 40 }, Margin = new Thickness(4) };
        else
            box.Child = Ui.Icon(Glyphs.GetValueOrDefault(it.Name) ?? Glyphs.GetValueOrDefault(it.Role) ?? "", 14, "NightIcon");
        return box;
    }
}
