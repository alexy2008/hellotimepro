// ============================================================
// 卡片网格：按可用宽度自动定列数（每列至少 MinColumnWidth），窄窗口（贴靠到半屏）时自动减列。
// ============================================================

using HelloTime.Core;
using HelloTimePro.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Windows.Foundation;

namespace HelloTimePro.Controls;

public sealed partial class CardGrid : Panel
{
    public double MinColumnWidth { get; set; } = 260;
    public double Gap { get; set; } = 12;

    /// 列数按宽度算，但不超过卡片数（首页只有 3 张时不留空列）
    private int Columns(double width) => Math.Max(1, Math.Min(Math.Max(1, Children.Count), (int)((width + Gap) / (MinColumnWidth + Gap))));

    protected override Size MeasureOverride(Size available)
    {
        double w = double.IsInfinity(available.Width) ? MinColumnWidth * 3 + Gap * 2 : available.Width;
        int cols = Columns(w);
        double cw = (w - Gap * (cols - 1)) / cols;
        double y = 0, rowH = 0;
        for (int i = 0; i < Children.Count; i++)
        {
            Children[i].Measure(new Size(cw, double.PositiveInfinity));
            rowH = Math.Max(rowH, Children[i].DesiredSize.Height);
            if (i % cols == cols - 1 || i == Children.Count - 1) { y += rowH + Gap; rowH = 0; }
        }
        return new Size(w, Math.Max(0, y - Gap));
    }

    protected override Size ArrangeOverride(Size final)
    {
        int cols = Columns(final.Width);
        double cw = (final.Width - Gap * (cols - 1)) / cols;
        double y = 0;
        for (int start = 0; start < Children.Count; start += cols)
        {
            double rowH = 0;
            for (int i = start; i < Math.Min(start + cols, Children.Count); i++) rowH = Math.Max(rowH, Children[i].DesiredSize.Height);
            for (int i = start; i < Math.Min(start + cols, Children.Count); i++)
                Children[i].Arrange(new Rect((i - start) * (cw + Gap), y, cw, rowH));
            y += rowH + Gap;
        }
        return final;
    }

    /// 用一组胶囊填满网格；rank 给出热度榜名次（0 = 不标）
    public void Fill(IReadOnlyList<CapsuleListItem> items, Func<int, int>? rank = null)
    {
        Children.Clear();
        var me = AppModel.Shared.Session.User?.Nickname;
        for (int i = 0; i < items.Count; i++)
            Children.Add(new CapsuleCard { Rank = rank?.Invoke(i) ?? 0, Mine = me is not null && items[i].Creator.Nickname == me, Index = i, Item = items[i] });
    }
}
