// ============================================================
// 地平线拨盘（自绘的开启时间选择器）：太阳沿半圆弧从左地平线（1 分钟后）经天顶滑到右地平线（10 年后）。
// - 对数刻度：1 分 / 1 小时 / 1 天 / 1 周 / 1 个月 / 半年 / 1 年 / 3 年 / 5 年 / 10 年，相邻锚点间按对数插值
// - 弧线从黄昏渐变到深夜——越远夜越深
// - 拖到整刻度附近磁吸，并用 ElementSoundPlayer 发一声轻响
// - 方向键 / 滚轮微调一个小刻度，PageUp / PageDown 跳一个锚点
// 边界照契约：≥ 此刻 + 61 秒，≤ 此刻往后 10 个日历年 − 5 分钟。
// ============================================================

using HelloTime.Core;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Shapes;
using Windows.Foundation;
using Windows.UI;
using Path = Microsoft.UI.Xaml.Shapes.Path;

namespace HelloTimePro.Controls;

public sealed partial class HorizonDial : UserControl
{
    private static readonly string[] Labels = ["1 分", "1 小时", "1 天", "1 周", "1 个月", "半年", "1 年", "3 年", "5 年", "10 年"];
    private static int Seg => Labels.Length - 1;

    private readonly Canvas _canvas = new() { Background = new SolidColorBrush(Color.FromArgb(0, 0, 0, 0)) };
    private readonly Path _track = new() { StrokeThickness = 10, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round };
    private readonly Path _value = new() { StrokeThickness = 10, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round };
    private readonly Line _horizon = new() { StrokeThickness = 1, Opacity = 0.5 };
    private readonly List<Line> _ticks = [];
    private readonly List<TextBlock> _labels = [];
    private readonly Grid _knob = new() { Width = 30, Height = 30 };
    private readonly TextBlock _centerBig = new() { FontSize = 20, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, HorizontalAlignment = HorizontalAlignment.Center };
    private readonly TextBlock _centerSmall = new() { Text = "后开启", FontSize = 12, HorizontalAlignment = HorizontalAlignment.Center };
    private readonly StackPanel _center = new();
    private bool _dragging;
    private int? _lastSnap;
    private DateTimeOffset _openAt = DateTimeOffset.Now.AddYears(1);

    /// 拖动 / 键盘改了时间（已取整、已夹在边界内）
    public event Action<DateTimeOffset>? Picked;

    public DateTimeOffset OpenAt
    {
        get => _openAt;
        set { _openAt = value; Render(); }
    }

    public HorizonDial()
    {
        Height = 240;
        IsTabStop = true;
        UseSystemFocusVisuals = true;
        _track.Style = Ui.Style("DialTrack");
        _horizon.Style = Ui.Style("DialTick");
        _centerSmall.Style = Ui.Style("TextTertiary");
        _center.Children.Add(_centerBig);
        _center.Children.Add(_centerSmall);
        _canvas.Children.Add(_horizon);
        _canvas.Children.Add(_track);
        _canvas.Children.Add(_value);
        for (int i = 0; i <= Seg; i++)
        {
            var l = new Line { StrokeThickness = 1.5 };
            l.Style = Ui.Style("DialTick");
            _ticks.Add(l);
            _canvas.Children.Add(l);
            for (int k = 1; k < 5 && i < Seg; k++)
            {
                var m = new Line { StrokeThickness = 1, Opacity = 0.6 };
                m.Style = Ui.Style("DialTick");
                _ticks.Add(m);
                _canvas.Children.Add(m);
            }
            var t = new TextBlock { Text = Labels[i], Style = Ui.Style("DialLabel") };
            _labels.Add(t);
            _canvas.Children.Add(t);
        }
        _canvas.Children.Add(_center);
        // 太阳旋钮：光晕 + 日轮
        _knob.Children.Add(new Ellipse { Width = 54, Height = 54, Margin = new Thickness(-12), Fill = Radial((0, 0xFFBE6E, 110), (1, 0xFFBE6E, 0)) });
        _knob.Children.Add(new Ellipse { Fill = Radial((0, 0xFFF1D1, 255), (0.6, 0xFFC56B, 255), (1, 0xF08B3A, 255)), Stroke = new SolidColorBrush(Color.FromArgb(200, 255, 255, 255)), StrokeThickness = 2 });
        _canvas.Children.Add(_knob);
        Content = _canvas;

        SizeChanged += (_, _) => Render();
        ActualThemeChanged += (_, _) => Render();
        PointerPressed += (_, e) => { _dragging = true; CapturePointer(e.Pointer); Focus(FocusState.Pointer); FromPoint(e.GetCurrentPoint(_canvas).Position); };
        PointerMoved += (_, e) => { if (_dragging) FromPoint(e.GetCurrentPoint(_canvas).Position); };
        PointerReleased += (_, e) => { _dragging = false; _lastSnap = null; ReleasePointerCapture(e.Pointer); };
        PointerCaptureLost += (_, _) => { _dragging = false; _lastSnap = null; };
        PointerWheelChanged += (_, e) => { Nudge(e.GetCurrentPoint(this).Properties.MouseWheelDelta > 0 ? 1 : -1, minor: true); e.Handled = true; };
        KeyDown += OnKey;
    }

