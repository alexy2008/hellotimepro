// ============================================================
// 胶囊详情：倒计时 → 开启 → 晨光里的信。对照 react-ts 的 hooks/useCapsule.ts、swiftui 的 DetailView.swift。
// - 倒计时每秒刷新，数字上下滑入；最后 1 小时天幕由深蓝渐变到黎明，倒计时变暖
// - 归零自动开启：以服务端 isOpened 为准（CapsuleLoader.AwaitOpened）
// - 开启约 3 秒，可点击跳过：太阳越过地平线 → 光芒旋转扩散 → 两扇窗以 Y 轴向外推开（透视 3D）→ 晨光信笺浮出，正文逐行显现
//   推窗与光芒用 Composition 动画（RotationAxis + 父级透视矩阵）；日出驱动天幕的布局量，用逐帧补间
// - 减少动态效果时直接到终态
// ============================================================

using System.Numerics;
using HelloTime.Core;
using HelloTimePro.Controls;
using HelloTimePro.Services;
using Microsoft.UI.Composition;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Hosting;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Navigation;
using Microsoft.UI.Xaml.Shapes;
using Windows.Foundation;
using Windows.UI;

namespace HelloTimePro.Views;

public sealed record DetailArgs(string Code, bool Play);

public sealed partial class DetailPage : Page
{
    private enum Phase { Loading, Sealed, Opening, Opened }

    private static AppModel M => AppModel.Shared;
    public DetailArgs Args { get; private set; } = new("", false);
    private CapsuleLoader _loader = null!;
    private Phase _phase = Phase.Loading;
    private CancellationTokenSource _life = new();
    private CancellationTokenSource? _opening;
    private readonly TextBlock[] _digits = new TextBlock[4];
    private readonly List<FrameworkElement> _lines = [];
    private bool _favBusy;

    public DetailPage()
    {
        InitializeComponent();
        BuildDigits();
        Stage.SizeChanged += (_, e) => LayoutStage(e.NewSize);
        ActualThemeChanged += (_, _) => PaintStageText();
    }

    // ---------- 生命周期 ----------

    protected override async void OnNavigatedTo(NavigationEventArgs e)
    {
        Args = (DetailArgs)e.Parameter;
        _life = new CancellationTokenSource();
        M.ViewingCode = Args.Code;
        _loader = new CapsuleLoader(Args.Code, M.Api);
        Crumb.ItemsSource = new[] { M.Section.Title(), "…" };
        StateHost.Content = new ProgressRing { IsActive = true };
        await _loader.Load();
        if (_life.IsCancellationRequested) return;
        Show();
    }

    protected override void OnNavigatedFrom(NavigationEventArgs e)
    {
        _life.Cancel();
        _opening?.Cancel();
        Clock.Tick -= Tick;
        if (M.ViewingCode == Args.Code) M.ViewingCode = null;
    }

    private void Show()
    {
        switch (_loader.Status)
        {
            case LoadStatus.Missing:
                Main.Visibility = Visibility.Collapsed;
                StateHost.Content = Ui.Empty("找不到这枚胶囊", "这枚胶囊不存在。也许是码抄错了一位，也许它已经被作者删除了。", "换个码试试", () => M.Go(Section.Open));
                return;
            case LoadStatus.Error:
                Main.Visibility = Visibility.Collapsed;
                StateHost.Content = Ui.Empty("暂时无法加载这枚胶囊", "请稍后重试。", "重试", async () =>
                {
                    StateHost.Content = new ProgressRing { IsActive = true };
                    await _loader.Load();
                    Show();
                });
                return;
        }
        var c = _loader.Capsule!;
        StateHost.Content = null;
        Main.Visibility = Visibility.Visible;
        Crumb.ItemsSource = new[] { M.Section.Title(), c.Title };
        RenderSide(c);
        PaintStageText();
        if (c.IsOpened)
        {
            FillLetter(c);
            if (Args.Play && !Motion.Reduced) _ = StartOpening(fetch: false); else Finish();
        }
        else
        {
            _phase = Phase.Sealed;
            Clock.Tick += Tick;
            Tick();
        }
    }

