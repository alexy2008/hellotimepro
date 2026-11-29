// ============================================================
// 写一枚：业务规则在 HelloTime.Core 的 CreateModel（对照 react-ts 的 hooks/useCreateCapsule.ts）。
// 这里负责界面同步、地平线拨盘、微调浮层、封存动画与回执。
// ============================================================

using System.ComponentModel;
using System.Numerics;
using HelloTime.Core;
using HelloTimePro.Controls;
using HelloTimePro.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Hosting;
using Microsoft.UI.Xaml.Navigation;

namespace HelloTimePro.Views;

public sealed partial class CreatePage : Page
{
    private static AppModel M => AppModel.Shared;
    private static CreateModel D => AppModel.Shared.Draft;
    private bool _syncing;
    private readonly Dictionary<string, Button> _presetButtons = [];

    public CreatePage()
    {
        InitializeComponent();
        foreach (var p in CreateModel.Presets)
        {
            var b = new Button { Content = p.Label, Padding = new Thickness(10, 4, 10, 5), FontSize = 13 };
            var id = p.Id;
            b.Click += (_, _) => D.Pick(id);
            _presetButtons[p.Id] = b;
            Presets.Children.Add(b);
        }
        Dial.Picked += t => D.SetOpenAt(t);
        Columns.SizeChanged += (_, e) => Responsive(e.NewSize.Width);
    }

    protected override void OnNavigatedTo(NavigationEventArgs e)
    {
        D.ReducedMotion = Motion.Reduced;
        D.PropertyChanged += OnDraft;
        Clock.Tick += Tick;
        D.OnAppear();
        SyncAll();
    }

    protected override void OnNavigatedFrom(NavigationEventArgs e)
    {
        D.PropertyChanged -= OnDraft;
        Clock.Tick -= Tick;
        D.StopTyping();
    }

    /// 窄窗口：右栏挪到信笺下方
    private void Responsive(double w)
    {
        bool narrow = w < 900;
        Columns.ColumnDefinitions[1].Width = narrow ? new GridLength(0) : new GridLength(440);
        Grid.SetRow(RightCol, narrow ? 1 : 0);
        Grid.SetColumn(RightCol, narrow ? 0 : 1);
        RightCol.Margin = narrow ? new Thickness(0, 16, 0, 0) : new Thickness(0);
    }

    private void OnDraft(object? s, PropertyChangedEventArgs e)
    {
        switch (e.PropertyName)
        {
            case nameof(CreateModel.Title) or nameof(CreateModel.Content): SyncText(); break;
            case nameof(CreateModel.OpenAt) or nameof(CreateModel.Preset): SyncTime(); break;
            case nameof(CreateModel.Shake): Shake(Sheet); break;
            default: SyncAll(); break;
        }
    }

    private void Tick() => SyncTime();

    private void SyncAll()
    {
        SyncText();
        SyncTime();
        SyncErrors();
        PlazaSwitch.IsOn = D.InPlaza;
        PlazaHint.Text = D.InPlaza ? "标题与昵称公开展示，内容到时间才可见" : "不出现在广场；把胶囊码交给谁，谁才能找到它";
        AiButton.IsEnabled = !D.AiBusy;
        AiLabel.Text = D.AiThinking ? "代笔中…" : D.AiNote.Length == 0 ? "AI 代笔" : "重新代笔";
        AiNote.Text = D.AiNote.Length == 0 ? "标题留空时，AI 会顺便起个标题" : D.AiNote;
        SealButton.IsEnabled = !D.Submitting;
        SealLabel.Text = D.Submitting ? "正在封存…" : "封存胶囊";
        MoreRecos.Content = D.RecoBusy ? "换一批中…" : "换一批";
        MoreRecos.IsEnabled = !D.RecoBusy;
        Recos.Visibility = D.ShowRecos ? Visibility.Visible : Visibility.Collapsed;
        RecoList.Children.Clear();
        foreach (var r in D.Recos)
        {
            var g = new Grid { ColumnSpacing = 10, Padding = new Thickness(8, 6, 8, 6) };
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            g.ColumnDefinitions.Add(new ColumnDefinition());
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var t = new TextBlock { Text = r.Title, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold };
            var h = new TextBlock { Text = r.Hint, Style = Ui.Style("TextSecondary"), TextWrapping = TextWrapping.NoWrap, TextTrimming = TextTrimming.CharacterEllipsis };
            var d = new TextBlock { Text = $"{r.OpenInDays} 天后", FontSize = 12, Style = Ui.Style("TextNight"), VerticalAlignment = VerticalAlignment.Center };
            Grid.SetColumn(h, 1); Grid.SetColumn(d, 2);
            g.Children.Add(t); g.Children.Add(h); g.Children.Add(d);
            var b = new Button { Content = g, HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Stretch, Padding = new Thickness(0), Background = null, BorderThickness = new Thickness(0) };
            var title = r.Title;
            b.Click += async (_, _) => { if (await D.AiWrite(title) is { } err) M.Say(err); };
            RecoList.Children.Add(b);
        }
    }

