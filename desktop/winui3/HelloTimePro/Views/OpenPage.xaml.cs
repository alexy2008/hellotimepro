using HelloTime.Core;
using HelloTimePro.Controls;
using HelloTimePro.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Navigation;

namespace HelloTimePro.Views;

/// 对照 react-ts 的 OpenPage + hooks/useCodeOpen.ts + useMySealed
public sealed partial class OpenPage : Page
{
    private static AppModel M => AppModel.Shared;
    private readonly CodeInput _input = new(large: true);
    private readonly CodeOpener _opener = new(AppModel.Shared.Api);

    public OpenPage()
    {
        InitializeComponent();
        CodeHost.Content = _input;
        _input.CodeChanged += c => { _opener.Code = c; _opener.Edited(); };
        _input.Completed += _ => Go();
        _opener.PropertyChanged += (_, e) =>
        {
            if (e.PropertyName == nameof(CodeOpener.Shake)) _input.Shake();
            Sync();
        };
        Loaded += (_, _) => _input.FocusInput();
    }

    protected override async void OnNavigatedTo(NavigationEventArgs e)
    {
        Sync();
        MineList.Children.Clear();
        Mine.Visibility = Visibility.Collapsed;
        if (!M.Session.IsLoggedIn) return;
        try
        {
            var r = await M.Api.MyCapsules(1, 3);
            foreach (var c in r.Items) MineList.Children.Add(Row(c));
            Mine.Visibility = r.Items.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
        }
        catch { }
    }

    private static UIElement Row(CapsuleListItem c)
    {
        var g = new Grid { ColumnSpacing = 12, Padding = new Thickness(12, 8, 12, 8) };
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        g.ColumnDefinitions.Add(new ColumnDefinition());
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        var pane = MiniPane.Create(c.IsOpened);
        var title = new TextBlock { Text = c.Title, TextTrimming = TextTrimming.CharacterEllipsis, VerticalAlignment = VerticalAlignment.Center, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold };
        var code = new TextBlock { Text = c.Code, Style = Ui.Style("Mono"), FontSize = 12, VerticalAlignment = VerticalAlignment.Center };
        var badge = Ui.Badge(c.IsOpened ? "已开启" : "封存中", c.IsOpened ? BadgeKind.Dawn : BadgeKind.Night);
        Grid.SetColumn(title, 1); Grid.SetColumn(code, 2); Grid.SetColumn(badge, 3);
        g.Children.Add(pane); g.Children.Add(title); g.Children.Add(code); g.Children.Add(badge);
        var b = new Button { Content = g, HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Stretch, Padding = new Thickness(0) };
        b.Click += (_, _) => M.OpenCapsule(c.Code);
        return b;
    }

    private void Sync()
    {
        _input.State = _opener.State;
        Bar.Message = _opener.Error;
        Bar.IsOpen = _opener.State == CodeState.Error;
        Status.Text = _opener.State switch { CodeState.Checking => "正在查找…", CodeState.Ok => "找到了", _ => "" };
        Status.Style = Ui.Style(_opener.State == CodeState.Ok ? "TextNight" : "TextSecondary");
        GoButton.IsEnabled = _opener.State != CodeState.Checking;
    }

    private void Go() => _ = _opener.Go((code, play) => { M.OpenCapsule(code, play); _input.Code = ""; });

    private void OnGo(object sender, RoutedEventArgs e) => Go();
}

/// 列表里的小窗格图标：夜色 = 封存中，日出 = 已开启
public static class MiniPane
{
    public static FrameworkElement Create(bool opened) => new SkyView
    {
        Width = 22, Height = 22, CornerRadius = new CornerRadius(5), SunSize = 9, Mullion = true,
        Progress = opened ? 1 : 0.4, Dawn = opened ? 1 : 0, VerticalAlignment = VerticalAlignment.Center,
    };
}
