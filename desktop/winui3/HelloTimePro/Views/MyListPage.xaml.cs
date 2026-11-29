// ============================================================
// 我创建的 / 我收藏的：对照 react-ts 的 useMyList 与 swiftui 的 MyListView.swift
// - 我创建的：右键「删除…」/ Delete 键 / 行尾垃圾桶，二次确认（文案照 spec/ui/copy.md §3）
// - 我收藏的：心形按钮 / Delete 键取消收藏
// - 「加载更多」从实际条数续页（MyListStore）；删掉一行时 ListView 自带的增删过渡让它折叠退场
// ============================================================

using System.ComponentModel;
using HelloTime.Core;
using HelloTimePro.Controls;
using HelloTimePro.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Navigation;

namespace HelloTimePro.Views;

public sealed partial class MyListPage : Page
{
    private static AppModel M => AppModel.Shared;
    private MyListStore _store = null!;
    private MyListKind _kind;
    private List<string> _shownIds = [];

    public MyListPage() => InitializeComponent();

    protected override async void OnNavigatedTo(NavigationEventArgs e)
    {
        _kind = (MyListKind)e.Parameter;
        _store = new MyListStore(_kind, M.Api);
        PageTitleText.Text = _kind == MyListKind.Created ? "我创建的" : "我收藏的";
        Note.Visibility = _kind == MyListKind.Created ? Visibility.Visible : Visibility.Collapsed;
        _store.PropertyChanged += OnStore;
        StateHost.Content = new ProgressRing { IsActive = true };
        await _store.Load();
    }

    protected override void OnNavigatedFrom(NavigationEventArgs e) => _store.PropertyChanged -= OnStore;

    private void OnStore(object? s, PropertyChangedEventArgs e) => Render();

    private void Render()
    {
        if (_store.Failed && _store.Items is null)
        {
            ListCard.Visibility = Visibility.Collapsed;
            StateHost.Content = Ui.Empty("加载失败", "请稍后再试。", "重试", () => _ = _store.Load());
            return;
        }
        if (_store.Items is not { } items) return;
        if (items.Count == 0)
        {
            ListCard.Visibility = Visibility.Collapsed;
            StateHost.Content = _kind == MyListKind.Created
                ? Ui.Empty("还没有写下任何胶囊", "第一枚，写给一年后的自己怎么样？", "写一枚胶囊", () => M.Go(Section.Create), accent: true)
                : Ui.Empty("还没有收藏", "去广场看看别人写给未来的话，遇到想等的那一枚，就点亮它的心。", "去胶囊广场", () => M.Go(Section.Plaza));
            return;
        }
        StateHost.Content = null;
        ListCard.Visibility = Visibility.Visible;

        var ids = items.Select(i => i.Id).ToList();
        var removed = _shownIds.Except(ids).ToList();
        if (removed.Count == 1 && ids.SequenceEqual(_shownIds.Where(x => x != removed[0])))
        {
            // 只少了一条：单独移除它，让 ListView 的增删过渡把这一行折叠掉
            var row = List.Items.OfType<ListViewItem>().FirstOrDefault(r => (r.Tag as CapsuleListItem)?.Id == removed[0]);
            if (row is not null) List.Items.Remove(row);
        }
        else
        {
            List.Items.Clear();
            foreach (var c in items) List.Items.Add(new ListViewItem { Content = Row(c), Tag = c, ContextFlyout = Menu(c), Padding = new Thickness(12, 4, 12, 4) });
        }
        _shownIds = ids;
        // 末尾的「加载更多」
        var more = List.Items.OfType<ListViewItem>().FirstOrDefault(r => r.Tag is "more");
        if (more is not null) List.Items.Remove(more);
        if (_store.HasMore)
        {
            var b = new Button { Content = _store.MoreBusy ? "加载中…" : "加载更多", IsEnabled = !_store.MoreBusy, HorizontalAlignment = HorizontalAlignment.Center };
            b.Click += (_, _) => _ = _store.LoadMore();
            List.Items.Add(new ListViewItem { Content = b, Tag = "more", HorizontalContentAlignment = HorizontalAlignment.Center, IsHitTestVisible = true });
        }
    }