    private void SyncText()
    {
        _syncing = true;
        if (TitleBox.Text != D.Title) TitleBox.Text = D.Title;
        if (BodyBox.Text != D.Content) { BodyBox.Text = D.Content; BodyBox.SelectionStart = D.Content.Length; }
        _syncing = false;
        BodyCount.Text = $"{D.Content.Length} / 5000";
        Recos.Visibility = D.ShowRecos ? Visibility.Visible : Visibility.Collapsed;
    }

    private void SyncErrors()
    {
        void Set(TextBlock t, string? m) { t.Text = m ?? ""; t.Visibility = m is null ? Visibility.Collapsed : Visibility.Visible; }
        Set(TitleError, D.ErrorOf(CreateField.Title));
        Set(BodyError, D.ErrorOf(CreateField.Content));
        Set(OpenError, D.ErrorOf(CreateField.OpenAt));
    }

    private void SyncTime()
    {
        var now = DateTimeOffset.Now;
        SpanRun.Text = Fmt.Span(D.OpenAt - now);
        bool far = HorizonDial.SecondsToPos((D.OpenAt - now).TotalSeconds, now) > 0.7;
        SpanRun.Foreground = Ui.Ink(this, warm: far);
        AbsText.Text = Fmt.Full(D.OpenAt);
        Dial.OpenAt = D.OpenAt;
        foreach (var (id, b) in _presetButtons)
        {
            if (D.Preset == id) b.Style = Ui.Style("AccentButtonStyle");
            else b.ClearValue(FrameworkElement.StyleProperty);
        }
    }

    private static void Shake(UIElement el)
    {
        if (Motion.Reduced) return;
        var v = ElementCompositionPreview.GetElementVisual(el);
        Motion.EnableTranslation(el);
        var a = v.Compositor.CreateScalarKeyFrameAnimation();
        float[] xs = [0, -10, 9, -6, 4, 0];
        for (int i = 0; i < xs.Length; i++) a.InsertKeyFrame(i / (float)(xs.Length - 1), xs[i]);
        a.Duration = TimeSpan.FromMilliseconds(400);
        v.StartAnimation("Translation.X", a);
    }

    // ---------- 输入 ----------

    private void OnTitleChanged(object sender, TextChangedEventArgs e) { if (!_syncing) D.Title = TitleBox.Text; }
    private void OnBodyChanged(object sender, TextChangedEventArgs e) { if (!_syncing) D.Content = BodyBox.Text; }
    private void OnPlazaToggled(object sender, RoutedEventArgs e) { if (D.InPlaza != PlazaSwitch.IsOn) D.InPlaza = PlazaSwitch.IsOn; }

    private async void OnAi(object sender, RoutedEventArgs e)
    {
        if (await D.AiWrite() is { } err) M.Say(err);
    }

    private void OnMoreRecos(object sender, RoutedEventArgs e) => _ = D.LoadRecos();

    // ---------- 微调浮层：日历 + 时 / 分 ----------

    private void OnFineOpening(object sender, object e)
    {
        _syncing = true;
        var now = DateTimeOffset.Now;
        Calendar.MinDate = now.ToLocalTime().Date;
        Calendar.MaxDate = Fmt.AddCalendarYears(now, 10).ToLocalTime().Date;
        Calendar.SelectedDates.Clear();
        Calendar.SelectedDates.Add(D.OpenAt);
        Calendar.SetDisplayDate(D.OpenAt);
        var l = D.OpenAt.ToLocalTime();
        HourBox.Value = l.Hour;
        MinuteBox.Value = l.Minute - l.Minute % 5;
        _syncing = false;
    }

