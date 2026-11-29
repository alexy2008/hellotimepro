// ============================================================
// 导出胶囊（spec/desktop/shell.md §3.2–3.3 的原生做法）：
// - 直接调 GET /capsules/{code}（Web 壳要借主窗口页面同源取数，原生端不需要）
// - PNG：把一张卡片挂到离屏画布上，RenderTargetBitmap 渲染（2 倍像素）后用 BitmapEncoder 编成 PNG
// - 保存用系统的 FileSavePicker（默认「下载」目录）；非打包应用要先把窗口句柄交给它
// ============================================================

using HelloTime.Core;
using HelloTimePro.Controls;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using System.Runtime.InteropServices.WindowsRuntime;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Graphics.Imaging;
using Windows.Storage;
using Windows.Storage.Pickers;
using Windows.Storage.Streams;
using Windows.UI;

namespace HelloTimePro.Services;

public static class Exporter
{
    /// 返回保存的路径；用户取消返回 null
    public static async Task<string?> Run(string code, ExportFormat format)
    {
        byte[] raw;
        try
        {
            raw = await AppModel.Shared.Api.CapsuleRawResponse(code);
        }
        catch (ApiError e) when (e.IsNotFound)
        {
            throw new ApiError(404, "NOT_FOUND", "查无此胶囊");
        }
        var detail = CapsuleExport.DecodeDetail(raw);
        var now = DateTimeOffset.Now;
        byte[] data = format switch
        {
            ExportFormat.Json => System.Text.Encoding.UTF8.GetBytes(CapsuleExport.ExportJson(raw, now)),
            ExportFormat.Markdown => System.Text.Encoding.UTF8.GetBytes(CapsuleExport.Markdown(raw, now)),
            _ => await Png(detail),
        };

        var picker = new FileSavePicker
        {
            SuggestedStartLocation = PickerLocationId.Downloads,
            SuggestedFileName = $"capsule-{code}",
        };
        picker.FileTypeChoices.Add(CapsuleExport.Label(format), ["." + CapsuleExport.Extension(format)]);
        WinRT.Interop.InitializeWithWindow.Initialize(picker, WinRT.Interop.WindowNative.GetWindowHandle(App.Main!));
        var file = await picker.PickSaveFileAsync();
        if (file is null) return null;
        await FileIO.WriteBytesAsync(file, data);
        return file.Path;
    }

    /// 卡片图：胶囊码与标题清晰可读，背景用当前明暗的夜色 / 晨光渐变
    private static async Task<byte[]> Png(CapsuleDetail c)
    {
        var card = ExportCard.Create(c, App.Main!.IsDark);
        var host = App.Main.Offscreen;
        Canvas.SetLeft(card, -4000);
        host.Children.Add(card);
        try
        {
            card.UpdateLayout();
            await Task.Delay(250);   // 等头像 SVG 解码
            var rtb = new RenderTargetBitmap();
            await rtb.RenderAsync(card, (int)card.ActualWidth * 2, (int)card.ActualHeight * 2);
            var pixels = await rtb.GetPixelsAsync();
            using var stream = new InMemoryRandomAccessStream();
            var enc = await BitmapEncoder.CreateAsync(BitmapEncoder.PngEncoderId, stream);
            enc.SetPixelData(BitmapPixelFormat.Bgra8, BitmapAlphaMode.Premultiplied, (uint)rtb.PixelWidth, (uint)rtb.PixelHeight, 192, 192, pixels.ToArray());
            await enc.FlushAsync();
            var bytes = new byte[stream.Size];
            using var reader = new DataReader(stream.GetInputStreamAt(0));
            await reader.LoadAsync((uint)stream.Size);
            reader.ReadBytes(bytes);
            return bytes;
        }
        catch (Exception)
        {
            throw new ApiError(0, null, "出图失败");
        }
        finally
        {
            host.Children.Remove(card);
        }
    }
}

