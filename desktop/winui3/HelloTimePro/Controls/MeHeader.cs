// 「我的」页头：头像（PersonPicture 那种大圆）、昵称、邮箱、三项统计。我创建的 / 我收藏的 / 账号设置共用。
using HelloTime.Core;
using HelloTimePro.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace HelloTimePro.Controls;

public sealed partial class MeHeader : UserControl
{
    private static AppModel M => AppModel.Shared;
    private readonly AvatarView _avatar = new() { Size = 56 };
    private readonly TextBlock _nick = new() { FontSize = 20, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold };
    private readonly TextBlock _email = new() { FontSize = 12 };
    private readonly TextBlock[] _stats = new TextBlock[3];

    public MeHeader()
    {
        _email.Style = Ui.Style("Mono");
        var g = new Grid { ColumnSpacing = 16 };
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        g.ColumnDefinitions.Add(new ColumnDefinition());
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        var who = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
        who.Children.Add(_nick);
        who.Children.Add(_email);
        Grid.SetColumn(who, 1);
        var stats = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 24, VerticalAlignment = VerticalAlignment.Center };
        string[] labels = ["写下的胶囊", "还在封存中", "被收藏的次数"];
        for (int i = 0; i < 3; i++)
        {
            var sp = new StackPanel();
            _stats[i] = new TextBlock { Text = "—", FontSize = 24, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, FontFamily = Ui.Font("DisplayFont"), HorizontalAlignment = HorizontalAlignment.Center };
            sp.Children.Add(_stats[i]);
            sp.Children.Add(new TextBlock { Text = labels[i], FontSize = 12, Style = Ui.Style("TextTertiary"), HorizontalAlignment = HorizontalAlignment.Center });
            stats.Children.Add(sp);
        }
        Grid.SetColumn(stats, 2);
        g.Children.Add(_avatar);
        g.Children.Add(who);
        g.Children.Add(stats);
        var card = Ui.Card(g);
        card.Padding = new Thickness(20, 16, 20, 16);
        Content = card;

        Loaded += async (_, _) =>
        {
            M.MyStats.PropertyChanged += OnStats;
            M.Session.PropertyChanged += OnStats;
            Render();
            await M.MyStats.Refresh();
        };
        Unloaded += (_, _) =>
        {
            M.MyStats.PropertyChanged -= OnStats;
            M.Session.PropertyChanged -= OnStats;
        };
    }

    private void OnStats(object? s, System.ComponentModel.PropertyChangedEventArgs e) => Render();

    private void Render()
    {
        if (M.Session.User is not { } u) return;
        _avatar.AvatarId = u.AvatarId;
        _nick.Text = u.Nickname;
        _email.Text = u.Email;
        var s = M.MyStats.Stats;
        int?[] n = [s?.Created, s?.Unopened, s?.FavoritesReceived];
        for (int i = 0; i < 3; i++) _stats[i].Text = n[i] is { } x ? Fmt.Num(x) : "—";
    }
}