    // ---------- 右侧 ----------

    private void RenderSide(CapsuleDetail c)
    {
        Badges.Children.Clear();
        Badges.Children.Add(Ui.Badge(c.IsOpened ? "已开启" : "封存中", c.IsOpened ? BadgeKind.Dawn : BadgeKind.Night));
        Badges.Children.Add(Ui.Badge(c.InPlaza ? "广场公开" : "仅凭码可见"));
        Title.Text = c.Title;
        WhoAvatar.AvatarId = c.Creator.AvatarId;
        WhoName.Text = c.Creator.Nickname;
        Created.Text = Fmt.Full(c.CreatedAt);
        Opens.Text = Fmt.Full(c.OpenAt);
        Slept.Text = Fmt.Span(c.OpenAt - c.CreatedAt);
        Code.Text = c.Code;
        PlazaNote.Visibility = c.InPlaza ? Visibility.Collapsed : Visibility.Visible;
        RenderFav(c);
    }

    private void RenderFav(CapsuleDetail c)
    {
        FavIcon.Glyph = c.FavoritedByMe ? Glyph.HeartFill : Glyph.Heart;
        if (c.FavoritedByMe) FavIcon.Style = Ui.Style("HeartIcon"); else FavIcon.ClearValue(FrameworkElement.StyleProperty);
        FavLabel.Text = c.FavoritedByMe ? "已收藏" : "收藏";
        FavCount.Text = c.FavoriteCount.ToString();
    }

    private void OnCopy(object sender, RoutedEventArgs e) => M.Copy(Args.Code);
    private void OnExport(object sender, RoutedEventArgs e) => M.RequestExport();

    private void OnCrumb(BreadcrumbBar sender, BreadcrumbBarItemClickedEventArgs args)
    {
        if (args.Index == 0) App.Main!.GoBack();
    }

    private async void OnFav(object sender, RoutedEventArgs e)
    {
        if (_loader.Capsule is not { } c || _favBusy) return;
        if (!M.Session.IsLoggedIn)
        {
            await Dialogs.LoginPrompt("登录后才能收藏", "收藏的胶囊会出现在「我收藏的」里——等它启封的那天，你不会错过。");
            return;
        }
        _favBusy = true;
        FavButton.IsEnabled = false;
        try
        {
            CapsuleDetail next;
            if (c.FavoritedByMe)
            {
                await M.Api.Unfavorite(c.Id);
                next = c with { FavoritedByMe = false, FavoriteCount = Math.Max(0, c.FavoriteCount - 1) };
            }
            else
            {
                var r = await M.Api.Favorite(c.Id);
                next = c with { FavoritedByMe = true, FavoriteCount = r.FavoriteCount };
                HeartPop();
            }
            _loader.Set(next);
            RenderFav(next);
            M.Plaza.PatchFavorited(c.Id, next.FavoritedByMe, next.FavoriteCount);
        }
        catch (Exception ex)
        {
            M.Say(ApiError.MessageOf(ex, "操作失败，请稍后再试"));
        }
        finally
        {
            _favBusy = false;
            FavButton.IsEnabled = true;
        }
    }