    private void OnCalendarPicked(CalendarView sender, CalendarViewSelectedDatesChangedEventArgs args)
    {
        if (_syncing || args.AddedDates.Count == 0) return;
        var d = args.AddedDates[0].ToLocalTime();
        var cur = D.OpenAt.ToLocalTime();
        var t = new DateTimeOffset(d.Year, d.Month, d.Day, cur.Hour, cur.Minute, 0, TimeZoneInfo.Local.GetUtcOffset(new DateTime(d.Year, d.Month, d.Day)));
        D.SetOpenAt(HorizonDial.Clamp(t, DateTimeOffset.Now));
    }

    private void OnTimeChanged(NumberBox sender, NumberBoxValueChangedEventArgs args)
    {
        if (_syncing || double.IsNaN(HourBox.Value) || double.IsNaN(MinuteBox.Value)) return;
        var cur = D.OpenAt.ToLocalTime();
        var t = new DateTimeOffset(cur.Year, cur.Month, cur.Day, (int)HourBox.Value, (int)MinuteBox.Value, 0, cur.Offset);
        D.SetOpenAt(HorizonDial.Clamp(t, DateTimeOffset.Now));
    }

    // ---------- 封存 ----------

    private void OnSeal(object sender, RoutedEventArgs e) => _ = Seal();

    /// 封存：校验 → 提交 → 封存动画 → 回执（截图巡检也从这里进）
    public async Task Seal()
    {
        CapsuleDetail? c;
        try
        {
            c = await D.Submit();
        }
        catch (ApiError a)
        {
            M.Say(a.Message);
            SyncAll();
            return;
        }
        SyncAll();
        if (c is null)
        {
            if (D.ErrorOf(CreateField.Title) is not null) TitleBox.Focus(FocusState.Programmatic);
            else if (D.ErrorOf(CreateField.Content) is not null) BodyBox.Focus(FocusState.Programmatic);
            return;
        }
        M.LastReceiptCode = c.Code;
        _ = M.Plaza.RefreshAll();
        _ = M.RefreshUpcoming();
        await PlaySeal();
        await Receipt(c);
    }

    /// 信笺落进窗里 → 两扇窗合上 → 太阳落下、天幕入夜 → 锁扣上
    private async Task PlaySeal()
    {
        SealLayer.Visibility = Visibility.Visible;
        var sheet = ElementCompositionPreview.GetElementVisual(FlyingSheet);
        var l = ElementCompositionPreview.GetElementVisual(SealL);
        var r = ElementCompositionPreview.GetElementVisual(SealR);
        var lockV = ElementCompositionPreview.GetElementVisual(Lock);
        var host = ElementCompositionPreview.GetElementVisual(SealCasements);
        var comp = sheet.Compositor;
        SealSky.Dawn = 1; SealSky.Progress = 1;
        sheet.Opacity = 1; lockV.Opacity = 0;
        // 透视 + 绕外侧边沿转
        float cx = 140, cy = 170;
        var persp = new Matrix4x4(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, -1f / 900, 0, 0, 0, 1);
        host.TransformMatrix = Matrix4x4.CreateTranslation(-cx, -cy, 0) * persp * Matrix4x4.CreateTranslation(cx, cy, 0);
        l.RotationAxis = r.RotationAxis = Vector3.UnitY;
        l.CenterPoint = new Vector3(0, 162, 0);
        r.CenterPoint = new Vector3(128, 162, 0);
        l.RotationAngleInDegrees = -78;
        r.RotationAngleInDegrees = 78;
        lockV.CenterPoint = new Vector3(28, 28, 0);
        sheet.CenterPoint = new Vector3(75, 95, 0);
        if (Motion.Reduced)
        {
            l.RotationAngleInDegrees = r.RotationAngleInDegrees = 0;
            sheet.Opacity = 0; lockV.Opacity = 1;
            SealSky.Dawn = 0; SealSky.Progress = 0.2;
            await Task.Delay(300);
            SealLayer.Visibility = Visibility.Collapsed;
            return;
        }
        var ease = Motion.Decelerate(comp);
        // 1. 信笺自上方落入窗中、缩小
        Motion.EnableTranslation(FlyingSheet);
        var drop = comp.CreateVector3KeyFrameAnimation();
        drop.InsertKeyFrame(0, new Vector3(0, -260, 0));
        drop.InsertKeyFrame(1, new Vector3(0, 30, 0), ease);
        drop.Duration = TimeSpan.FromMilliseconds(800);
        var shrink = comp.CreateVector3KeyFrameAnimation();
        shrink.InsertKeyFrame(0, Vector3.One);
        shrink.InsertKeyFrame(1, new Vector3(0.45f, 0.45f, 1), ease);
        shrink.Duration = TimeSpan.FromMilliseconds(800);
        sheet.StartAnimation("Translation", drop);
        sheet.StartAnimation("Scale", shrink);
        await Task.Delay(750);
        var fade = comp.CreateScalarKeyFrameAnimation();
        fade.InsertKeyFrame(1, 0);
        fade.Duration = TimeSpan.FromMilliseconds(250);
        sheet.StartAnimation("Opacity", fade);
        // 2. 两扇窗合上
        foreach (var (v, from) in new[] { (l, -78f), (r, 78f) })
        {
            var a = comp.CreateScalarKeyFrameAnimation();
            a.InsertKeyFrame(0, from);
            a.InsertKeyFrame(1, 0, ease);
            a.Duration = TimeSpan.FromMilliseconds(700);
            v.StartAnimation("RotationAngleInDegrees", a);
        }
        await Task.Delay(500);
        // 3. 太阳落下、天幕入夜
        await Tween.Run(TimeSpan.FromMilliseconds(900), t => { SealSky.Dawn = 1 - t; SealSky.Progress = 1 - 0.8 * t; }, Tween.EaseInOut);
        // 4. 锁扣上：从大到小弹一下
        var o = comp.CreateScalarKeyFrameAnimation();
        o.InsertKeyFrame(1, 1);
        o.Duration = TimeSpan.FromMilliseconds(200);
        var s = comp.CreateVector3KeyFrameAnimation();
        s.InsertKeyFrame(0, new Vector3(2.2f, 2.2f, 1));
        s.InsertKeyFrame(0.7f, new Vector3(0.9f, 0.9f, 1));
        s.InsertKeyFrame(1, Vector3.One);
        s.Duration = TimeSpan.FromMilliseconds(450);
        lockV.StartAnimation("Opacity", o);
        lockV.StartAnimation("Scale", s);
        await Task.Delay(700);
        SealLayer.Visibility = Visibility.Collapsed;
    }

