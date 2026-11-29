// ============================================================
// 逐帧补间：跟着 CompositionTarget.Rendering 走，用来驱动没法交给 Composition 的布局量
// （比如天幕的 Dawn：太阳位置、光晕都要重新排版）。可取消；减少动态效果时直接跳到终值。
// ============================================================

using Microsoft.UI.Xaml.Media;

namespace HelloTimePro.Controls;

public static class Tween
{
    public static double EaseOut(double t) => 1 - Math.Pow(1 - t, 3);
    public static double EaseInOut(double t) => t < 0.5 ? 4 * t * t * t : 1 - Math.Pow(-2 * t + 2, 3) / 2;

    public static Task Run(TimeSpan duration, Action<double> step, Func<double, double>? ease = null, CancellationToken ct = default)
    {
        ease ??= EaseOut;
        var tcs = new TaskCompletionSource();
        if (Motion.Reduced || duration <= TimeSpan.Zero) { step(1); tcs.SetResult(); return tcs.Task; }
        var start = DateTime.UtcNow;
        EventHandler<object>? h = null;
        h = (_, _) =>
        {
            if (ct.IsCancellationRequested) { CompositionTarget.Rendering -= h; tcs.TrySetResult(); return; }
            var t = Math.Min(1, (DateTime.UtcNow - start) / duration);
            step(ease(t));
            if (t >= 1) { CompositionTarget.Rendering -= h; tcs.TrySetResult(); }
        };
        CompositionTarget.Rendering += h;
        return tcs.Task;
    }
}
