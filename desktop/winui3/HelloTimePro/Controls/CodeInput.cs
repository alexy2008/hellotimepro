// ============================================================
// 8 位胶囊码输入：8 个 Fluent 风格的格子（底边强调线表示焦点位置）。
// 实际输入由一个透明的 TextBox 接管：整码粘贴、退格、只收字母数字都交给它（2.0 前端复核踩过的坑）。
// 找到后格子合拢成一条「钥匙」（间距收到 0、圆角收拢、发出强调色光晕）；输错时格子变红并抖一下。
// ============================================================

using HelloTime.Core;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Hosting;
using Microsoft.UI.Xaml.Media;
using Windows.UI;

namespace HelloTimePro.Controls;

public sealed partial class CodeInput : UserControl
{
    private readonly TextBox _box = new()
    {
        Opacity = 0.01, Width = 1, Height = 1, MaxLength = 64, IsSpellCheckEnabled = false, IsTextPredictionEnabled = false,
        HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top,
    };
    private readonly StackPanel _row = new() { Orientation = Orientation.Horizontal };
    private readonly List<(Border Cell, TextBlock Ch)> _cells = [];
    private readonly bool _large;
    private CodeState _state;
    private bool _syncing;

    public event Action<string>? CodeChanged;
    public event Action<string>? Completed;

    public CodeInput() : this(true) { }

    public CodeInput(bool large)
    {
        _large = large;
        for (int i = 0; i < 8; i++)
        {
            var ch = new TextBlock
            {
                FontFamily = Ui.Font("MonoFont"), FontSize = large ? 28 : 16, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
                HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center,
            };
            var cell = new Border
            {
                Width = large ? 52 : 32, Height = large ? 64 : 40,
                Style = Ui.Style("CodeCell"),
                BorderThickness = new Thickness(1, 1, 1, 1),
                CornerRadius = new CornerRadius(large ? 6 : 4),
                Child = ch,
            };
            _cells.Add((cell, ch));
            _row.Children.Add(cell);
        }
        _row.Spacing = large ? 10 : 5;
        var root = new Grid { Background = new SolidColorBrush(Color.FromArgb(0, 0, 0, 0)) };
        root.Children.Add(_box);
        root.Children.Add(_row);
        Content = root;

        root.Tapped += (_, _) => _box.Focus(FocusState.Programmatic);
        _box.TextChanged += (_, _) =>
        {
            if (_syncing) return;
            var n = CapsuleExport.Normalize(_box.Text);
            if (n != _box.Text) { _syncing = true; _box.Text = n; _box.SelectionStart = n.Length; _syncing = false; }
            Paint();
            CodeChanged?.Invoke(n);
            if (n.Length == 8) Completed?.Invoke(n);
        };
        _box.KeyDown += (_, e) => { if (e.Key == Windows.System.VirtualKey.Enter) Completed?.Invoke(_box.Text); };
        _box.GotFocus += (_, _) => Paint();
        _box.LostFocus += (_, _) => Paint();
        ActualThemeChanged += (_, _) => Paint();
        Loaded += (_, _) => Paint();
    }


    public string Code
    {
        get => _box.Text;
        set { _syncing = true; _box.Text = value; _syncing = false; Paint(); }
    }

    public void FocusInput() => _box.Focus(FocusState.Programmatic);

    public CodeState State
    {
        get => _state;
        set
        {
            if (_state == value) return;
            _state = value;
            Paint();
            Merge(value == CodeState.Ok);
        }
    }

    /// 输错：横向抖一下
    public void Shake()
    {
        if (Motion.Reduced) return;
        var v = ElementCompositionPreview.GetElementVisual(_row);
        Motion.EnableTranslation(_row);
        var a = v.Compositor.CreateScalarKeyFrameAnimation();
        float[] xs = [0, -10, 9, -6, 4, 0];
        for (int i = 0; i < xs.Length; i++) a.InsertKeyFrame(i / (float)(xs.Length - 1), xs[i]);
        a.Duration = TimeSpan.FromMilliseconds(400);
        v.StartAnimation("Translation.X", a);
    }

    /// 合拢成一条：间距收到 0，内侧圆角收拢
    private void Merge(bool merged)
    {
        _row.Spacing = merged ? 0 : (_large ? 10 : 5);
        for (int i = 0; i < 8; i++)
        {
            var cell = _cells[i].Cell;
            double r = _large ? 6 : 4;
            cell.CornerRadius = merged
                ? new CornerRadius(i == 0 ? r : 0, i == 7 ? r : 0, i == 7 ? r : 0, i == 0 ? r : 0)
                : new CornerRadius(r);
            cell.BorderThickness = merged ? new Thickness(i == 0 ? 1 : 0, 1, 1, 1) : new Thickness(1);
        }
        if (Motion.Reduced) return;
        // 合拢时一圈强调色的光：整体轻微放大再回落
        var v = ElementCompositionPreview.GetElementVisual(_row);
        v.CenterPoint = new System.Numerics.Vector3((float)_row.ActualWidth / 2, (float)_row.ActualHeight / 2, 0);
        var a = v.Compositor.CreateVector3KeyFrameAnimation();
        a.InsertKeyFrame(0, new System.Numerics.Vector3(1, 1, 1));
        a.InsertKeyFrame(0.4f, merged ? new System.Numerics.Vector3(1.04f, 1.04f, 1) : new System.Numerics.Vector3(1, 1, 1));
        a.InsertKeyFrame(1, new System.Numerics.Vector3(1, 1, 1));
        a.Duration = TimeSpan.FromMilliseconds(450);
        v.StartAnimation("Scale", a);
    }

    private void Paint()
    {
        var code = _box.Text;
        bool focused = _box.FocusState != FocusState.Unfocused;
        for (int i = 0; i < 8; i++)
        {
            var (cell, ch) = _cells[i];
            ch.Text = i < code.Length ? code[i].ToString() : "";
            bool current = focused && i == Math.Min(code.Length, 7) && _state is CodeState.Idle or CodeState.Error;
            cell.Style = Ui.Style(_state switch
            {
                CodeState.Error => "CodeCellError",
                CodeState.Ok => "CodeCellOk",
                _ => current ? "CodeCellCurrent" : "CodeCell",
            });
            if (_state != CodeState.Ok) cell.BorderThickness = new Thickness(1, 1, 1, current ? 2 : 1);
            ch.Style = Ui.Style(_state == CodeState.Ok ? "CodeCharOk" : "CodeChar");
        }
    }
}
