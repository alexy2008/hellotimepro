// ============================================================
// 头像：主色圆底 + 白色单线徽记（spec/avatars/v2 的 SVG，./build 同步到 Assets/Avatars）。
// SVG 只用 currentColor 描边，这里把 currentColor 换成白色后交给 SvgImageSource 原生渲染。
// ============================================================

using System.Text;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Microsoft.UI.Xaml.Shapes;
using Windows.Storage.Streams;
using Windows.UI;

namespace HelloTimePro.Controls;

public static class AvatarCatalog
{
    public static readonly (string Id, string Name, uint Color)[] All =
    [
        ("neo", "新生", 0x4A7C59), ("specter", "幽影", 0x7A6A9C), ("glyph", "符文", 0x2F607F), ("pulse", "心跳", 0xB24A5C),
        ("circuit", "电路", 0x3B7C76), ("nova", "新星", 0xB07F24), ("oracle", "神谕", 0x444F92), ("drift", "漂流", 0x66757F),
        ("echo", "回声", 0xA3613A), ("void", "深渊", 0x3A3944),
    ];

    public static Color ColorOf(string id)
    {
        var c = All.FirstOrDefault(a => a.Id == id).Color;
        if (c == 0) c = 0x66757F;
        return Color.FromArgb(255, (byte)(c >> 16), (byte)(c >> 8), (byte)c);
    }

    public static string NameOf(string id) => All.FirstOrDefault(a => a.Id == id).Name ?? id;

    /// 导航栏里用的头像图标：圆底 + 白线徽记合成一张 SVG（ImageIcon 只收图片源，窄栏里也能显示）
    public static SvgImageSource? BadgeSource(string id)
    {
        if (WhiteSvg(id) is not { } svg) return null;
        int a = svg.IndexOf('>', svg.IndexOf("<svg", StringComparison.Ordinal)) + 1, b = svg.LastIndexOf("</svg>", StringComparison.Ordinal);
        if (a <= 0 || b < a) return null;
        var c = ColorOf(id);
        var doc = $"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><circle cx=\"12\" cy=\"12\" r=\"12\" fill=\"#{c.R:X2}{c.G:X2}{c.B:X2}\"/>" +
                  $"<g transform=\"translate(4.8 4.8) scale(0.6)\" fill=\"none\" stroke=\"#FFFFFF\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\">{svg[a..b]}</g></svg>";
        var src = new SvgImageSource { RasterizePixelWidth = 48, RasterizePixelHeight = 48 };
        _ = Load(src, doc);
        return src;
    }

    internal static async Task Load(SvgImageSource src, string svg)
    {
        using var stream = new InMemoryRandomAccessStream();
        using (var w = new DataWriter(stream.GetOutputStreamAt(0)))
        {
            w.WriteBytes(Encoding.UTF8.GetBytes(svg));
            await w.StoreAsync();
            await w.FlushAsync();
        }
        stream.Seek(0);
        await src.SetSourceAsync(stream);
    }

    private static readonly Dictionary<string, string?> Svg = [];

    /// 白色线条版的 SVG 文本（读一次缓存）
    public static string? WhiteSvg(string id)
    {
        if (Svg.TryGetValue(id, out var s)) return s;
        try
        {
            var path = System.IO.Path.Combine(AppContext.BaseDirectory, "Assets", "Avatars", id + ".svg");
            s = File.ReadAllText(path).Replace("currentColor", "#FFFFFF");
        }
        catch { s = null; }
        return Svg[id] = s;
    }
}

public sealed partial class AvatarView : Grid
{
    private readonly Ellipse _bg = new();
    private readonly Image _img = new() { Stretch = Stretch.Uniform };
    private readonly TextBlock _fallback = new() { Foreground = new SolidColorBrush(Microsoft.UI.Colors.White), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold };

    public static readonly DependencyProperty AvatarIdProperty = DependencyProperty.Register(nameof(AvatarId), typeof(string), typeof(AvatarView), new PropertyMetadata("", (d, _) => ((AvatarView)d).Render()));
    public static readonly DependencyProperty SizeProperty = DependencyProperty.Register(nameof(Size), typeof(double), typeof(AvatarView), new PropertyMetadata(24.0, (d, _) => ((AvatarView)d).Render()));

