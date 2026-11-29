// 账号设置：对照 react-ts 的 hooks/useAccount.tsx 与 swiftui 的 AccountSettingsView。
using HelloTime.Core;
using HelloTimePro.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Navigation;

namespace HelloTimePro.Views;

public sealed partial class SettingsPage : Page
{
    private static AppModel M => AppModel.Shared;
    private bool _syncing;

    public SettingsPage()
    {
        InitializeComponent();
        Picker.SelectedChanged += id => AvatarPreview.AvatarId = id;
    }

    protected override void OnNavigatedTo(NavigationEventArgs e)
    {
        Revert();
        _syncing = true;
        TraySwitch.IsOn = M.Prefs.ShowTray;
        _syncing = false;
        VaultText.Text = $"保存在：{M.TokenStorage}";
    }

    private void Revert()
    {
        if (M.Session.User is not { } u) return;
        EmailText.Text = u.Email;
        NickBox.Text = u.Nickname;
        Picker.Selected = u.AvatarId;
        AvatarPreview.AvatarId = u.AvatarId;
        ShowError(ProfileError, null);
        NickCard.Description = "2–20 个字符，全站唯一。";
    }

    private static void ShowError(TextBlock t, string? m)
    {
        t.Text = m ?? "";
        t.Visibility = m is null ? Visibility.Collapsed : Visibility.Visible;
    }

    private void OnNickChanged(object sender, TextChangedEventArgs e) => NickCard.Description = "2–20 个字符，全站唯一。";

    private void OnRevert(object sender, RoutedEventArgs e) => Revert();

    private async void OnSave(object sender, RoutedEventArgs e)
    {
        if (M.Session.User is not { } u) return;
        ShowError(ProfileError, null);
        var nick = NickBox.Text.Trim();
        string? changedNick = nick != u.Nickname ? nick : null;
        string? changedAvatar = Picker.Selected != u.AvatarId ? Picker.Selected : null;
        if (changedNick is null && changedAvatar is null) { M.Say("没有需要保存的修改"); return; }
        if (changedNick is not null && !Validate.Nickname(changedNick))
        {
            NickCard.Description = Validate.NicknameMsg;
            ShowError(ProfileError, Validate.NicknameMsg);
            return;
        }
        SaveButton.IsEnabled = false;
        SaveButton.Content = "保存中…";
        try
        {
            await M.Api.UpdateProfile(changedNick, changedAvatar);
            await M.Session.RefreshMe();
            M.Say("资料已更新");
            Revert();
        }
        catch (Exception ex)
        {
            var errs = Validate.FieldErrors(ex);
            if (errs.TryGetValue("nickname", out var nm)) { NickCard.Description = nm; ShowError(ProfileError, nm); }
            else ShowError(ProfileError, errs.GetValueOrDefault("form") ?? errs.Values.FirstOrDefault());
        }
        finally
        {
            SaveButton.IsEnabled = true;
            SaveButton.Content = "保存更改";
        }
    }

    private async void OnPassword(object sender, RoutedEventArgs e)
    {
        ShowError(CurErr, null); ShowError(NewErr, null); ShowError(CfmErr, null);
        PwdMsg.Text = "";
        if (CurPwd.Password.Length == 0) { ShowError(CurErr, "请输入当前密码"); return; }
        if (!Validate.Password(NewPwd.Password)) { ShowError(NewErr, "新密码至少 8 位，且同时包含字母和数字"); return; }
        if (NewPwd.Password != CfmPwd.Password) { ShowError(CfmErr, "两次输入的新密码不一致"); return; }
        PwdButton.IsEnabled = false;
        PwdButton.Content = "更新中…";
        try
        {
            await M.Api.ChangePassword(CurPwd.Password, NewPwd.Password);
            CurPwd.Password = NewPwd.Password = CfmPwd.Password = "";
            PwdMsg.Text = "密码已更新。3 秒后将自动登出，请用新密码重新登录。";
            await Task.Delay(3000);
            await M.Session.Logout(callServer: false);
            _ = Dialogs.Login();
        }
        catch (Exception ex)
        {
            ShowError(CurErr, ApiError.MessageOf(ex, "修改失败，请稍后再试"));
        }
        finally
        {
            PwdButton.IsEnabled = true;
            PwdButton.Content = "更新密码";
        }
    }

    private void OnTray(object sender, RoutedEventArgs e)
    {
        if (_syncing) return;
        M.SetShowTray(TraySwitch.IsOn);
    }
}