    /// 收藏：心形先缩后弹（Composition 关键帧），一圈小粒子向外散开
    private void HeartPop()
    {
        if (Motion.Reduced) return;
        var v = ElementCompositionPreview.GetElementVisual(FavIcon);
        var comp = v.Compositor;
        v.CenterPoint = new Vector3((float)FavIcon.ActualWidth / 2, (float)FavIcon.ActualHeight / 2, 0);
        var a = comp.CreateVector3KeyFrameAnimation();
        a.InsertKeyFrame(0.3f, new Vector3(0.7f, 0.7f, 1));
        a.InsertKeyFrame(0.65f, new Vector3(1.3f, 1.3f, 1));
        a.InsertKeyFrame(1, Vector3.One);
        a.Duration = TimeSpan.FromMilliseconds(500);
        v.StartAnimation("Scale", a);

        Sparks.Children.Clear();
        for (int i = 0; i < 8; i++)
        {
            var dot = new Ellipse { Width = 5, Height = 5, Fill = new SolidColorBrush(Color.FromArgb(255, 255, 107, 136)) };
            Canvas.SetLeft(dot, -2.5);
            Canvas.SetTop(dot, -2.5);
            Sparks.Children.Add(dot);
            var dv = ElementCompositionPreview.GetElementVisual(dot);
            Motion.EnableTranslation(dot);
            double ang = i / 8.0 * Math.PI * 2;
            var t = comp.CreateVector3KeyFrameAnimation();
            t.InsertKeyFrame(1, new Vector3((float)(Math.Cos(ang) * 22), (float)(Math.Sin(ang) * 22), 0), Motion.Decelerate(comp));
            t.Duration = TimeSpan.FromMilliseconds(600);
            var o = comp.CreateScalarKeyFrameAnimation();
            o.InsertKeyFrame(1, 0);
            o.Duration = TimeSpan.FromMilliseconds(600);
            dv.StartAnimation("Translation", t);
            dv.StartAnimation("Opacity", o);
        }
    }

    // ---------- 夜窗 ----------

    private void BuildDigits()
    {
        string[] units = ["天", "时", "分", "秒"];
        for (int i = 0; i < 4; i++)
        {
            if (i > 0) Digits.Children.Add(new TextBlock { Text = ":", FontSize = 46, FontWeight = Microsoft.UI.Text.FontWeights.ExtraLight, Opacity = 0.45, FontFamily = Ui.Font("DisplayFont") });
            var num = new TextBlock { FontSize = 56, FontWeight = Microsoft.UI.Text.FontWeights.Light, FontFamily = Ui.Font("DisplayFont"), HorizontalAlignment = HorizontalAlignment.Center };
            var g = new StackPanel { Spacing = 2 };
            g.Children.Add(num);
            g.Children.Add(new TextBlock { Text = units[i], FontSize = 12, Opacity = 0.7, HorizontalAlignment = HorizontalAlignment.Center });
            Digits.Children.Add(g);
            _digits[i] = num;
        }
    }

    private bool StageDark => Stage.ActualTheme != ElementTheme.Light;

    private void PaintStageText()
    {
        bool near = _phase == Phase.Sealed && _loader?.Capsule is { } c && (c.OpenAt - DateTimeOffset.Now).TotalHours < 1;
        // 最后一小时转暖：深色天幕上用浅金，浅色（已泛白的黎明）上用深琥珀，保证对比度
        var ink = near
            ? (StageDark ? Color.FromArgb(255, 255, 217, 163) : Color.FromArgb(255, 154, 78, 5))
            : StageDark ? Color.FromArgb(255, 255, 255, 255) : Color.FromArgb(255, 19, 35, 61);
        var brush = new SolidColorBrush(ink);
        foreach (var el in Digits.Children.OfType<FrameworkElement>())
        {
            if (el is TextBlock t) t.Foreground = brush;
            if (el is StackPanel sp) foreach (var tb in sp.Children.OfType<TextBlock>()) tb.Foreground = brush;
        }
        CdTitle.Foreground = CdCap.Foreground = new SolidColorBrush(StageDark ? Color.FromArgb(255, 255, 255, 255) : Color.FromArgb(255, 29, 45, 71));
        foreach (var b in new[] { CasementL, CasementR })
            b.BorderBrush = new SolidColorBrush(StageDark ? Color.FromArgb(46, 255, 255, 255) : Color.FromArgb(70, 255, 255, 255));
    }