    public string AvatarId { get => (string)GetValue(AvatarIdProperty); set => SetValue(AvatarIdProperty, value); }
    public double Size { get => (double)GetValue(SizeProperty); set => SetValue(SizeProperty, value); }

    public AvatarView()
    {
        Children.Add(_bg);
        Children.Add(_img);
        Children.Add(_fallback);
        Render();
    }

    private async void Render()
    {
        double s = Size;
        Width = Height = s;
        var c = AvatarCatalog.ColorOf(AvatarId);
        var light = Color.FromArgb(255, (byte)Math.Min(255, c.R + 40), (byte)Math.Min(255, c.G + 40), (byte)Math.Min(255, c.B + 40));
        _bg.Fill = new LinearGradientBrush
        {
            StartPoint = new Windows.Foundation.Point(0, 0), EndPoint = new Windows.Foundation.Point(1, 1),
            GradientStops = { new GradientStop { Offset = 0, Color = light }, new GradientStop { Offset = 1, Color = c } },
        };
        _img.Margin = new Thickness(s * 0.2);
        _fallback.FontSize = s * 0.45;
        var svg = string.IsNullOrEmpty(AvatarId) ? null : AvatarCatalog.WhiteSvg(AvatarId);
        if (svg is null)
        {
            _img.Source = null;
            _fallback.Text = AvatarCatalog.NameOf(AvatarId) is { Length: > 0 } n ? n[..1] : "";
            return;
        }
        _fallback.Text = "";
        try
        {
            var src = new SvgImageSource { RasterizePixelWidth = s * 2, RasterizePixelHeight = s * 2 };
            await AvatarCatalog.Load(src, svg);
            _img.Source = src;
        }
        catch
        {
            _fallback.Text = AvatarCatalog.NameOf(AvatarId)[..1];
        }
    }
}

/// 头像十选一
public sealed partial class AvatarPicker : UserControl
{
    private readonly Grid _grid = new() { ColumnSpacing = 6, RowSpacing = 6 };
    private readonly List<(string Id, Border Cell, TextBlock Name)> _cells = [];
    private string _selected = "neo";

    public event Action<string>? SelectedChanged;

    public string Selected
    {
        get => _selected;
        set { _selected = value; Refresh(); }
    }

    public AvatarPicker()
    {
        for (int i = 0; i < 5; i++) _grid.ColumnDefinitions.Add(new ColumnDefinition());
        _grid.RowDefinitions.Add(new RowDefinition());
        _grid.RowDefinitions.Add(new RowDefinition());
        for (int i = 0; i < AvatarCatalog.All.Length; i++)
        {
            var (id, name, _) = AvatarCatalog.All[i];
            var name0 = new TextBlock { Text = name, FontSize = 11, HorizontalAlignment = HorizontalAlignment.Center };
            var sp = new StackPanel { Spacing = 4, Padding = new Thickness(0, 8, 0, 6) };
            sp.Children.Add(new AvatarView { AvatarId = id, Size = 36, HorizontalAlignment = HorizontalAlignment.Center });
            sp.Children.Add(name0);
            var cell = new Border { Child = sp, CornerRadius = new CornerRadius(6), BorderThickness = new Thickness(1.5) };
            var btn = new Button { Content = cell, Padding = new Thickness(0), HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Stretch, Background = new SolidColorBrush(Microsoft.UI.Colors.Transparent), BorderThickness = new Thickness(0) };
            ToolTipService.SetToolTip(btn, name);
            btn.Click += (_, _) => { Selected = id; SelectedChanged?.Invoke(id); };
            Grid.SetColumn(btn, i % 5);
            Grid.SetRow(btn, i / 5);
            _grid.Children.Add(btn);
            _cells.Add((id, cell, name0));
        }
        Content = _grid;
        ActualThemeChanged += (_, _) => Refresh();
        Loaded += (_, _) => Refresh();
    }

    private void Refresh()
    {
        foreach (var (id, cell, name) in _cells)
        {
            bool on = id == _selected;
            cell.Style = Ui.Style(on ? "AccentStroke" : "NoStroke");
            name.Opacity = on ? 1 : 0.6;
        }
    }
}
