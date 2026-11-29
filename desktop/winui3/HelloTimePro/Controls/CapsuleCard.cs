// ============================================================
// 胶囊卡片（广场 / 首页）：顶部一条小天幕——未开启是夜空 + 地平线下的太阳（高度 = 封存进度），
// 3 小时内到期开始泛白、倒计时变暖；已开启是日出后的晨光。悬停时卡片轻抬，一团高光跟着光标走。
// 每秒随共享时钟刷新倒计时；过了开启时刻当场「启封」。
// ============================================================

using HelloTime.Core;
using HelloTimePro.Services;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Hosting;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Shapes;
using Windows.UI;

namespace HelloTimePro.Controls;

/// 全应用共用的秒表（UI 线程上的 DispatcherQueueTimer）
public static class Clock
{
    private static DispatcherQueueTimer? _timer;
    private static event Action? _tick;

    public static event Action Tick
    {
        add
        {
            _tick += value;
            if (_timer is null)
            {
                _timer = DispatcherQueue.GetForCurrentThread().CreateTimer();
                _timer.Interval = TimeSpan.FromSeconds(1);
                _timer.Tick += (_, _) => _tick?.Invoke();
                _timer.Start();
            }
        }
        remove => _tick -= value;
    }
}

public sealed partial class CapsuleCard : UserControl
{
    private readonly SkyView _sky = new() { Height = 92, SunSize = 28, CornerRadius = new CornerRadius(0) };
    private readonly StackPanel _badges = new() { Orientation = Orientation.Horizontal, Spacing = 4, Margin = new Thickness(10, 8, 0, 0), VerticalAlignment = VerticalAlignment.Top, HorizontalAlignment = HorizontalAlignment.Left };
    private readonly TextBlock _title = new() { FontSize = 15, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, TextTrimming = TextTrimming.CharacterEllipsis, Margin = new Thickness(0, 2, 0, 4) };
    private readonly StackPanel _who = new() { Orientation = Orientation.Horizontal, Spacing = 6 };
    private readonly TextBlock _preview = new() { Style = Ui.Style("TextSecondary"), FontSize = 13, MaxLines = 2, TextTrimming = TextTrimming.CharacterEllipsis, Margin = new Thickness(0, 8, 0, 0), MinHeight = 40, LineHeight = 21 };
    private readonly StackPanel _cd = new() { Orientation = Orientation.Horizontal, Spacing = 4, Margin = new Thickness(0, 10, 0, 0) };
    private readonly TextBlock _cdNum = new() { FontSize = 16, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold };
    private readonly TextBlock _foot = new() { FontSize = 12 };
    private readonly TextBlock _fav = new() { FontSize = 12, Style = Ui.Style("TextTertiary") };
    private readonly FontIcon _heart = new() { Glyph = Glyph.Heart, FontSize = 12 };
    private readonly Ellipse _light = new() { Width = 320, Height = 240, IsHitTestVisible = false, Opacity = 0, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top };
    private readonly Border _frame;
    private CapsuleListItem? _item;
    private bool? _openedShown;

    public int Rank { get; set; }
    public bool Mine { get; set; }
    public int Index { get; set; }

    public CapsuleListItem? Item
    {
        get => _item;
        set { _item = value; _openedShown = null; Render(); }
    }