    private void LayoutStage(Size size)
    {
        CdWrap.Margin = new Thickness(0, size.Height * 0.14, 0, 0);
        SkyView.RoundClip(Stage, size, 8);
        // 光芒：以太阳为圆心的一圈楔形，外圈渐隐
        double r = 450;
        var geo = new GeometryGroup();
        for (double a = 183; a < 357; a += 12)   // 只画地平线以上的半圈（屏幕坐标 y 向下，180°–360° 在上方）
        {
            double a1 = a * Math.PI / 180, a2 = (a + 4) * Math.PI / 180;
            var fig = new PathFigure { StartPoint = new Point(r, r), IsClosed = true };
            fig.Segments.Add(new LineSegment { Point = new Point(r + r * Math.Cos(a1), r + r * Math.Sin(a1)) });
            fig.Segments.Add(new LineSegment { Point = new Point(r + r * Math.Cos(a2), r + r * Math.Sin(a2)) });
            var pg = new PathGeometry();
            pg.Figures.Add(fig);
            geo.Children.Add(pg);
        }
        Rays.Data = geo;
        Rays.Width = Rays.Height = 2 * r;
        Rays.Fill = new RadialGradientBrush
        {
            GradientStops =
            {
                new GradientStop { Offset = 0.1, Color = Color.FromArgb(110, 255, 214, 150) },
                new GradientStop { Offset = 0.6, Color = Color.FromArgb(0, 255, 214, 150) },
            },
        };
        Rays.Margin = new Thickness(-r, -r, -r, size.Height * 0.3 - r);
        // 推窗：每扇窗绕自己的外侧边沿转；父容器加透视矩阵，转起来才有近大远小
        var host = ElementCompositionPreview.GetElementVisual(Casements);
        float cx = (float)size.Width / 2, cy = (float)size.Height / 2;
        var persp = new Matrix4x4(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, -1f / 1400, 0, 0, 0, 1);
        host.TransformMatrix = Matrix4x4.CreateTranslation(-cx, -cy, 0) * persp * Matrix4x4.CreateTranslation(cx, cy, 0);
        var l = ElementCompositionPreview.GetElementVisual(CasementL);
        var rr = ElementCompositionPreview.GetElementVisual(CasementR);
        l.RotationAxis = rr.RotationAxis = new Vector3(0, 1, 0);
        l.CenterPoint = new Vector3(0, (float)CasementL.ActualHeight / 2, 0);
        rr.CenterPoint = new Vector3((float)CasementR.ActualWidth, (float)CasementR.ActualHeight / 2, 0);
        var rv = ElementCompositionPreview.GetElementVisual(Rays);
        rv.CenterPoint = new Vector3((float)r, (float)r, 0);
    }

    private void Tick()
    {
        if (_phase != Phase.Sealed || _loader.Capsule is not { } c) return;
        var now = DateTimeOffset.Now;
        var left = c.OpenAt - now;
        if (left <= TimeSpan.Zero)
        {
            Clock.Tick -= Tick;
            _ = StartOpening(fetch: true);
            return;
        }
        var cd = Fmt.CountdownTo(c.OpenAt, now);
        Roll(_digits[0], cd.D < 100 ? Fmt.Pad2((int)cd.D) : cd.D.ToString());
        Roll(_digits[1], Fmt.Pad2(cd.H));
        Roll(_digits[2], Fmt.Pad2(cd.M));
        Roll(_digits[3], Fmt.Pad2(cd.S));
        double p = Fmt.Progress(c.CreatedAt, c.OpenAt, now);
        bool near = left.TotalHours < 1;
        double lh = left.TotalSeconds / 3600;
        Sky.Progress = near ? 0.7 + 0.3 * (1 - lh) : p * 0.7;
        Sky.Dawn = near ? 1 - lh * 0.9 : 0;
        Sky.Risen = 0;
        CdCap.Inlines.Clear();
        if (near)
        {
            CdCap.Inlines.Add(new Microsoft.UI.Xaml.Documents.Run { Text = $"最后 {(int)Math.Ceiling(left.TotalMinutes)} 分钟", FontWeight = Microsoft.UI.Text.FontWeights.SemiBold });
            CdCap.Inlines.Add(new Microsoft.UI.Xaml.Documents.Run { Text = " · 天快亮了" });
        }
        else
        {
            CdCap.Inlines.Add(new Microsoft.UI.Xaml.Documents.Run { Text = "时间已经走过 " });
            CdCap.Inlines.Add(new Microsoft.UI.Xaml.Documents.Run { Text = $"{Math.Floor(p * 1000) / 10:0.0}%", FontWeight = Microsoft.UI.Text.FontWeights.SemiBold });
            CdCap.Inlines.Add(new Microsoft.UI.Xaml.Documents.Run { Text = " · 不用刷新——倒计时归零的那一刻，它会自己打开。" });
        }
        PaintStageText();
        // 最后 1 小时：秒数随秒发光
        if (near && !Motion.Reduced) Glow(_digits[3]);
    }