    /// 回执：码字符滚动后定格
    private async Task Receipt(CapsuleDetail c)
    {
        var code = new TextBlock { Text = "--------", FontFamily = Ui.Font("MonoFont"), FontSize = 34, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, CharacterSpacing = 400 };
        var grid = new Grid { ColumnSpacing = 14, RowSpacing = 5 };
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        grid.ColumnDefinitions.Add(new ColumnDefinition());
        (string, string)[] rows = [("标题", c.Title), ("开启时间", Fmt.Full(c.OpenAt)), ("沉睡时长", Fmt.Span(c.OpenAt - c.CreatedAt)), ("属性", c.InPlaza ? "广场公开" : "仅凭码可见")];
        for (int i = 0; i < rows.Length; i++)
        {
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            var k = new TextBlock { Text = rows[i].Item1, Style = Ui.Style("TextTertiary") };
            var v = new TextBlock { Text = rows[i].Item2, TextTrimming = TextTrimming.CharacterEllipsis };
            Grid.SetRow(k, i); Grid.SetRow(v, i); Grid.SetColumn(v, 1);
            grid.Children.Add(k); grid.Children.Add(v);
        }
        var body = new StackPanel { Spacing = 10, Width = 400 };
        body.Children.Add(new TextBlock { Text = "胶囊码", Style = Ui.Style("Caption") });
        body.Children.Add(code);
        body.Children.Add(grid);
        body.Children.Add(new TextBlock { Text = c.InPlaza ? "它也会出现在胶囊广场上。" : "它不会出现在广场，把码交给谁，谁才能找到它。", Style = Ui.Style("TextSecondary"), FontSize = 12 });
        var d = new ContentDialog
        {
            Title = "胶囊已封存",
            Content = body,
            PrimaryButtonText = "查看胶囊",
            SecondaryButtonText = "复制胶囊码",
            CloseButtonText = "再写一枚",
            DefaultButton = ContentDialogButton.Primary,
        };
        d.SecondaryButtonClick += (_, e) => { e.Cancel = true; M.Copy(c.Code); };
        d.Opened += async (_, _) =>
        {
            const string pool = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
            var rnd = new Random();
            for (int k = 1; k <= 16 && !Motion.Reduced; k++)
            {
                await Task.Delay(45);
                code.Text = new string(Enumerable.Range(0, 8).Select(i => i < k / 2 ? c.Code[i] : pool[rnd.Next(pool.Length)]).ToArray());
            }
            code.Text = c.Code;
        };
        if (await Dialogs.ShowCustom(d) == ContentDialogResult.Primary) M.OpenCapsule(c.Code);
    }
}