    public CapsuleCard()
    {
        var body = new StackPanel { Padding = new Thickness(14, 10, 14, 12) };
        body.Children.Add(_title);
        body.Children.Add(_who);
        body.Children.Add(_preview);
        _cd.Children.Add(_cdNum);
        _cd.Children.Add(new TextBlock { Text = "后开启", FontSize = 13, Style = Ui.Style("TextSecondary"), VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, 0, 1) });
        body.Children.Add(_cd);
        var foot = new Grid { Margin = new Thickness(0, 10, 0, 0) };
        foot.Children.Add(_foot);
        var favs = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 4, HorizontalAlignment = HorizontalAlignment.Right };
        favs.Children.Add(_heart);
        favs.Children.Add(_fav);
        foot.Children.Add(favs);
        body.Children.Add(foot);

        var stack = new StackPanel();
        var top = new Grid();
        top.Children.Add(_sky);
        top.Children.Add(_badges);
        stack.Children.Add(top);
        stack.Children.Add(body);

        var root = new Grid();
        root.Children.Add(stack);
        root.Children.Add(_light);
        _light.Fill = new RadialGradientBrush
        {
            GradientStops =
            {
                new GradientStop { Offset = 0, Color = Color.FromArgb(28, 255, 255, 255) },
                new GradientStop { Offset = 1, Color = Color.FromArgb(0, 255, 255, 255) },
            },
        };
        _frame = new Border { Style = Ui.Style("CardBorder"), Child = root };
        _frame.SizeChanged += (_, e) => SkyView.RoundClip(_frame, e.NewSize, 8);
        Content = _frame;

        PointerEntered += (_, _) => Hover(true);
        PointerExited += (_, _) => Hover(false);
        PointerMoved += (_, e) =>
        {
            var p = e.GetCurrentPoint(_frame).Position;
            _light.Margin = new Thickness(p.X - 160, p.Y - 120, 0, 0);
        };
        Tapped += (_, _) => { if (_item is not null) AppModel.Shared.OpenCapsule(_item.Code); };
        IsTabStop = true;
        UseSystemFocusVisuals = true;
        KeyDown += (_, e) =>
        {
            if (e.Key is Windows.System.VirtualKey.Enter or Windows.System.VirtualKey.Space && _item is not null)
                AppModel.Shared.OpenCapsule(_item.Code);
        };
        Loaded += (_, _) => { Clock.Tick += Render; Enter(); };
        Unloaded += (_, _) => Clock.Tick -= Render;
    }

    /// 进场：自下而上淡入，按序号错开（Composition 隐式动画）
    private void Enter()
    {
        if (Motion.Reduced) return;
        var v = ElementCompositionPreview.GetElementVisual(this);
        var c = v.Compositor;
        Motion.EnableTranslation(this);
        var delay = TimeSpan.FromMilliseconds(Math.Min(Index, 12) * 40);
        var op = c.CreateScalarKeyFrameAnimation();
        op.InsertKeyFrame(0, 0);
        op.InsertKeyFrame(1, 1, Motion.Decelerate(c));
        op.Duration = TimeSpan.FromMilliseconds(450);
        op.DelayTime = delay;
        op.DelayBehavior = Microsoft.UI.Composition.AnimationDelayBehavior.SetInitialValueBeforeDelay;
        var tr = c.CreateVector3KeyFrameAnimation();
        tr.InsertKeyFrame(0, new System.Numerics.Vector3(0, 24, 0));
        tr.InsertKeyFrame(1, System.Numerics.Vector3.Zero, Motion.Decelerate(c));
        tr.Duration = TimeSpan.FromMilliseconds(450);
        tr.DelayTime = delay;
        tr.DelayBehavior = Microsoft.UI.Composition.AnimationDelayBehavior.SetInitialValueBeforeDelay;
        v.StartAnimation("Opacity", op);
        v.StartAnimation("Translation", tr);
    }

    private void Hover(bool on)
    {
        _light.Opacity = on ? 1 : 0;
        if (Motion.Reduced) return;
        var v = ElementCompositionPreview.GetElementVisual(this);
        Motion.EnableTranslation(this);
        var a = v.Compositor.CreateVector3KeyFrameAnimation();
        a.InsertKeyFrame(1, new System.Numerics.Vector3(0, on ? -2 : 0, 0), Motion.Decelerate(v.Compositor));
        a.Duration = TimeSpan.FromMilliseconds(200);
        v.StartAnimation("Translation", a);
    }

    private void Render()
    {
        if (_item is not { } c) return;
        var now = DateTimeOffset.Now;
        bool opened = c.IsOpened || c.OpenAt <= now;
        bool near = !opened && (c.OpenAt - now).TotalHours < 3;

        _sky.Progress = opened ? 1 : Fmt.Progress(c.CreatedAt, c.OpenAt, now);
        _sky.Dawn = opened ? 1 : near ? 0.25 : 0;

        if (_openedShown != opened)
        {
            _openedShown = opened;
            _badges.Children.Clear();
            _badges.Children.Add(Ui.Badge(opened ? "已开启" : "封存中", opened ? BadgeKind.Dawn : BadgeKind.Night));
            if (Rank > 0) _badges.Children.Add(Ui.Badge($"热度 No.{Rank}", BadgeKind.Hot));
            if (!c.InPlaza) _badges.Children.Add(Ui.Badge("未公开"));

            _title.Text = c.Title;
            _who.Children.Clear();
            _who.Children.Add(new AvatarView { AvatarId = c.Creator.AvatarId, Size = 18 });
            _who.Children.Add(new TextBlock { Text = c.Creator.Nickname, FontSize = 12, Style = Ui.Style("TextSecondary"), VerticalAlignment = VerticalAlignment.Center });
            if (Mine) _who.Children.Add(Ui.Badge("我", BadgeKind.Mine));

            _preview.Visibility = opened ? Visibility.Visible : Visibility.Collapsed;
            _preview.Text = (c.ContentPreview ?? "").Replace('\n', ' ');
            _cd.Visibility = opened ? Visibility.Collapsed : Visibility.Visible;
            _foot.Text = opened ? $"{Fmt.Date(c.OpenAt)} 开启" : $"封存于 {Fmt.Date(c.CreatedAt)}";
            _foot.Style = Ui.Style(opened ? "TextWarm" : "TextTertiary");
            _foot.FontWeight = opened ? Microsoft.UI.Text.FontWeights.SemiBold : Microsoft.UI.Text.FontWeights.Normal;
        }

        _fav.Text = c.FavoriteCount.ToString();
        _heart.Glyph = c.FavoritedByMe ? Glyph.HeartFill : Glyph.Heart;
        _heart.Style = Ui.Style(c.FavoritedByMe ? "HeartIcon" : "NightIcon");
        if (!c.FavoritedByMe) _heart.Opacity = 0.6; else _heart.Opacity = 1;

        if (!opened)
        {
            _cdNum.Text = Fmt.CdShort(c.OpenAt, now);
            _cdNum.Style = Ui.Style(near ? "TextWarm" : "TextNight");
            _cdNum.FontFamily = Ui.Font("DisplayFont");
        }
    }
}

