// ============================================================
// Debug 截图巡检（对照 swiftui 的 SnapshotTour）：
//   HT_SNAPSHOT_DIR=/tmp/shots ./run   # 远端走一遍各页面，每页存一张 PNG，./run 拉回本机后退出
//   可选 HT_SNAPSHOT_EMAIL / HT_SNAPSHOT_PASSWORD：先登录（演示账号见 spec/db/seed_demo.py）
//   可选 HT_SNAPSHOT_APPEARANCE=light|dark
// 只用 RenderTargetBitmap 渲染自己的窗口内容（不截屏幕）：Mica 背景与弹出的对话框不在位图里。
// ============================================================

#if DEBUG
using System.Runtime.InteropServices.WindowsRuntime;
using HelloTime.Core;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Graphics.Imaging;
using Windows.Storage.Streams;

namespace HelloTimePro.Services;

public static class SnapshotTour
{
    private static string? Env(string k) => Environment.GetEnvironmentVariable(k) is { Length: > 0 } v ? v : null;

    public static async Task RunIfRequested()
    {
        if (Env("HT_SNAPSHOT_DIR") is not { } dir) return;
        Directory.CreateDirectory(dir);
        var M = AppModel.Shared;
        var w = App.Main!;
        using var log = new StreamWriter(Path.Combine(dir, "tour.log")) { AutoFlush = true };
        void Log(string s) => log.WriteLine($"{DateTime.Now:HH:mm:ss.fff} {s}");
        try
        {
            if (Env("HT_SNAPSHOT_APPEARANCE") is { } a) { M.Prefs.Appearance = a; w.ApplyAppearance(); w.ReloadCurrent(); }
            var suffix = Env("HT_SNAPSHOT_APPEARANCE") ?? "system";
            // Mica 渲染不进位图：巡检时垫一层接近 Mica 的实色，截出来才看得清
            if (w.Content is Microsoft.UI.Xaml.Controls.Panel root)
                root.Background = new Microsoft.UI.Xaml.Media.SolidColorBrush(w.IsDark ? Windows.UI.Color.FromArgb(255, 32, 32, 32) : Windows.UI.Color.FromArgb(255, 243, 243, 243));
            await Task.Delay(3000);
            Log($"health online={M.Health.Online} backend={M.Health.BackendName}");
            await Shot(w, dir, $"01-home-{suffix}", Log);

            if (Env("HT_SNAPSHOT_EMAIL") is { } email && Env("HT_SNAPSHOT_PASSWORD") is { } pwd)
            {
                try { await M.Session.Login(email, pwd); Log($"login ok {M.Session.User?.Nickname}"); }
                catch (Exception e) { Log("login failed: " + e.Message); }
                await Task.Delay(1500);
            }

            M.Go(Section.Plaza);
            await Task.Delay(2500);
            await Shot(w, dir, $"02-plaza-{suffix}", Log);

            var sealedOne = M.Plaza.Items.FirstOrDefault(i => !i.IsOpened);
            if (sealedOne is not null)
            {
                M.OpenCapsule(sealedOne.Code);
                await Task.Delay(2500);
                await Shot(w, dir, $"03-detail-sealed-{suffix}", Log);
            }
            var opened = M.Plaza.Items.FirstOrDefault(i => i.IsOpened);
            if (opened is not null)
            {
                M.OpenCapsule(opened.Code, play: true);
                await Task.Delay(1900);
                await Shot(w, dir, $"04-detail-opening-{suffix}", Log);
                await Task.Delay(4500);
                await Shot(w, dir, $"05-detail-opened-{suffix}", Log);
            }

            foreach (var (s, name) in new[] { (Section.Create, "06-create"), (Section.Open, "07-open"), (Section.About, "08-about"), (Section.Mine, "09-mine"), (Section.Favs, "10-favs"), (Section.Settings, "11-settings") })
            {
                if (s.NeedsLogin() && !M.Session.IsLoggedIn) continue;
                M.Go(s);
                await Task.Delay(2500);
                await Shot(w, dir, $"{name}-{suffix}", Log);
                if (s == Section.Settings) Dump(w.Content, 0, Log);
            }

            // 导出对话框（ContentDialog 在弹出层里，单独渲染）
            M.RequestExport();
            await Task.Delay(1500);
            await ShotPopups(w, dir, $"13-export-{suffix}", Log);
            Dialogs.HideCurrent();
            await Task.Delay(500);

            if (Env("HT_SNAPSHOT_WRITE") is not null && M.Session.IsLoggedIn) await WriteTour(M, w, dir, suffix, Log);

            // 收起成图标窄栏
            M.Go(Section.Home);
            w.SetPaneOpen(false);
            await Task.Delay(1500);
            await Shot(w, dir, $"12-home-compact-{suffix}", Log);
            w.SetPaneOpen(true);
            Log("done");
        }
        catch (Exception e)
        {
            Log("tour failed: " + e);
        }
        if (Env("HT_SNAPSHOT_KEEP") is null) Application.Current.Exit();
    }

