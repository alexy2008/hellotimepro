// ============================================================
// 通知区域图标（托盘，H.NotifyIcon.WinUI）：左键打开主窗口；右键菜单里是
// 连接状态、即将开启的胶囊（我创建的 · 我收藏的，带倒计时）、写一枚 / 开启胶囊 / 导出胶囊、打开主窗口、退出。
// 不发系统通知（2026-11-29 定）。可在「账号设置 → 本机」关掉。
// 菜单是原生弹出菜单（PopupMenu 模式），每次右键前按最新数据重建，倒计时是打开那一刻的值。
// ============================================================

using CommunityToolkit.Mvvm.Input;
using H.NotifyIcon;
using HelloTime.Core;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace HelloTimePro.Services;

public static class TrayService
{
    private static TaskbarIcon? _icon;
    private static AppModel M => AppModel.Shared;

    public static void Apply()
    {
        if (M.Prefs.ShowTray) Create(); else Dispose();
    }

    private static void Create()
    {
        if (_icon is not null) return;
        _icon = new TaskbarIcon
        {
            ToolTipText = "HelloTime Pro",
            ContextMenuMode = ContextMenuMode.PopupMenu,
            NoLeftClickDelay = true,
            LeftClickCommand = new RelayCommand(() => App.Main?.BringToFront()),
            RightClickCommand = new RelayCommand(Refresh),
        };
        try { _icon.Icon = new System.Drawing.Icon(Path.Combine(AppContext.BaseDirectory, "Assets", "AppIcon.ico")); } catch { }
        _icon.ContextFlyout = Menu();
        _icon.ForceCreate(false);   // false：不开「效率模式」，主窗口照常显示
    }

    public static void Dispose()
    {
        _icon?.Dispose();
        _icon = null;
    }

    /// 数据变了（连接、登录态、即将开启）：重建菜单
    public static void Refresh()
    {
        if (_icon is null) return;
        _icon.ContextFlyout = Menu();
        _icon.ToolTipText = M.Health.Online == false ? "HelloTime Pro · 后端离线" : $"HelloTime Pro · 后端在线 · {M.Health.BackendName ?? "…"}";
    }

    private static MenuFlyoutItem Item(string text, Action act, string? kbd = null) => new()
    {
        Text = kbd is null ? text : $"{text}\t{kbd}",
        Command = new RelayCommand(() =>
        {
            App.Main?.BringToFront();
            act();
        }),
    };

    private static MenuFlyout Menu()
    {
        var m = new MenuFlyout();
        var status = M.Health.Online == false ? "● 后端离线" : $"● 后端在线 · {M.Health.BackendName ?? "…"}";
        m.Items.Add(new MenuFlyoutItem { Text = "HelloTime Pro", IsEnabled = false });
        m.Items.Add(new MenuFlyoutItem { Text = status, IsEnabled = false });
        m.Items.Add(new MenuFlyoutSeparator());
        if (M.Session.IsLoggedIn)
        {
            m.Items.Add(new MenuFlyoutItem { Text = "即将开启（我创建的 · 我收藏的）", IsEnabled = false });
            if (M.Upcoming.Count == 0)
                m.Items.Add(new MenuFlyoutItem { Text = "    没有等待中的胶囊", IsEnabled = false });
            var now = DateTimeOffset.Now;
            foreach (var c in M.Upcoming)
            {
                var code = c.Code;
                m.Items.Add(Item($"    {c.Title}", () => M.OpenCapsule(code), Fmt.CdShort(c.OpenAt, now)));
            }
            m.Items.Add(new MenuFlyoutSeparator());
        }
        m.Items.Add(Item("写一枚…", () => M.Go(Section.Create), "Ctrl+N"));
        m.Items.Add(Item("开启胶囊…", () => M.Go(Section.Open), "Ctrl+O"));
        m.Items.Add(Item("导出胶囊…", () => M.RequestExport(), "Ctrl+E"));
        m.Items.Add(new MenuFlyoutSeparator());
        m.Items.Add(Item("打开主窗口", () => { }));
        m.Items.Add(new MenuFlyoutItem
        {
            Text = "退出 HelloTime Pro",
            Command = new RelayCommand(() => { Dispose(); Application.Current.Exit(); }),
        });
        return m;
    }
}