    /// 数字变了：新数字自上而下滑入
    private static void Roll(TextBlock t, string text)
    {
        if (t.Text == text) return;
        bool first = string.IsNullOrEmpty(t.Text);
        t.Text = text;
        if (first || Motion.Reduced) return;
        var v = ElementCompositionPreview.GetElementVisual(t);
        Motion.EnableTranslation(t);
        var c = v.Compositor;
        var tr = c.CreateVector3KeyFrameAnimation();
        tr.InsertKeyFrame(0, new Vector3(0, -18, 0));
        tr.InsertKeyFrame(1, Vector3.Zero, Motion.Decelerate(c));
        tr.Duration = TimeSpan.FromMilliseconds(350);
        var op = c.CreateScalarKeyFrameAnimation();
        op.InsertKeyFrame(0, 0);
        op.InsertKeyFrame(1, 1, Motion.Decelerate(c));
        op.Duration = TimeSpan.FromMilliseconds(350);
        v.StartAnimation("Translation", tr);
        v.StartAnimation("Opacity", op);
    }

    private static void Glow(TextBlock t)
    {
        var v = ElementCompositionPreview.GetElementVisual(t);
        v.CenterPoint = new Vector3((float)t.ActualWidth / 2, (float)t.ActualHeight / 2, 0);
        var a = v.Compositor.CreateVector3KeyFrameAnimation();
        a.InsertKeyFrame(0, new Vector3(1.06f, 1.06f, 1));
        a.InsertKeyFrame(1, Vector3.One);
        a.Duration = TimeSpan.FromMilliseconds(600);
        v.StartAnimation("Scale", a);
    }

    // ---------- 开启 ----------

    private static void Animate(UIElement el, string prop, float to, double ms, double delayMs = 0, CompositionEasingFunction? ease = null)
    {
        var v = ElementCompositionPreview.GetElementVisual(el);
        var a = v.Compositor.CreateScalarKeyFrameAnimation();
        a.InsertKeyFrame(1, to, ease ?? v.Compositor.CreateCubicBezierEasingFunction(new Vector2(0.3f, 0), new Vector2(0.1f, 1)));
        a.Duration = TimeSpan.FromMilliseconds(ms);
        if (delayMs > 0) a.DelayTime = TimeSpan.FromMilliseconds(delayMs);
        v.StartAnimation(prop, a);
    }