    private static RadialGradientBrush Radial(params (double O, uint Rgb, byte A)[] stops)
    {
        var b = new RadialGradientBrush();
        foreach (var (o, rgb, a) in stops) b.GradientStops.Add(new GradientStop { Offset = o, Color = Color.FromArgb(a, (byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb) });
        return b;
    }

    // ---------- 刻度换算 ----------

    private static double[] Anchors(DateTimeOffset n) =>
    [
        60, 3600, 86400, 7 * 86400, 30 * 86400, 182 * 86400,
        (Fmt.AddCalendarYears(n, 1) - n).TotalSeconds, (Fmt.AddCalendarYears(n, 3) - n).TotalSeconds,
        (Fmt.AddCalendarYears(n, 5) - n).TotalSeconds, (Fmt.AddCalendarYears(n, 10) - n).TotalSeconds,
    ];

    public static double PosToSeconds(double p, DateTimeOffset now)
    {
        var a = Anchors(now);
        p = Math.Clamp(p, 0, 1);
        int i = Math.Min(Seg - 1, (int)Math.Floor(p * Seg));
        double t = p * Seg - i;
        return Math.Exp(Math.Log(a[i]) + (Math.Log(a[i + 1]) - Math.Log(a[i])) * t);
    }

    public static double SecondsToPos(double s, DateTimeOffset now)
    {
        var a = Anchors(now);
        s = Math.Clamp(s, a[0], a[Seg]);
        for (int i = 0; i < Seg; i++)
            if (s <= a[i + 1]) return (i + (Math.Log(s) - Math.Log(a[i])) / (Math.Log(a[i + 1]) - Math.Log(a[i]))) / Seg;
        return 1;
    }

    public static DateTimeOffset Clamp(DateTimeOffset t, DateTimeOffset now)
    {
        var lo = CreateModel.MinOpen(now);
        var hi = CreateModel.MaxOpen(now);
        return t < lo ? lo : t > hi ? hi : t;
    }

    /// 取整：1 小时内到分钟，1 天内到 5 分钟，再远到整点
    private static DateTimeOffset Round(DateTimeOffset t, DateTimeOffset now)
    {
        var l = t - now;
        var d = t.ToLocalTime();
        var r = new DateTimeOffset(d.Year, d.Month, d.Day, d.Hour, d.Minute, 0, d.Offset);
        if (l.TotalHours < 1) return r;
        if (l.TotalDays < 1) return r.AddMinutes(Math.Round(d.Minute / 5.0) * 5 - d.Minute);
        return r.AddMinutes(-d.Minute);
    }

    // ---------- 交互 ----------

    private (double W, double H, double R, double Cx, double Cy) Geo()
    {
        double w = ActualWidth, h = ActualHeight;
        double r = Math.Max(40, Math.Min(w / 2 - 34, h - 50));
        return (w, h, r, w / 2, h - 34);
    }

    private static double Angle(double p) => Math.PI * (1 - p);   // p=0 在左地平线，p=1 在右地平线，经过天顶

    private void FromPoint(Point pt)
    {
        var (_, _, _, cx, cy) = Geo();
        double x = pt.X - cx, y = cy - pt.Y;
        double a = Math.Atan2(Math.Max(0, y), x);
        double p = 1 - a / Math.PI;
        for (int i = 0; i <= Seg; i++)
        {
            if (Math.Abs(p - (double)i / Seg) < 0.012)
            {
                p = (double)i / Seg;
                if (_lastSnap != i)
                {
                    _lastSnap = i;
                    try { ElementSoundPlayer.Play(ElementSoundKind.Focus); } catch { }
                }
                break;
            }
        }
        var now = DateTimeOffset.Now;
        Set(Clamp(Round(now.AddSeconds(PosToSeconds(p, now)), now), now));
    }

    private void Nudge(int dir, bool minor)
    {
        var now = DateTimeOffset.Now;
        double p = SecondsToPos((_openAt - now).TotalSeconds, now);
        double step = minor ? 1.0 / Seg / 5 : 1.0 / Seg;
        p = minor ? p + dir * step : (Math.Round(p * Seg) + dir) / Seg;
        Set(Clamp(Round(now.AddSeconds(PosToSeconds(Math.Clamp(p, 0, 1), now)), now), now));
    }

    private void OnKey(object sender, KeyRoutedEventArgs e)
    {
        switch (e.Key)
        {
            case Windows.System.VirtualKey.Left or Windows.System.VirtualKey.Down: Nudge(-1, true); break;
            case Windows.System.VirtualKey.Right or Windows.System.VirtualKey.Up: Nudge(1, true); break;
            case Windows.System.VirtualKey.PageDown: Nudge(-1, false); break;
            case Windows.System.VirtualKey.PageUp: Nudge(1, false); break;
            default: return;
        }
        e.Handled = true;
    }

    private void Set(DateTimeOffset t)
    {
        _openAt = t;
        Render();
        Picked?.Invoke(t);
    }

    // ---------- 绘制 ----------

    private static PathGeometry Arc(double cx, double cy, double r, double x, double y)
    {
        var fig = new PathFigure { StartPoint = new Point(cx - r, cy), IsClosed = false, IsFilled = false };
        fig.Segments.Add(new ArcSegment { Point = new Point(x, y), Size = new Size(r, r), SweepDirection = SweepDirection.Clockwise, IsLargeArc = false });
        var g = new PathGeometry();
        g.Figures.Add(fig);
        return g;
    }

    public void Render()
    {
        var (w, h, r, cx, cy) = Geo();
        if (w <= 0 || h <= 0) return;
        var now = DateTimeOffset.Now;
        double p = SecondsToPos((_openAt - now).TotalSeconds, now);
        double a = Angle(p);
        double x = cx + r * Math.Cos(a), y = cy - r * Math.Sin(a);

        _track.Data = Arc(cx, cy, r, cx + r, cy - 0.001);
        _value.Data = Arc(cx, cy, r, x, y);
        // 渐变按绝对坐标铺：颜色随角度固定，不随弧长变化（黄昏 → 深夜）
        _value.Stroke = new LinearGradientBrush
        {
            MappingMode = BrushMappingMode.Absolute,
            StartPoint = new Point(cx - r, 0), EndPoint = new Point(cx + r, 0),
            GradientStops =
            {
                new GradientStop { Offset = 0, Color = Color.FromArgb(255, 0xF5, 0xA6, 0x5B) },
                new GradientStop { Offset = 0.5, Color = Color.FromArgb(255, 0x4C, 0x7F, 0xC0) },
                new GradientStop { Offset = 1, Color = Color.FromArgb(255, 0x1C, 0x35, 0x5B) },
            },
        };
        _horizon.X1 = cx - r - 30; _horizon.X2 = cx + r + 30; _horizon.Y1 = _horizon.Y2 = cy;

        int t = 0;
        for (int i = 0; i <= Seg; i++)
        {
            double aa = Angle((double)i / Seg), c = Math.Cos(aa), s = Math.Sin(aa);
            var tick = _ticks[t++];
            tick.X1 = cx + (r - 16) * c; tick.Y1 = cy - (r - 16) * s;
            tick.X2 = cx + (r - 24) * c; tick.Y2 = cy - (r - 24) * s;
            for (int k = 1; k < 5 && i < Seg; k++)
            {
                double ab = Angle((i + k / 5.0) / Seg);
                var m = _ticks[t++];
                m.X1 = cx + (r - 16) * Math.Cos(ab); m.Y1 = cy - (r - 16) * Math.Sin(ab);
                m.X2 = cx + (r - 20) * Math.Cos(ab); m.Y2 = cy - (r - 20) * Math.Sin(ab);
            }
            var lbl = _labels[i];
            lbl.Style = Ui.Style(Math.Abs((double)i / Seg - p) < 0.004 ? "DialLabelOn" : "DialLabel");
            lbl.Measure(new Size(200, 50));
            Canvas.SetLeft(lbl, cx + (r + 22) * c - lbl.DesiredSize.Width / 2);
            Canvas.SetTop(lbl, cy - (r + 22) * s - lbl.DesiredSize.Height / 2);
        }

        Canvas.SetLeft(_knob, x - 15);
        Canvas.SetTop(_knob, y - 15);
        _centerBig.Text = Fmt.Span(_openAt - now);
        _center.Measure(new Size(300, 100));
        Canvas.SetLeft(_center, cx - _center.DesiredSize.Width / 2);
        Canvas.SetTop(_center, cy - _center.DesiredSize.Height - 10);
    }
}
