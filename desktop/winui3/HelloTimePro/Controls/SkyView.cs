// ============================================================
// 「破晓」天幕：夜空 + 地平线 + 藏在地平线下的太阳。
// - Progress（0…1）：封存走过的比例，越大地平线越亮、太阳越高（仍在地平线下）
// - Dawn（0…1）：晨光层的不透明度；开启后为 1，太阳升到地平线上
// - Mullion：十字窗棂的竖线（首页的窗、小图标）
// 颜色按当前明暗各取一套（ActualThemeChanged 时重建）。太阳、晨光层、光晕作为属性暴露出来，
// 详情页的开启动画直接对它们的 Composition Visual 做动画。
// ============================================================

using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Shapes;
using Windows.Foundation;
using Windows.UI;

namespace HelloTimePro.Controls;

public sealed partial class SkyView : Grid
{
    private readonly Rectangle _night = new(), _dawn = new(), _ground = new(), _groundLine = new() { Height = 1 }, _mullion = new() { Width = 2 };
    public Ellipse Sun { get; } = new();
    public Ellipse Halo { get; } = new();
    public Ellipse Glow { get; } = new();
    public Rectangle DawnLayer => _dawn;

    public static readonly DependencyProperty ProgressProperty = DependencyProperty.Register(nameof(Progress), typeof(double), typeof(SkyView), new PropertyMetadata(0.3, Changed));
    public static readonly DependencyProperty DawnProperty = DependencyProperty.Register(nameof(Dawn), typeof(double), typeof(SkyView), new PropertyMetadata(0.0, Changed));
    /// 太阳升起的程度（0…1）；NaN = 跟着 Dawn 走。最后一小时天先亮、太阳仍压在地平线上，开启时才升起
    public static readonly DependencyProperty RisenProperty = DependencyProperty.Register(nameof(Risen), typeof(double), typeof(SkyView), new PropertyMetadata(double.NaN, Changed));
    public static readonly DependencyProperty SunSizeProperty = DependencyProperty.Register(nameof(SunSize), typeof(double), typeof(SkyView), new PropertyMetadata(46.0, Changed));
    public static readonly DependencyProperty GroundRatioProperty = DependencyProperty.Register(nameof(GroundRatio), typeof(double), typeof(SkyView), new PropertyMetadata(0.24, Changed));
    public static readonly DependencyProperty MullionProperty = DependencyProperty.Register(nameof(Mullion), typeof(bool), typeof(SkyView), new PropertyMetadata(false, Changed));

    public double Progress { get => (double)GetValue(ProgressProperty); set => SetValue(ProgressProperty, value); }
    public double Dawn { get => (double)GetValue(DawnProperty); set => SetValue(DawnProperty, value); }
    public double Risen { get => (double)GetValue(RisenProperty); set => SetValue(RisenProperty, value); }
    public double SunSize { get => (double)GetValue(SunSizeProperty); set => SetValue(SunSizeProperty, value); }
    public double GroundRatio { get => (double)GetValue(GroundRatioProperty); set => SetValue(GroundRatioProperty, value); }
    public bool Mullion { get => (bool)GetValue(MullionProperty); set => SetValue(MullionProperty, value); }

    private static void Changed(DependencyObject d, DependencyPropertyChangedEventArgs e) => ((SkyView)d).Layout();

    public SkyView()
    {
        IsHitTestVisible = false;
        foreach (var el in new UIElement[] { _night, _dawn, Glow, Halo, Sun, _ground, _groundLine, _mullion }) Children.Add(el);
        foreach (var el in new FrameworkElement[] { Glow, Halo, Sun, _ground, _groundLine })
            el.VerticalAlignment = VerticalAlignment.Bottom;
        Glow.HorizontalAlignment = Halo.HorizontalAlignment = Sun.HorizontalAlignment = HorizontalAlignment.Center;
        _mullion.HorizontalAlignment = HorizontalAlignment.Center;
        _mullion.Fill = new SolidColorBrush(Color.FromArgb(46, 255, 255, 255));
        SizeChanged += (_, _) => Layout();
        ActualThemeChanged += (_, _) => Paint();
        Loaded += (_, _) => { Paint(); Layout(); };
        // 圆角裁剪（Composition 的圆角矩形几何裁剪，光晕、太阳不会溢出圆角）
        SizeChanged += (_, e) => RoundClip(this, e.NewSize, CornerRadius.TopLeft);
    }