    /// 写路径：封存一枚 70 秒后开启的私密胶囊 → 封存动画与回执 → 最后一分钟 → 到点自动开启 → 删除
    private static async Task WriteTour(AppModel M, MainWindow w, string dir, string suffix, Action<string> Log)
    {
        M.Go(Section.Create);
        await Task.Delay(1500);
        M.Draft.Title = "WinUI 巡检 · 七十秒后的你";
        M.Draft.Content = "这是一枚截图巡检用的私密胶囊。\n七十秒后它会自己打开，然后被删除。";
        M.Draft.InPlaza = false;
        M.Draft.SetOpenAt(DateTimeOffset.Now.AddSeconds(70));
        await Task.Delay(500);
        if (w.CurrentPage is not Views.CreatePage cp) { Log("not on create page"); return; }
        var seal = cp.Seal();
        await Task.Delay(1600);
        await Shot(w, dir, $"14-sealing-{suffix}", Log);
        await Task.Delay(2600);
        await ShotPopups(w, dir, $"15-receipt-{suffix}", Log);
        var code = M.LastReceiptCode;
        Log($"sealed {code}");
        Dialogs.HideCurrent();
        await seal;
        if (code is null) return;
        M.OpenCapsule(code);
        await Task.Delay(3000);
        await Shot(w, dir, $"16-last-minute-{suffix}", Log);
        CapsuleDetail? d = null;
        for (int i = 0; i < 60; i++)
        {
            await Task.Delay(2000);
            try { d = await M.Api.Capsule(code); } catch { }
            if (d?.IsOpened == true) break;
        }
        await Task.Delay(6000);
        await Shot(w, dir, $"17-auto-opened-{suffix}", Log);
        if (d is not null)
        {
            try { await M.Api.DeleteMine(d.Id); Log($"deleted {code}"); } catch (Exception e) { Log("delete failed: " + e.Message); }
        }
    }

    private static async Task ShotPopups(MainWindow w, string dir, string name, Action<string> log)
    {
        var popups = Microsoft.UI.Xaml.Media.VisualTreeHelper.GetOpenPopupsForXamlRoot(w.Content.XamlRoot);
        int i = 0;
        foreach (var p in popups)
            if (p.Child is { } c) await Render(c, dir, i++ == 0 ? name : $"{name}-{i}", log);
        if (i == 0) log($"shot {name}: no popup open");
    }

    /// 版面排查：逐层打印元素类型、名字与实际宽度（只打宽度超过 900 的分支）
    private static void Dump(DependencyObject el, int depth, Action<string> log)
    {
        if (depth > 22) return;
        int n = Microsoft.UI.Xaml.Media.VisualTreeHelper.GetChildrenCount(el);
        for (int i = 0; i < n; i++)
        {
            var c = Microsoft.UI.Xaml.Media.VisualTreeHelper.GetChild(el, i);
            if (c is FrameworkElement fe && fe.ActualWidth > 900)
            {
                var at = fe.TransformToVisual(null).TransformPoint(new Windows.Foundation.Point(0, 0));
                log($"{new string(' ', depth)}{fe.GetType().Name} '{fe.Name}' x={at.X:0} w={fe.ActualWidth:0} desired={fe.DesiredSize.Width:0}");
                Dump(c, depth + 1, log);
            }
        }
    }

    private static Task Shot(MainWindow w, string dir, string name, Action<string> log) => Render(w.Content, dir, name, log);

    private static async Task Render(UIElement root, string dir, string name, Action<string> log)
    {
        try
        {
            var rtb = new RenderTargetBitmap();
            await rtb.RenderAsync(root);
            var pixels = await rtb.GetPixelsAsync();
            using var stream = new InMemoryRandomAccessStream();
            var enc = await BitmapEncoder.CreateAsync(BitmapEncoder.PngEncoderId, stream);
            enc.SetPixelData(BitmapPixelFormat.Bgra8, BitmapAlphaMode.Premultiplied, (uint)rtb.PixelWidth, (uint)rtb.PixelHeight, 96, 96, pixels.ToArray());
            await enc.FlushAsync();
            var bytes = new byte[stream.Size];
            using var reader = new DataReader(stream.GetInputStreamAt(0));
            await reader.LoadAsync((uint)stream.Size);
            reader.ReadBytes(bytes);
            await File.WriteAllBytesAsync(Path.Combine(dir, name + ".png"), bytes);
            log($"shot {name} {rtb.PixelWidth}x{rtb.PixelHeight}");
        }
        catch (Exception e)
        {
            log($"shot {name} failed: {e.Message}");
        }
    }
}
#endif