    private async Task StartOpening(bool fetch)
    {
        if (_phase is Phase.Opening or Phase.Opened) return;
        _phase = Phase.Opening;
        var cts = _opening = CancellationTokenSource.CreateLinkedTokenSource(_life.Token);
        var ct = cts.Token;
        if (Motion.Reduced)
        {
            if (fetch && await _loader.AwaitOpened(ct) is { } d) { RenderSide(d); FillLetter(d); }
            Finish();
            return;
        }
        Skip.Visibility = Visibility.Visible;
        var fetching = fetch ? _loader.AwaitOpened(ct) : Task.FromResult(_loader.Capsule);

        // 1. 倒计时退场，太阳越过地平线
        Animate(CdWrap, "Opacity", 0, 400);
        double d0 = Sky.Dawn;
        _ = Tween.Run(TimeSpan.FromMilliseconds(1400), t => { Sky.Dawn = d0 + (1 - d0) * t; Sky.Risen = t; }, Tween.EaseInOut, ct);
        // 2. 光芒旋转扩散
        await Delay(400, ct);
        var rv = ElementCompositionPreview.GetElementVisual(Rays);
        var comp = rv.Compositor;
        var op = comp.CreateScalarKeyFrameAnimation();
        op.InsertKeyFrame(0.2f, 1);
        op.InsertKeyFrame(1, 0.35f);
        op.Duration = TimeSpan.FromMilliseconds(2400);
        var rot = comp.CreateScalarKeyFrameAnimation();
        rot.InsertKeyFrame(1, 25, Motion.Decelerate(comp));
        rot.Duration = TimeSpan.FromMilliseconds(2400);
        rv.StartAnimation("Opacity", op);
        rv.StartAnimation("RotationAngleInDegrees", rot);
        // 3. 推窗
        await Delay(700, ct);
        Animate(CasementL, "RotationAngleInDegrees", -78, 1000);
        Animate(CasementR, "RotationAngleInDegrees", 78, 1000);
        // 4. 等正文（本机时钟快几秒时，服务端还没开就多等一会儿）
        var opened = await fetching;
        if (ct.IsCancellationRequested || opened is null) return;
        RenderSide(opened);
        FillLetter(opened);
        M.Plaza.PatchFavorited(opened.Id, opened.FavoritedByMe, opened.FavoriteCount);
        await Delay(600, ct);
        // 5. 晨光信笺浮出，正文逐行显现
        ShowLetter(animated: true);
        for (int i = 0; i < _lines.Count; i++)
        {
            var el = _lines[i];
            Motion.EnableTranslation(el);
            var v = ElementCompositionPreview.GetElementVisual(el);
            var o = comp.CreateScalarKeyFrameAnimation();
            o.InsertKeyFrame(1, 1, Motion.Decelerate(comp));
            o.Duration = TimeSpan.FromMilliseconds(500);
            o.DelayTime = TimeSpan.FromMilliseconds(800 + i * 300);
            var tr = comp.CreateVector3KeyFrameAnimation();
            tr.InsertKeyFrame(0, new Vector3(0, 10, 0));
            tr.InsertKeyFrame(1, Vector3.Zero, Motion.Decelerate(comp));
            tr.Duration = TimeSpan.FromMilliseconds(500);
            tr.DelayTime = TimeSpan.FromMilliseconds(800 + i * 300);
            tr.DelayBehavior = AnimationDelayBehavior.SetInitialValueBeforeDelay;
            v.StartAnimation("Opacity", o);
            v.StartAnimation("Translation", tr);
        }
        await Delay(800 + _lines.Count * 300 + 200, ct);
        if (!ct.IsCancellationRequested) Settle();
    }

    private static async Task Delay(int ms, CancellationToken ct)
    {
        try { await Task.Delay(ms, ct); } catch (TaskCanceledException) { }
    }

    private void OnStageTapped(object sender, Microsoft.UI.Xaml.Input.TappedRoutedEventArgs e)
    {
        if (_phase == Phase.Opening) Finish();
    }

    /// 跳过 / 减少动态效果：直接到终态
    private void Finish()
    {
        _opening?.Cancel();
        Clock.Tick -= Tick;
        Sky.Dawn = 1;
        Sky.Risen = 1;
        Sky.Progress = 1;
        ElementCompositionPreview.GetElementVisual(CdWrap).Opacity = 0;
        var rv = ElementCompositionPreview.GetElementVisual(Rays);
        rv.StopAnimation("Opacity");
        rv.StopAnimation("RotationAngleInDegrees");
        rv.Opacity = 0.35f;
        rv.RotationAngleInDegrees = 25;
        var l = ElementCompositionPreview.GetElementVisual(CasementL);
        var r = ElementCompositionPreview.GetElementVisual(CasementR);
        l.StopAnimation("RotationAngleInDegrees");
        r.StopAnimation("RotationAngleInDegrees");
        l.RotationAngleInDegrees = -78;
        r.RotationAngleInDegrees = 78;
        if (_loader.Capsule is { IsOpened: true } c)
        {
            if (_lines.Count == 0) FillLetter(c);
            ShowLetter(animated: false);
            foreach (var el in _lines)
            {
                var v = Motion.EnableTranslation(el);   // 先确保有 Translation，再停它的动画
                v.StopAnimation("Opacity");
                v.StopAnimation("Translation");
                v.Opacity = 1;
                v.Properties.InsertVector3("Translation", Vector3.Zero);
            }
            Settle();
        }
        else
        {
            // 跳过时正文可能还没到（本机时钟快于服务端）：接着等，到了再铺信
            _phase = Phase.Opened;
            Skip.Visibility = Visibility.Collapsed;
            _ = WaitThenLetter();
        }
    }

