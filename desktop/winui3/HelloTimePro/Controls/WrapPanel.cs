// 自动换行的一排（快捷项按钮）
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Windows.Foundation;

namespace HelloTimePro.Controls;

public sealed partial class WrapPanel : Panel
{
    public double Gap { get; set; } = 6;

    protected override Size MeasureOverride(Size available)
    {
        double w = double.IsInfinity(available.Width) ? 600 : available.Width, x = 0, y = 0, row = 0;
        foreach (var c in Children)
        {
            c.Measure(new Size(w, double.PositiveInfinity));
            var s = c.DesiredSize;
            if (x + s.Width > w && x > 0) { x = 0; y += row + Gap; row = 0; }
            x += s.Width + Gap;
            row = Math.Max(row, s.Height);
        }
        return new Size(w, y + row);
    }

    protected override Size ArrangeOverride(Size final)
    {
        double x = 0, y = 0, row = 0;
        foreach (var c in Children)
        {
            var s = c.DesiredSize;
            if (x + s.Width > final.Width && x > 0) { x = 0; y += row + Gap; row = 0; }
            c.Arrange(new Rect(x, y, s.Width, s.Height));
            x += s.Width + Gap;
            row = Math.Max(row, s.Height);
        }
        return final;
    }
}