/// 动效偏好：系统「动画效果」关闭或用户在应用里关掉时，招牌时刻都退为淡入淡出
public static class Motion
{
    /// HT_MOTION=full：无视系统设置、总是播放（远程桌面会话默认关掉「动画效果」，./run 开发时带上它才能在 RDP 里目视动效）；
    /// HT_MOTION=reduced：总是减少；其余跟随系统「动画效果」开关
    public static bool Reduced { get; } = Environment.GetEnvironmentVariable("HT_MOTION") switch
    {
        "full" => false,
        "reduced" => true,
        _ => !new Windows.UI.ViewManagement.UISettings().AnimationsEnabled,
    };

    /// 打开元素的 Translation 通道，并确保属性集里已有 Translation（否则对 "Translation.Y" 这类子通道做动画会报「找不到属性」）
    public static Microsoft.UI.Composition.Visual EnableTranslation(UIElement el)
    {
        ElementCompositionPreview.SetIsTranslationEnabled(el, true);
        var v = ElementCompositionPreview.GetElementVisual(el);
        if (v.Properties.TryGetVector3("Translation", out _) != Microsoft.UI.Composition.CompositionGetValueStatus.Succeeded)
            v.Properties.InsertVector3("Translation", System.Numerics.Vector3.Zero);
        return v;
    }

    public static Microsoft.UI.Composition.CompositionEasingFunction Decelerate(Microsoft.UI.Composition.Compositor c) =>
        c.CreateCubicBezierEasingFunction(new System.Numerics.Vector2(0, 0), new System.Numerics.Vector2(0, 1));   // Fluent 减速曲线
}