/// 出图用的卡片（实色渐变，不依赖 Mica / Acrylic，这两者截不进位图）
public static class ExportCard
{
    public static Border Create(CapsuleDetail c, bool dark)
    {
        var card = new Border();
        card.RequestedTheme = dark ? ElementTheme.Dark : ElementTheme.Light;
        card.Width = 520;
        card.Padding = new Thickness(28);
        card.CornerRadius = new CornerRadius(16);
        card.BorderThickness = new Thickness(1.5);
        Color A(uint rgb, byte a = 255) => Color.FromArgb(a, (byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb);
        bool warm = c.IsOpened;
        card.Background = new LinearGradientBrush
        {
            StartPoint = new Windows.Foundation.Point(0, 0), EndPoint = new Windows.Foundation.Point(1, 1),
            GradientStops =
            {
                new GradientStop { Offset = 0, Color = dark ? A(warm ? 0x2A2118u : 0x10283Au) : A(warm ? 0xFBE9D6u : 0xDDE8F7u) },
                new GradientStop { Offset = 1, Color = dark ? A(0x0B1520) : A(0xF4F7FA) },
            },
        };
        card.BorderBrush = new SolidColorBrush(warm ? A(0xF6B25E, 130) : A(0x4C8CDC, 130));
        var ink = new SolidColorBrush(dark ? A(0xFFFFFF) : A(0x1A1A1A));
        var dim = new SolidColorBrush(dark ? A(0xFFFFFF, 160) : A(0x000000, 150));

        var sp = new StackPanel { Spacing = 14 };
        var head = new Grid();
        var badges = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
        badges.Children.Add(Ui.Badge(c.IsOpened ? "已开启" : "封存中", c.IsOpened ? BadgeKind.Dawn : BadgeKind.Night));
        badges.Children.Add(Ui.Badge(c.InPlaza ? "广场公开" : "仅凭码可见"));
        head.Children.Add(badges);
        head.Children.Add(new TextBlock { Text = "HelloTime Pro", FontSize = 12, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, Foreground = dim, HorizontalAlignment = HorizontalAlignment.Right });
        sp.Children.Add(head);
        sp.Children.Add(new TextBlock { Text = c.Title, FontSize = 26, FontWeight = Microsoft.UI.Text.FontWeights.Bold, Foreground = ink, TextWrapping = TextWrapping.Wrap, FontFamily = Ui.Font("DisplayFont") });
        var who = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        who.Children.Add(new AvatarView { AvatarId = c.Creator.AvatarId, Size = 22 });
        who.Children.Add(new TextBlock { Text = $"来自 {c.Creator.Nickname} · 封存于 {Fmt.Date(c.CreatedAt)}", Foreground = dim, VerticalAlignment = VerticalAlignment.Center });
        sp.Children.Add(who);
        sp.Children.Add(c.Content is { } text
            ? new TextBlock { Text = text, FontSize = 15, LineHeight = 26, Foreground = ink, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 6, 0, 6) }
            : new TextBlock { Text = $"将于 {Fmt.Full(c.OpenAt)} 开启", FontSize = 15, Foreground = new SolidColorBrush(dark ? A(0x9CC8FF) : A(0x1D4F91)), Margin = new Thickness(0, 6, 0, 6) });
        sp.Children.Add(new Microsoft.UI.Xaml.Shapes.Rectangle { Height = 1, Fill = new SolidColorBrush(dark ? A(0xFFFFFF, 40) : A(0x000000, 30)) });
        var foot = new Grid();
        foot.Children.Add(new TextBlock { Text = c.Code, FontFamily = Ui.Font("MonoFont"), FontSize = 22, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, CharacterSpacing = 300, Foreground = ink });
        foot.Children.Add(new TextBlock { Text = $"♥ {c.FavoriteCount}", Foreground = new SolidColorBrush(A(0xFF6B88)), HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Center });
        sp.Children.Add(foot);
        card.Child = sp;
        return card;
    }
}
