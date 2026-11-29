// ============================================================
// 对话框（ContentDialog，Win11 的标准模态框）：登录、注册、导出、「需要登录」提示、删除确认。
// 字段、文案与校验对照 react-ts 的 hooks/useAccount.tsx、swiftui 的 AccountViews.swift / ExportAndTray.swift。
// 同一时刻只能开一个 ContentDialog：开新的之前先把旧的收起。
// ============================================================

using HelloTime.Core;
using HelloTimePro.Controls;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace HelloTimePro.Services;

public static class Dialogs
{
    private static ContentDialog? _current;

    /// 收起当前对话框（截图巡检用）
    public static void HideCurrent() => _current?.Hide();
    private static AppModel M => AppModel.Shared;

    private static async Task<ContentDialogResult> Show(ContentDialog d)
    {
        if (_current is { } old) { old.Hide(); await Task.Delay(120); }
        d.XamlRoot = App.Main!.Content.XamlRoot;
        d.Style = (Style)Application.Current.Resources["DefaultContentDialogStyle"];
        d.RequestedTheme = App.Main.RootTheme;
        _current = d;
        try { return await d.ShowAsync(); }
        finally { if (_current == d) _current = null; }
    }

    /// 页面自己拼的对话框（回执等）
    public static Task<ContentDialogResult> ShowCustom(ContentDialog d) => Show(d);

    // ---------- 小积木 ----------

    internal static StackPanel Field(string label, FrameworkElement input, out TextBlock note, string? hint = null)
    {
        note = new TextBlock { Text = hint ?? "", Style = Ui.Style("Caption"), Visibility = hint is null ? Visibility.Collapsed : Visibility.Visible };
        var p = new StackPanel { Spacing = 4 };
        p.Children.Add(new TextBlock { Text = label, Style = Ui.Style("FieldLabel") });
        p.Children.Add(input);
        p.Children.Add(note);
        return p;
    }

    internal static void SetError(TextBlock note, string? hint, string? error)
    {
        note.Text = error ?? hint ?? "";
        note.Style = Ui.Style(error is null ? "Caption" : "TextDanger");
        note.Visibility = note.Text.Length == 0 ? Visibility.Collapsed : Visibility.Visible;
    }

    private static TextBlock FormError() => new() { Style = Ui.Style("TextDanger"), Visibility = Visibility.Collapsed };

    private static void Show(TextBlock t, string? text) { t.Text = text ?? ""; t.Visibility = string.IsNullOrEmpty(text) ? Visibility.Collapsed : Visibility.Visible; }

    private static HyperlinkButton Link(string text, Action click)
    {
        var b = new HyperlinkButton { Content = text, Padding = new Thickness(4, 0, 4, 0) };
        b.Click += (_, _) => click();
        return b;
    }

