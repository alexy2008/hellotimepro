// ============================================================
// 界面小工具：拼常用元素（徽章、图标、文字、空态）。代码里搭界面时用。
// 颜色一律走 Themes/Theme.xaml 里的样式（样式里写 ThemeResource），切换明暗时元素自动重新取色——
// 代码里直接取画刷拿到的是某一时刻的颜色，不会跟着变。
// ============================================================

using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;

namespace HelloTimePro.Controls;

public enum BadgeKind { Plain, Night, Dawn, Hot, Mine }

public static class Ui
{
    public static Style Style(string key) => (Style)Application.Current.Resources[key];

    /// 夜 / 晨两种文字色（给 Run 这类用不了样式的地方）：按元素当前的明暗取
    public static SolidColorBrush Ink(FrameworkElement el, bool warm)
    {
        bool dark = el.ActualTheme != ElementTheme.Light;
        var c = warm ? (dark ? 0xFFCF8Au : 0x9A4E05u) : (dark ? 0x9CC8FFu : 0x1D4F91u);
        return new SolidColorBrush(Windows.UI.Color.FromArgb(255, (byte)(c >> 16), (byte)(c >> 8), (byte)c));
    }

    public static FontFamily Font(string key) => (FontFamily)Application.Current.Resources[key];

    public static TextBlock Text(string text, string style = "BodyTextBlockStyle")
        => new() { Text = text, Style = Style(style), TextWrapping = TextWrapping.Wrap };

    public static InputScope Scope(InputScopeNameValue v)
    {
        var s = new InputScope();
        s.Names.Add(new InputScopeName(v));
        return s;
    }

    /// Segoe Fluent Icons 字形
    public static FontIcon Icon(string glyph, double size = 16, string? style = null)
    {
        var i = new FontIcon { Glyph = glyph, FontSize = size };
        if (style is not null) i.Style = Style(style);
        return i;
    }

    public static Border Badge(string text, BadgeKind kind = BadgeKind.Plain) => new()
    {
        Style = Style("Badge" + kind),
        Child = new TextBlock { Text = text, Style = Style("Badge" + kind + "Text") },
    };

    public static Border Card(UIElement child, double pad = 16) => new()
    {
        Style = Style("CardBorder"),
        Padding = new Thickness(pad),
        Child = child,
    };

    /// 空态：一扇小窗 + 标题 + 说明 + 可选按钮
    public static StackPanel Empty(string title, string text, string? action = null, Action? onAction = null, bool accent = false)
    {
        var p = new StackPanel { Spacing = 8, HorizontalAlignment = HorizontalAlignment.Center, Padding = new Thickness(0, 40, 0, 40) };
        p.Children.Add(new SkyView { Width = 72, Height = 72, CornerRadius = new CornerRadius(12), Progress = 0.4, Mullion = true, HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 0, 0, 6) });
        p.Children.Add(new TextBlock { Text = title, Style = Style("SubtitleTextBlockStyle"), HorizontalAlignment = HorizontalAlignment.Center });
        p.Children.Add(new TextBlock { Text = text, Style = Style("Lede"), HorizontalAlignment = HorizontalAlignment.Center, TextAlignment = TextAlignment.Center, MaxWidth = 420 });
        if (action is not null)
        {
            var b = new Button { Content = action, HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 6, 0, 0) };
            if (accent) b.Style = Style("AccentButtonStyle");
            b.Click += (_, _) => onAction?.Invoke();
            p.Children.Add(b);
        }
        return p;
    }

    public static Button IconButton(string glyph, string label, Action click, bool accent = false)
    {
        var sp = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        sp.Children.Add(Icon(glyph, 14));
        sp.Children.Add(new TextBlock { Text = label });
        var b = new Button { Content = sp };
        if (accent) b.Style = Style("AccentButtonStyle");
        b.Click += (_, _) => click();
        return b;
    }
}

/// 常用字形（Segoe Fluent Icons）
public static class Glyph
{
    public const string Home = "", Grid = "", Edit = "", Key = "", Info = "";
    public const string Capsule = "", Heart = "", HeartFill = "", Settings = "", Contact = "";
    public const string Theme = "", Copy = "", Share = "", Calendar = "", Clock = "";
    public const string Hourglass = "", Delete = "", Refresh = "", Search = "", Sparkle = "";
    public const string Lock = "", Globe = "", People = "", SignOut = "", Back = "";
    public const string Code = "", Database = "", Branch = "", Cpu = "", Up = "", Down = "";
}
