using System.ComponentModel;
using HelloTime.Core;
using HelloTimePro.Controls;
using HelloTimePro.Services;
using HelloTimePro.Views;
using Microsoft.UI;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Animation;
using Windows.UI;
using Colors = Microsoft.UI.Colors;

namespace HelloTimePro;

public sealed partial class MainWindow : Window
{
    private static AppModel M => AppModel.Shared;
    private readonly DispatcherQueueTimerHolder _toastTimer = new();
    private bool _syncingSelection;

    public MainWindow()
    {
        InitializeComponent();
        SystemBackdrop = new MicaBackdrop();
        ExtendsContentIntoTitleBar = true;
        SetTitleBar(AppTitleBar);
        AppWindow.SetIcon(Path.Combine(AppContext.BaseDirectory, "Assets", "AppIcon.ico"));
        // AppWindow 的尺寸是物理像素：按窗口所在屏幕的缩放换算（200% 屏上 1360 逻辑像素 = 2720 物理像素）
        var scale = Native.GetDpiForWindow(WinRT.Interop.WindowNative.GetWindowHandle(this)) / 96.0;
        if (scale <= 0) scale = 1;
        AppWindow.Resize(new Windows.Graphics.SizeInt32((int)(1360 * scale), (int)(900 * scale)));
        if (AppWindow.Presenter is OverlappedPresenter op) { op.PreferredMinimumWidth = (int)(960 * scale); op.PreferredMinimumHeight = (int)(640 * scale); }

        Nav.IsPaneOpen = M.Prefs.PaneOpen;
        SyncPaneTooltips(M.Prefs.PaneOpen);
        ApplyAppearance();
        // 跟随系统时，系统明暗变了也要同步标题栏三键与托盘菜单
        Root.ActualThemeChanged += (_, _) => { if (M.Prefs.Appearance == "system") ApplyAppearance(); };
        ContentFrame.Navigated += (_, _) => BackButton.IsEnabled = ContentFrame.CanGoBack;

        M.Session.PropertyChanged += (_, e) => { if (e.PropertyName == nameof(Session.User)) SyncAccount(); };
        M.Health.PropertyChanged += (_, _) => SyncConnection();
        SyncAccount();
        SyncConnection();

        ShowSection(Section.Home);
        TrayService.Apply();
        _ = Startup();
        Closed += (_, _) => TrayService.Dispose();
    }

    /// 启动后：探一次后端，此后每 30 秒探一次（连接标记）；顺便刷新托盘里的「即将开启」
    private async Task Startup()
    {
        await M.Health.Check();
        await M.RefreshUpcoming();
        var t = DispatcherQueue.CreateTimer();
        t.Interval = TimeSpan.FromSeconds(30);
        t.Tick += async (_, _) => await M.Health.Check();
        t.Start();
        _toastTimer.Keep = t;
    }

    // ---------- 明暗 ----------

    public ElementTheme RootTheme => M.Prefs.Appearance switch { "light" => ElementTheme.Light, "dark" => ElementTheme.Dark, _ => ElementTheme.Default };

    public bool IsDark => Root.ActualTheme == ElementTheme.Dark;

    public void ApplyAppearance()
    {
        Root.RequestedTheme = RootTheme;
        // 标题栏右侧三键的颜色跟着明暗走
        var tb = AppWindow.TitleBar;
        bool dark = Root.ActualTheme == ElementTheme.Dark;
        tb.ButtonBackgroundColor = Colors.Transparent;
        tb.ButtonInactiveBackgroundColor = Colors.Transparent;
        tb.ButtonForegroundColor = dark ? Colors.White : Colors.Black;
        tb.ButtonHoverBackgroundColor = dark ? Color.FromArgb(24, 255, 255, 255) : Color.FromArgb(24, 0, 0, 0);
        tb.ButtonHoverForegroundColor = dark ? Colors.White : Colors.Black;
        tb.ButtonInactiveForegroundColor = dark ? Color.FromArgb(120, 255, 255, 255) : Color.FromArgb(120, 0, 0, 0);
        SyncConnection();
        SyncAccount();
        Native.MenuTheme(dark);   // 托盘菜单是 Win32 弹出菜单，跟着走
    }