    private async Task WaitThenLetter()
    {
        if (await _loader.AwaitOpened(_life.Token) is { } d)
        {
            RenderSide(d);
            FillLetter(d);
            Finish();
        }
    }

    private void Settle()
    {
        _phase = Phase.Opened;
        Skip.Visibility = Visibility.Collapsed;
        CdWrap.Visibility = Visibility.Collapsed;
    }

    private void ShowLetter(bool animated)
    {
        LetterScroll.Visibility = Visibility.Visible;
        var v = ElementCompositionPreview.GetElementVisual(Letter);
        if (!animated)
        {
            v.Opacity = 1;
            v.Scale = Vector3.One;
            return;
        }
        var c = v.Compositor;
        v.CenterPoint = new Vector3((float)Letter.ActualWidth / 2, (float)Letter.ActualHeight / 2, 0);
        var o = c.CreateScalarKeyFrameAnimation();
        o.InsertKeyFrame(0, 0);
        o.InsertKeyFrame(1, 1, Motion.Decelerate(c));
        o.Duration = TimeSpan.FromMilliseconds(700);
        var s = c.CreateVector3KeyFrameAnimation();
        s.InsertKeyFrame(0, new Vector3(0.92f, 0.92f, 1));
        s.InsertKeyFrame(1, Vector3.One, Motion.Decelerate(c));
        s.Duration = TimeSpan.FromMilliseconds(700);
        v.StartAnimation("Opacity", o);
        v.StartAnimation("Scale", s);
    }

    /// 晨光里的信：抬头、标题、署名、正文逐段、落款
    private void FillLetter(CapsuleDetail c)
    {
        LetterBody.Children.Clear();
        _lines.Clear();
        var head = new Grid();
        head.Children.Add(new TextBlock { Text = "胶囊已开启", FontSize = 12, Style = Ui.Style("TextWarm") });
        head.Children.Add(new TextBlock { Text = c.Code, FontSize = 12, Style = Ui.Style("Mono"), HorizontalAlignment = HorizontalAlignment.Right });
        LetterBody.Children.Add(head);
        LetterBody.Children.Add(new TextBlock { Text = c.Title, FontFamily = Ui.Font("DisplayFont"), FontSize = 22, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 6, 0, 4) });
        LetterBody.Children.Add(new TextBlock { Text = $"来自 {c.Creator.Nickname} · 封存于 {Fmt.Date(c.CreatedAt)}", Style = Ui.Style("Caption"), Margin = new Thickness(0, 0, 0, 16) });
        foreach (var para in (c.Content ?? "").Split('\n'))
        {
            var t = new TextBlock { Text = para, FontSize = 15, LineHeight = 28, TextWrapping = TextWrapping.Wrap, IsTextSelectionEnabled = true, Margin = new Thickness(0, 0, 0, 8) };
            LetterBody.Children.Add(t);
            _lines.Add(t);
        }
        var foot = new Grid { Margin = new Thickness(0, 16, 0, 0), Padding = new Thickness(0, 10, 0, 0), BorderThickness = new Thickness(0, 1, 0, 0) };
        foot.BorderBrush = new SolidColorBrush(Color.FromArgb(90, 246, 178, 94));
        foot.Children.Add(new TextBlock { Text = $"时间已经走过 {Fmt.Span(c.OpenAt - c.CreatedAt)}\n{Fmt.Date(c.CreatedAt)} → {Fmt.Date(c.OpenAt)}", Style = Ui.Style("Caption") });
        foot.Children.Add(new TextBlock { Text = $"—— {c.Creator.Nickname}", FontSize = 14, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom });
        LetterBody.Children.Add(foot);
        _lines.Add(foot);
        // 逐行显现：先把 Composition 层的不透明度压到 0（XAML 的 Opacity 不动，否则 Composition 动画拉不回来）
        foreach (var el in _lines) ElementCompositionPreview.GetElementVisual(el).Opacity = 0;
    }
}