    private UIElement Row(CapsuleListItem c)
    {
        var now = DateTimeOffset.Now;
        bool opened = c.IsOpened || c.OpenAt <= now;
        var g = new Grid { ColumnSpacing = 12, Padding = new Thickness(0, 6, 0, 6), Tag = c };
        foreach (var w in new[] { GridLength.Auto, new GridLength(1, GridUnitType.Star), GridLength.Auto, new GridLength(150), new GridLength(54), GridLength.Auto })
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = w });

        var pane = MiniPane.Create(opened);
        var who = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
        who.Children.Add(new TextBlock { Text = c.Title, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, TextTrimming = TextTrimming.CharacterEllipsis });
        var code = new HyperlinkButton { Content = c.Code, Padding = new Thickness(0), FontFamily = Ui.Font("MonoFont"), FontSize = 12 };
        ToolTipService.SetToolTip(code, "点击复制胶囊码");
        code.Click += (_, _) => M.Copy(c.Code);
        who.Children.Add(code);
        var badges = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 4, VerticalAlignment = VerticalAlignment.Center };
        if (_kind == MyListKind.Created) badges.Children.Add(Ui.Badge(c.InPlaza ? "广场公开" : "仅凭码可见"));
        badges.Children.Add(Ui.Badge(opened ? "已开启" : "封存中", opened ? BadgeKind.Dawn : BadgeKind.Night));
        var when = new TextBlock
        {
            Text = opened ? $"{Fmt.Date(c.OpenAt)} 开启" : $"还有 {Fmt.Span(c.OpenAt - now)}",
            Style = Ui.Style(opened ? "TextWarm" : "TextNight"),
            HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Center,
        };
        var favs = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 4, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Center };
        favs.Children.Add(Ui.Icon(Glyph.Heart, 12));
        favs.Children.Add(new TextBlock { Text = c.FavoriteCount.ToString(), FontSize = 12, Style = Ui.Style("TextSecondary") });
        var act = new Button { Padding = new Thickness(8), Background = null, BorderThickness = new Thickness(0), VerticalAlignment = VerticalAlignment.Center };
        if (_kind == MyListKind.Created)
        {
            act.Content = Ui.Icon(Glyph.Delete, 14);
            ToolTipService.SetToolTip(act, "删除");
            act.Click += (_, _) => _ = Delete(c);
        }
        else
        {
            act.Content = Ui.Icon(Glyph.HeartFill, 14, "HeartIcon");
            ToolTipService.SetToolTip(act, "取消收藏");
            act.Click += (_, _) => _ = Unfavorite(c);
        }
        UIElement[] cols = [pane, who, badges, when, favs, act];
        for (int i = 0; i < cols.Length; i++) { Grid.SetColumn((FrameworkElement)cols[i], i); g.Children.Add(cols[i]); }
        return g;
    }

    private MenuFlyout Menu(CapsuleListItem c)
    {
        var m = new MenuFlyout();
        MenuFlyoutItem Item(string text, string glyph, Action a)
        {
            var it = new MenuFlyoutItem { Text = text, Icon = new FontIcon { Glyph = glyph } };
            it.Click += (_, _) => a();
            return it;
        }
        m.Items.Add(Item("打开", Glyph.Capsule, () => M.OpenCapsule(c.Code)));
        m.Items.Add(Item("复制胶囊码", Glyph.Copy, () => M.Copy(c.Code)));
        m.Items.Add(new MenuFlyoutSeparator());
        m.Items.Add(_kind == MyListKind.Created
            ? Item("删除…", Glyph.Delete, () => _ = Delete(c))
            : Item("取消收藏", Glyph.Heart, () => _ = Unfavorite(c)));
        return m;
    }

    private void OnItemClick(object sender, ItemClickEventArgs e)
    {
        // 直接放进 Items 的 ListViewItem 自己就是容器；ClickedItem 可能是它，也可能是它的内容
        if (e.ClickedItem is FrameworkElement { Tag: CapsuleListItem c }) M.OpenCapsule(c.Code);
    }

    private void OnListKey(object sender, KeyRoutedEventArgs e)
    {
        if (e.Key != Windows.System.VirtualKey.Delete || List.SelectedItem is not ListViewItem { Tag: CapsuleListItem c }) return;
        e.Handled = true;
        _ = _kind == MyListKind.Created ? Delete(c) : Unfavorite(c);
    }

    private async Task Delete(CapsuleListItem c)
    {
        var ok = await Dialogs.Confirm("删除这枚胶囊？",
            $"《{c.Title}》会被永久删除。持有胶囊码 {c.Code} 的人将无法再打开它，它也会从所有收藏过它的人的列表里消失。\n\n此操作不可恢复。",
            "删除", "再想想", destructive: true);
        if (!ok) return;
        try
        {
            await _store.Delete(c);
            M.Say($"已删除《{c.Title}》");
            await M.MyStats.Refresh();
            await M.Plaza.RefreshAll();
            await M.RefreshUpcoming();
        }
        catch (Exception ex)
        {
            M.Say(ApiError.MessageOf(ex, "删除失败，请稍后再试"));
        }
    }

    private async Task Unfavorite(CapsuleListItem c)
    {
        try
        {
            await _store.Unfavorite(c);
            M.Plaza.PatchFavorited(c.Id, false, Math.Max(0, c.FavoriteCount - 1));
            await M.MyStats.Refresh();
            await M.RefreshUpcoming();
        }
        catch (Exception ex)
        {
            M.Say(ApiError.MessageOf(ex, "操作失败，请稍后再试"));
        }
    }
}