    // ---------- 导航 ----------

    private static readonly Dictionary<Section, Type> Pages = new()
    {
        [Section.Home] = typeof(HomePage),
        [Section.Plaza] = typeof(PlazaPage),
        [Section.Create] = typeof(CreatePage),
        [Section.Open] = typeof(OpenPage),
        [Section.About] = typeof(AboutPage),
        [Section.Mine] = typeof(MyListPage),
        [Section.Favs] = typeof(MyListPage),
        [Section.Settings] = typeof(SettingsPage),
    };

    public void ShowSection(Section s)
    {
        object? param = s switch { Section.Mine => MyListKind.Created, Section.Favs => MyListKind.Favorites, _ => null };
        M.ViewingCode = null;
        ContentFrame.Navigate(Pages[s], param, Motion.Reduced ? new SuppressNavigationTransitionInfo() : new EntranceNavigationTransitionInfo());
        ContentFrame.BackStack.Clear();
        BackButton.IsEnabled = false;
        Select(s);
    }

    public void PushDetail(string code, bool play)
    {
        ContentFrame.Navigate(typeof(DetailPage), new DetailArgs(code, play),
            Motion.Reduced ? new SuppressNavigationTransitionInfo() : new DrillInNavigationTransitionInfo());
        BringToFront();
    }

    public void GoBack()
    {
        if (ContentFrame.CanGoBack) ContentFrame.GoBack();
    }

    /// 重新进入当前页（明暗切换后让代码里搭的元素重新取色）
    public void ReloadCurrent()
    {
        if (ContentFrame.Content is DetailPage d) PushDetailReplace(d.Args);
        else ShowSection(M.Section);
    }

    private void PushDetailReplace(DetailArgs a)
    {
        ContentFrame.Navigate(typeof(DetailPage), a with { Play = false }, new SuppressNavigationTransitionInfo());
        if (ContentFrame.BackStack.Count > 0) ContentFrame.BackStack.RemoveAt(ContentFrame.BackStack.Count - 1);
    }

    private void OnBack(object sender, RoutedEventArgs e) => GoBack();

    private NavigationViewItem ItemFor(Section s) => s switch
    {
        Section.Home => NavHome,
        Section.Plaza => NavPlaza,
        Section.Create => NavCreate,
        Section.Open => NavOpen,
        Section.About => NavAbout,
        Section.Mine => NavMine,
        Section.Favs => NavFavs,
        _ => NavSettings,
    };

    private void Select(Section s)
    {
        _syncingSelection = true;
        Nav.SelectedItem = ItemFor(s);
        _syncingSelection = false;
        // 选中项的图标用强调色
        foreach (var item in new[] { NavHome, NavPlaza, NavCreate, NavOpen, NavAbout, NavMine, NavFavs, NavSettings })
            if (item.Icon is FontIcon fi)
            {
                if (item == ItemFor(s)) fi.Style = Ui.Style("AccentIcon");
                else fi.ClearValue(FrameworkElement.StyleProperty);
            }
    }

    private void OnNavInvoked(NavigationView sender, NavigationViewItemInvokedEventArgs args)
    {
        if (_syncingSelection) return;
        var item = args.InvokedItemContainer as NavigationViewItem;
        switch (item?.Tag as string)
        {
            case "login": _ = Dialogs.Login(); break;
            case "user": FlyoutBase.ShowAttachedFlyout(NavUser); break;
            case "conn": M.Go(Section.About); break;
            case "theme":
                M.ToggleAppearance();
                ReloadCurrent();
                break;
            case { } tag when Enum.TryParse<Section>(tag, out var s):
                M.Go(s);
                break;
        }
        // 没真正切页（要登录、只是开了菜单）时，选中项回到当前页
        Select(M.Section);
    }

    public void SetPaneOpen(bool open) => Nav.IsPaneOpen = open;

    private void OnPaneOpening(NavigationView sender, object args) { M.SetPaneOpen(true); SyncPaneTooltips(true); }
    private void OnPaneClosing(NavigationView sender, NavigationViewPaneClosingEventArgs args) { M.SetPaneOpen(false); SyncPaneTooltips(false); }