    public static void RoundClip(UIElement el, Size size, double radius)
    {
        var v = Microsoft.UI.Xaml.Hosting.ElementCompositionPreview.GetElementVisual(el);
        var c = v.Compositor;
        var g = c.CreateRoundedRectangleGeometry();
        g.Size = new System.Numerics.Vector2((float)size.Width, (float)size.Height);
        g.CornerRadius = new System.Numerics.Vector2((float)radius, (float)radius);
        v.Clip = c.CreateGeometricClip(g);
    }

    private bool Dark => ActualTheme != ElementTheme.Light;

    private static Color C(uint rgb, byte a = 255) => Color.FromArgb(a, (byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb);

    private static LinearGradientBrush Vertical(params (double, Color)[] stops)
    {
        var b = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(0, 1) };
        foreach (var (o, c) in stops) b.GradientStops.Add(new GradientStop { Offset = o, Color = c });
        return b;
    }

    private static RadialGradientBrush Radial(Point center, params (double, Color)[] stops)
    {
        var b = new RadialGradientBrush { Center = center, GradientOrigin = center, RadiusX = 0.5, RadiusY = 0.5 };
        foreach (var (o, c) in stops) b.GradientStops.Add(new GradientStop { Offset = o, Color = c });
        return b;
    }

    private void Paint()
    {
        bool dark = Dark;
        _night.Fill = dark
            ? Vertical((0, C(0x0D1A33)), (0.7, C(0x1C355B)), (1, C(0x3C5F8D)))
            : Vertical((0, C(0x9FB6D8)), (0.7, C(0xCDDBEE)), (1, C(0x7D98BF)));
        _dawn.Fill = dark
            ? Vertical((0, C(0x2F4F7D)), (0.85, C(0xF5A65B)))
            : Vertical((0, C(0xB9CDE8)), (0.85, C(0xFFD29A)));
        var sun = dark ? C(0xFFC56B) : C(0xFFB347);
        Sun.Fill = Radial(new Point(0.4, 0.4), (0, C(0xFFF1D1)), (0.6, sun), (1, C(0xF08B3A)));
        Halo.Fill = Radial(new Point(0.5, 0.5), (0, C(0xFFBE6E, 150)), (0.45, C(0xFFBE6E, 60)), (1, C(0xFFBE6E, 0)));
        _ground.Fill = dark
            ? Vertical((0, C(0x0E1628)), (1, C(0x0A1222)))
            : Vertical((0, C(0x5D7397)), (1, C(0x4B5F80)));
        Layout();
    }

    private void Layout()
    {
        double h = ActualHeight, w = ActualWidth;
        if (h <= 0 || w <= 0) return;
        double p = Math.Clamp(Progress, 0, 1), dawn = Math.Clamp(Dawn, 0, 1), s = SunSize;
        double groundH = h * GroundRatio;

        _dawn.Opacity = dawn;
        _ground.Height = groundH;
        _groundLine.Margin = new Thickness(0, 0, 0, groundH);
        _groundLine.Fill = new SolidColorBrush(C(0xFFD6A0, (byte)(255 * Math.Min(1, 0.15 + Math.Max(p, dawn) * 0.5))));
        _mullion.Visibility = Mullion ? Visibility.Visible : Visibility.Collapsed;

        // 太阳：封存时在地平线下，随进度抬升；开启后升到地平线上
        double sealedBottom = groundH - s + p * s * 0.65;
        double risenBottom = groundH + s * 0.55;
        double risen = double.IsNaN(Risen) ? dawn : Math.Clamp(Risen, 0, 1);
        double bottom = sealedBottom + (risenBottom - sealedBottom) * risen;
        Sun.Width = Sun.Height = s;
        Sun.Margin = new Thickness(0, 0, 0, bottom);
        Halo.Width = Halo.Height = s * 2.6;
        Halo.Margin = new Thickness(0, 0, 0, bottom - s * 0.8);
        Halo.Opacity = 0.55 + 0.45 * Math.Max(p, dawn);

        // 地平线上的暖光：进度越大越亮
        Glow.Width = w * 1.2;
        Glow.Height = h * 0.6;
        Glow.Margin = new Thickness(-w * 0.1, 0, -w * 0.1, groundH - h * 0.3);
        Glow.Fill = Radial(new Point(0.5, 0.5), (0, C(0xFFBE6E, (byte)(255 * (0.12 + Math.Max(p, dawn) * 0.55)))), (0.7, C(0xFFBE6E, 0)));
    }
}
