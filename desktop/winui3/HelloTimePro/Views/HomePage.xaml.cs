using System.ComponentModel;
using HelloTime.Core;
using HelloTimePro.Controls;
using HelloTimePro.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Navigation;

namespace HelloTimePro.Views;

public sealed partial class HomePage : Page
{
    private static AppModel M => AppModel.Shared;
    private readonly CodeInput _quick = new(large: false);
    private readonly CodeOpener _opener = new(AppModel.Shared.Api);
    private readonly CardGrid _grid = new();

    public HomePage()
    {
        InitializeComponent();
        QuickHost.Content = _quick;
        _quick.CodeChanged += c => { _opener.Code = c; _opener.Edited(); SyncOpener(); };
        _quick.Completed += _ => Go();
        _opener.PropertyChanged += (_, e) =>
        {
            if (e.PropertyName == nameof(CodeOpener.Shake)) _quick.Shake();
            SyncOpener();
        };
        Hero.SizeChanged += (_, e) =>
        {
            Responsive(e.NewSize.Width);
            SkyView.RoundClip(Hero, e.NewSize, 8);
        };
        HeroSky.CornerRadius = new CornerRadius(0);
    }

    protected override async void OnNavigatedTo(NavigationEventArgs e)
    {
        M.Plaza.PropertyChanged += OnStore;
        M.Health.PropertyChanged += OnStore;
        Clock.Tick += Tick;
        Tick();
        Render();
        await M.Plaza.RefreshAll();
    }

    protected override void OnNavigatedFrom(NavigationEventArgs e)
    {
        M.Plaza.PropertyChanged -= OnStore;
        M.Health.PropertyChanged -= OnStore;
        Clock.Tick -= Tick;
    }

    private void OnStore(object? s, PropertyChangedEventArgs e) => Render();

    /// 窄窗口（贴靠到半屏）：hero 改上下排布
    private void Responsive(double w)
    {
        bool narrow = w < 820;
        Grid.SetRow(HeroRight, narrow ? 1 : 0);
        Grid.SetColumn(HeroRight, narrow ? 0 : 1);
        Grid.SetColumnSpan(HeroRight, narrow ? 2 : 1);
        Grid.SetColumnSpan(HeroLeft, narrow ? 2 : 1);
        HeroLeft.CornerRadius = narrow ? new CornerRadius(8, 8, 0, 0) : new CornerRadius(8, 0, 0, 8);
        HeroLeft.BorderThickness = narrow ? new Thickness(1, 1, 1, 0) : new Thickness(1, 1, 0, 1);
        HeroRight.MinHeight = narrow ? 260 : 330;
    }

    private void Tick()
    {
        var d = DateTimeOffset.Now;
        NowClock.Text = $"此刻 · {Fmt.Date(d).Replace('.', '-')} {Fmt.Time(d, seconds: true)}";
        if (M.Plaza.Featured is { } f) SlipCd.Text = $"{Fmt.CdShort(f.OpenAt, d)} 后开启";
        if (M.Plaza.HasDue(d)) _ = M.Plaza.RefreshAll();
    }

    private void Render()
    {
        bool offline = M.Health.Online == false;
        // 最受期待的一枚
        if (M.Plaza.Featured is { } f && !offline)
        {
            Slip.Visibility = Visibility.Visible;
            SlipTitle.Text = f.Title;
            SlipFav.Text = $"{f.FavoriteCount} 人在等它";
            SlipCd.Text = $"{Fmt.CdShort(f.OpenAt, DateTimeOffset.Now)} 后开启";
            HeroSky.Progress = Fmt.Progress(f.CreatedAt, f.OpenAt, DateTimeOffset.Now);
        }
        else Slip.Visibility = Visibility.Collapsed;

        // 四格概览
        Stats.Children.Clear();
        Stats.ColumnDefinitions.Clear();
        if (M.Plaza.Overview is { } s && !offline)
        {
            var cells = new List<(string N, string A, string B, string? Style)>
            {
                (Fmt.Num(s.Counts.All), "枚胶囊", "在广场上", null),
                (Fmt.Num(s.Counts.Unopened), "枚正在", "等待开启", "TextNight"),
                (Fmt.Num(s.Counts.Opened), "枚已经", "被人读到", "TextWarm"),
            };
            if (s.FarthestOpenAt is { } far) cells.Add((far.ToLocalTime().Year.ToString(), "年，最远的", "一枚才会打开", null));
            for (int i = 0; i < cells.Count; i++)
            {
                Stats.ColumnDefinitions.Add(new ColumnDefinition());
                var (n, a, b, st) = cells[i];
                var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 12 };
                var num = new TextBlock { Text = n, FontSize = 28, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, FontFamily = Ui.Font("DisplayFont"), VerticalAlignment = VerticalAlignment.Center };
                if (st is not null) num.Style = Ui.Style(st);
                num.FontSize = 28;
                row.Children.Add(num);
                row.Children.Add(new TextBlock { Text = $"{a}\n{b}", FontSize = 12, Style = Ui.Style("TextSecondary"), VerticalAlignment = VerticalAlignment.Center });
                var card = Ui.Card(row, 14);
                card.Padding = new Thickness(16, 12, 16, 12);
                Grid.SetColumn(card, i);
                Stats.Children.Add(card);
            }
        }

        // 广场上的新胶囊
        if (offline)
            LatestHost.Content = Ui.Empty("广场暂时打不开", "没能连上后端。请确认服务已启动，或稍后再试。", "重试", async () =>
            {
                await M.Health.Check();
                await M.Plaza.RefreshAll();
            });
        else
        {
            if (!ReferenceEquals(_shown, M.Plaza.Latest))
            {
                _shown = M.Plaza.Latest;
                _grid.Fill(M.Plaza.Latest);
            }
            LatestHost.Content = _grid;
        }
    }

    private IReadOnlyList<CapsuleListItem>? _shown;

    private void SyncOpener()
    {
        _quick.State = _opener.State;
        QuickBar.Message = _opener.Error;
        QuickBar.IsOpen = _opener.State == CodeState.Error;
    }

    private void Go() => _ = _opener.Go((code, play) => { M.OpenCapsule(code, play); _quick.Code = ""; });

    private void OnQuickGo(object sender, RoutedEventArgs e) => Go();
    private void OnCreate(object sender, RoutedEventArgs e) => M.Go(Section.Create);
    private void OnPlaza(object sender, RoutedEventArgs e) => M.Go(Section.Plaza);
    private void OnSlip(object sender, Microsoft.UI.Xaml.Input.TappedRoutedEventArgs e)
    {
        if (M.Plaza.Featured is { } f) M.OpenCapsule(f.Code);
    }
}