    private static StackPanel SwitchLine(string prompt, string link, Action click)
    {
        var p = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 4, 0, 0) };
        p.Children.Add(new TextBlock { Text = prompt, Style = Ui.Style("Caption"), VerticalAlignment = VerticalAlignment.Center });
        p.Children.Add(Link(link, click));
        return p;
    }

    // ---------- 登录 ----------

    /// after：登录成功后要去的菜单项
    public static async Task Login(Section? after = null)
    {
        var email = new TextBox { PlaceholderText = "you@example.com", InputScope = Ui.Scope(Microsoft.UI.Xaml.Input.InputScopeNameValue.EmailSmtpAddress) };
        var pwd = new PasswordBox { PlaceholderText = "输入密码" };
        var form = FormError();
        var body = new StackPanel { Spacing = 12, Width = 380 };
        body.Children.Add(Ui.Text("你封存的胶囊，还在等你回来开启。", "Lede"));
        body.Children.Add(Field("邮箱", email, out var emailNote));
        body.Children.Add(Field("密码", pwd, out var pwdNote, "忘记密码？当前版本暂不支持找回。"));
        body.Children.Add(form);
        var d = new ContentDialog
        {
            Title = "欢迎回来",
            Content = body,
            PrimaryButtonText = "登录",
            CloseButtonText = "取消",
            DefaultButton = ContentDialogButton.Primary,
        };
        bool toRegister = false;
        body.Children.Add(SwitchLine("还没有账号？", "注册一个", () => { toRegister = true; d.Hide(); }));
        d.PrimaryButtonClick += async (s, e) =>
        {
            var deferral = e.GetDeferral();
            SetError(emailNote, null, null); SetError(pwdNote, "忘记密码？当前版本暂不支持找回。", null); Show(form, null);
            try
            {
                if (!Validate.Email(email.Text)) { SetError(emailNote, null, "请输入有效的邮箱地址"); e.Cancel = true; return; }
                if (pwd.Password.Length == 0) { SetError(pwdNote, null, "请输入密码"); e.Cancel = true; return; }
                d.PrimaryButtonText = "登录中…"; d.IsPrimaryButtonEnabled = false;
                try
                {
                    await M.Session.Login(email.Text.Trim(), pwd.Password);
                    M.Say($"欢迎回来，{M.Session.User?.Nickname}");
                }
                catch (ApiError a)
                {
                    // 不区分「邮箱不存在」与「密码错误」
                    Show(form, a.Status == 401 ? "邮箱或密码不正确" : a.Message);
                    e.Cancel = true;
                }
                catch (Exception)
                {
                    Show(form, "网络异常，请稍后再试");
                    e.Cancel = true;
                }
                finally { d.PrimaryButtonText = "登录"; d.IsPrimaryButtonEnabled = true; }
            }
            finally { deferral.Complete(); }
        };
        var r = await Show(d);
        if (r == ContentDialogResult.Primary && after is { } s2) M.Go(s2);
        else if (toRegister) await Register(after);
    }

    // ---------- 注册 ----------

    public static async Task Register(Section? after = null)
    {
        var email = new TextBox { PlaceholderText = "you@example.com" };
        var nick = new TextBox { PlaceholderText = "2–20 个字符" };
        var pwd = new PasswordBox { PlaceholderText = "设置密码" };
        var picker = new AvatarPicker { Selected = "neo" };
        var form = FormError();
        var body = new StackPanel { Spacing = 12, Width = 460 };
        body.Children.Add(Ui.Text("挑一颗星球当头像，然后写下你的第一枚胶囊。", "Lede"));
        body.Children.Add(Field("邮箱", email, out var emailNote, "作为登录账号，注册后不可修改。"));
        body.Children.Add(Field("昵称", nick, out var nickNote, "全站唯一，注册后可以改。"));
        body.Children.Add(Field("密码", pwd, out var pwdNote, "至少 8 位，同时包含字母和数字"));
        var avHead = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        avHead.Children.Add(new TextBlock { Text = "头像", Style = Ui.Style("FieldLabel") });
        avHead.Children.Add(new TextBlock { Text = "十选一，不支持上传", Style = Ui.Style("Caption"), VerticalAlignment = VerticalAlignment.Center });
        body.Children.Add(avHead);
        body.Children.Add(picker);
        body.Children.Add(form);
        var d = new ContentDialog
        {
            Title = "领一个身份",
            Content = new ScrollViewer { Content = body, MaxHeight = 560 },
            PrimaryButtonText = "创建账号，开始写胶囊",
            CloseButtonText = "取消",
            DefaultButton = ContentDialogButton.Primary,
        };
        bool toLogin = false;
        body.Children.Add(SwitchLine("已经有账号？", "去登录", () => { toLogin = true; d.Hide(); }));
        nick.TextChanged += (_, _) => SetError(nickNote, "全站唯一，注册后可以改。", null);
        d.PrimaryButtonClick += async (s, e) =>
        {
            var deferral = e.GetDeferral();
            SetError(emailNote, "作为登录账号，注册后不可修改。", null);
            SetError(nickNote, "全站唯一，注册后可以改。", null);
            SetError(pwdNote, "至少 8 位，同时包含字母和数字", null);
            Show(form, null);
            try
            {
                if (!Validate.Email(email.Text)) { SetError(emailNote, null, "请输入有效的邮箱地址"); e.Cancel = true; return; }
                if (!Validate.Nickname(nick.Text)) { SetError(nickNote, null, Validate.NicknameMsg); e.Cancel = true; return; }
                if (!Validate.Password(pwd.Password)) { SetError(pwdNote, null, Validate.PasswordMsg); e.Cancel = true; return; }
                d.PrimaryButtonText = "正在创建…"; d.IsPrimaryButtonEnabled = false;
                try
                {
                    await M.Session.Register(email.Text.Trim(), pwd.Password, nick.Text.Trim(), picker.Selected);
                    M.Say($"你好，{M.Session.User?.Nickname}");
                }
                catch (Exception ex)
                {
                    var errs = Validate.FieldErrors(ex);
                    if (errs.TryGetValue("email", out var em)) SetError(emailNote, null, em);
                    if (errs.TryGetValue("nickname", out var nm)) SetError(nickNote, null, nm);
                    if (errs.TryGetValue("password", out var pm)) SetError(pwdNote, null, pm);
                    if (errs.TryGetValue("form", out var fm)) Show(form, fm);
                    else if (ex is ApiError { Status: 409 } a && !errs.ContainsKey("nickname") && !errs.ContainsKey("email")) Show(form, a.Message);
                    e.Cancel = true;
                }
                finally { d.PrimaryButtonText = "创建账号，开始写胶囊"; d.IsPrimaryButtonEnabled = true; }
            }
            finally { deferral.Complete(); }
        };
        var r = await Show(d);
        if (r == ContentDialogResult.Primary) M.Go(after ?? Section.Create);
        else if (toLogin) await Login(after);
    }

    // ---------- 「需要登录」提示 ----------

    public static async Task LoginPrompt(string title, string text, Section? then = null)
    {
        var d = new ContentDialog
        {
            Title = title,
            Content = new TextBlock { Text = text, TextWrapping = TextWrapping.Wrap, MaxWidth = 380 },
            PrimaryButtonText = "去登录",
            CloseButtonText = "再逛逛",
            DefaultButton = ContentDialogButton.Primary,
        };
        if (await Show(d) == ContentDialogResult.Primary) await Login(then);
    }

    // ---------- 确认 ----------

    public static async Task<bool> Confirm(string title, string text, string ok, string cancel, bool destructive = false)
    {
        var d = new ContentDialog
        {
            Title = title,
            Content = new TextBlock { Text = text, TextWrapping = TextWrapping.Wrap, MaxWidth = 400 },
            PrimaryButtonText = ok,
            CloseButtonText = cancel,
            DefaultButton = destructive ? ContentDialogButton.Close : ContentDialogButton.Primary,
        };
        if (destructive)
        {
            var st = new Style(typeof(Button));
            st.Setters.Add(new Setter(Control.BackgroundProperty, new SolidColorBrush(Windows.UI.Color.FromArgb(255, 196, 43, 28))));
            st.Setters.Add(new Setter(Control.ForegroundProperty, new SolidColorBrush(Microsoft.UI.Colors.White)));
            d.PrimaryButtonStyle = st;
        }
        return await Show(d) == ContentDialogResult.Primary;
    }

    // ---------- 导出 ----------

    public static async Task Export()
    {
        var code = new TextBox { PlaceholderText = "8 位字母或数字", FontFamily = Ui.Font("MonoFont"), FontSize = 20, CharacterCasing = CharacterCasing.Upper, MaxLength = 64 };
        var source = new TextBlock { Style = Ui.Style("TextNight"), FontSize = 12 };
        var radios = new RadioButtons { MaxColumns = 3 };
        foreach (var f in Enum.GetValues<ExportFormat>()) radios.Items.Add(CapsuleExport.Label(f));
        radios.SelectedIndex = 0;
        var hint = new TextBlock { Style = Ui.Style("Caption"), Text = CapsuleExport.Hint(ExportFormat.Json) };
        var warn = new InfoBar
        {
            Severity = InfoBarSeverity.Warning, IsClosable = false, IsOpen = M.DraftWouldBeLost && M.Draft.HasDraft,
            Message = "导出会离开写信页，未封存的内容将丢失。",
        };
        var result = new TextBlock { Style = Ui.Style("TextOnline"), IsTextSelectionEnabled = true, Visibility = Visibility.Collapsed };

        var body = new StackPanel { Spacing = 12, Width = 420 };
        body.Children.Add(Ui.Text("把一枚胶囊存成文件。未开启的胶囊只导出公开信息。", "Lede"));
        var codeField = new StackPanel { Spacing = 4 };
        codeField.Children.Add(new TextBlock { Text = "胶囊码", Style = Ui.Style("FieldLabel") });
        codeField.Children.Add(code);
        codeField.Children.Add(source);
        body.Children.Add(codeField);
        body.Children.Add(new TextBlock { Text = "格式", Style = Ui.Style("FieldLabel") });
        body.Children.Add(radios);
        body.Children.Add(hint);
        body.Children.Add(warn);
        body.Children.Add(result);

        // 预填优先级：当前胶囊页 → 刚封存的回执 → 剪贴板
        string pre = "", src = "";
        if (M.ViewingCode is { } v) { pre = v; src = "已从当前胶囊页带入"; }
        else if (M.LastReceiptCode is { } r && M.Section == Section.Create) { pre = r; src = "已从刚封存的回执带入"; }
        else
        {
            try
            {
                var view = Windows.ApplicationModel.DataTransfer.Clipboard.GetContent();
                if (view.Contains(Windows.ApplicationModel.DataTransfer.StandardDataFormats.Text)
                    && CapsuleExport.CodeFromClipboard(await view.GetTextAsync()) is { } c) { pre = c; src = "已从剪贴板带入"; }
            }
            catch { }
        }
        code.Text = pre;
        source.Text = src;
        source.Visibility = src.Length == 0 ? Visibility.Collapsed : Visibility.Visible;

        var d = new ContentDialog
        {
            Title = "导出胶囊",
            Content = body,
            PrimaryButtonText = warn.IsOpen ? "离开并导出…" : "导出…",
            CloseButtonText = "取消",
            DefaultButton = ContentDialogButton.Primary,
            IsPrimaryButtonEnabled = CapsuleExport.IsValid(pre),
        };
        code.TextChanged += (_, _) =>
        {
            var n = CapsuleExport.Normalize(code.Text);
            if (n != code.Text) { code.Text = n; code.SelectionStart = n.Length; return; }
            if (n != pre) source.Visibility = Visibility.Collapsed;
            result.Visibility = Visibility.Collapsed;
            d.IsPrimaryButtonEnabled = CapsuleExport.IsValid(n);
        };
        radios.SelectionChanged += (_, _) => hint.Text = CapsuleExport.Hint((ExportFormat)Math.Max(0, radios.SelectedIndex));
        d.PrimaryButtonClick += async (s, e) =>
        {
            e.Cancel = true;   // 结果显示在对话框里，保存完再由用户关
            var deferral = e.GetDeferral();
            d.IsPrimaryButtonEnabled = false;
            d.PrimaryButtonText = "导出中…";
            try
            {
                var fmt = (ExportFormat)Math.Max(0, radios.SelectedIndex);
                var path = await Exporter.Run(code.Text, fmt);
                if (path is not null)
                {
                    result.Text = "已保存到 " + path.Replace(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "~");
                    result.Style = Ui.Style("TextOnline");
                    result.Visibility = Visibility.Visible;
                    // 导出结束后主窗口停留在该胶囊页（与 Web 壳一致）
                    if (M.ViewingCode != code.Text)
                    {
                        if (M.DraftWouldBeLost) M.Draft.Reset();
                        M.OpenCapsule(code.Text);
                    }
                    d.CloseButtonText = "完成";
                }
            }
            catch (Exception ex)
            {
                result.Text = ApiError.MessageOf(ex, "导出失败，请稍后再试");
                result.Style = Ui.Style("TextDanger");
                result.Visibility = Visibility.Visible;
            }
            finally
            {
                d.PrimaryButtonText = "导出…";
                d.IsPrimaryButtonEnabled = CapsuleExport.IsValid(code.Text);
                deferral.Complete();
            }
        };
        await Show(d);
    }
}