    /// 窄栏时悬停出 ToolTip（展开时文字已经在了，不再弹）
    private void SyncPaneTooltips(bool open)
    {
        (NavigationViewItem, string)[] items =
        [
            (NavHome, "首页"), (NavPlaza, "胶囊广场"), (NavCreate, "写一枚  Ctrl+N"), (NavOpen, "开启胶囊  Ctrl+O"), (NavAbout, "关于"),
            (NavMine, "我创建的"), (NavFavs, "我收藏的"), (NavLogin, "登录 / 注册"), (NavUser, M.Session.User?.Nickname ?? ""),
            (NavConn, ConnLabel.Text), (NavTheme, "切换明暗"), (NavSettings, "账号设置"),
        ];
        foreach (var (item, tip) in items) ToolTipService.SetToolTip(item, open ? null : tip);
    }

    private void OnMenuSettings(object sender, RoutedEventArgs e) => M.Go(Section.Settings);

    private async void OnMenuLogout(object sender, RoutedEventArgs e)
    {
        await M.Session.Logout();
        M.Say("已退出登录");
    }

    // ---------- 侧栏底部：账号与连接 ----------

    private void SyncAccount()
    {
        var u = M.Session.User;
        bool on = u is not null;
        NavLogin.Visibility = on ? Visibility.Collapsed : Visibility.Visible;
        NavUser.Visibility = NavSettings.Visibility = NavMine.Visibility = NavFavs.Visibility = NavMineHeader.Visibility =
            on ? Visibility.Visible : Visibility.Collapsed;
        if (u is not null)
        {
            UserName.Text = u.Nickname;
            UserWho.Text = $"{u.Nickname} · {u.Email}";
            UserIcon.Source = AvatarCatalog.BadgeSource(u.AvatarId);
        }
        SyncPaneTooltips(Nav.IsPaneOpen);
    }

    private void SyncConnection()
    {
        bool offline = M.Health.Online == false;
        ConnDot.Foreground = new SolidColorBrush(offline ? Color.FromArgb(255, 255, 107, 107) : Color.FromArgb(255, 108, 203, 95));
        ConnLabel.Text = offline ? "WinUI 3 × 后端离线" : $"WinUI 3 × {M.Health.BackendName ?? "…"}";
        TrayService.Refresh();
    }

    // ---------- 快捷键 ----------

    private void OnAccelCreate(KeyboardAccelerator s, KeyboardAcceleratorInvokedEventArgs e) { e.Handled = true; M.Go(Section.Create); }
    private void OnAccelOpen(KeyboardAccelerator s, KeyboardAcceleratorInvokedEventArgs e) { e.Handled = true; M.Go(Section.Open); }
    private void OnAccelExport(KeyboardAccelerator s, KeyboardAcceleratorInvokedEventArgs e) { e.Handled = true; M.RequestExport(); }

    // ---------- 轻提示 / 窗口 ----------

    public void Toast(string text)
    {
        ToastText.Text = text;
        ToastBox.Visibility = Visibility.Visible;
        _toastTimer.Timer?.Stop();
        var t = DispatcherQueue.CreateTimer();
        t.Interval = TimeSpan.FromSeconds(2);
        t.IsRepeating = false;
        t.Tick += (_, _) => ToastBox.Visibility = Visibility.Collapsed;
        t.Start();
        _toastTimer.Timer = t;
    }

    public void BringToFront()
    {
        var hwnd = WinRT.Interop.WindowNative.GetWindowHandle(this);
        if (Native.IsIconic(hwnd)) Native.ShowWindow(hwnd, 9);   // SW_RESTORE
        AppWindow.Show();
        Activate();
        Native.SetForegroundWindow(hwnd);
    }

    public object? CurrentPage => ContentFrame.Content;

    /// 离屏画布：导出卡片图时把卡片挂进可视树
    public Canvas Offscreen => OffscreenHost;
}

/// 计时器要有人持有，否则可能被回收
internal sealed class DispatcherQueueTimerHolder
{
    public Microsoft.UI.Dispatching.DispatcherQueueTimer? Timer { get; set; }
    public Microsoft.UI.Dispatching.DispatcherQueueTimer? Keep { get; set; }
}
