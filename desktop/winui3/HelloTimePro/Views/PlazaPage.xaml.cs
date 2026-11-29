using System.ComponentModel;
using HelloTime.Core;
using HelloTimePro.Controls;
using HelloTimePro.Services;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Navigation;

namespace HelloTimePro.Views;

public sealed partial class PlazaPage : Page
{
    private static AppModel M => AppModel.Shared;
    private static PlazaStore P => AppModel.Shared.Plaza;
    private readonly CardGrid _grid = new();
    private CancellationTokenSource? _debounce;
    private IReadOnlyList<CapsuleListItem>? _shown;
    private bool _syncing;

    public PlazaPage() => InitializeComponent();

    protected override async void OnNavigatedTo(NavigationEventArgs e)
    {
        _syncing = true;
        Search.Text = P.Q;
        Sort.SelectedIndex = P.Sort == PlazaSort.Hot ? 1 : 0;
        FilterAll.IsSelected = P.Filter == PlazaFilter.All;
        FilterUnopened.IsSelected = P.Filter == PlazaFilter.Unopened;
        FilterOpened.IsSelected = P.Filter == PlazaFilter.Opened;
        _syncing = false;
        P.PropertyChanged += OnStore;
        Clock.Tick += Tick;
        Render();
        await P.RefreshAll();
    }

    protected override void OnNavigatedFrom(NavigationEventArgs e)
    {
        P.PropertyChanged -= OnStore;
        Clock.Tick -= Tick;
        _debounce?.Cancel();
    }

    private void OnStore(object? s, PropertyChangedEventArgs e) => Render();

    /// 页面上有胶囊到点：整页刷新一次，卡片当场「启封」
    private void Tick()
    {
        if (P.HasDue(DateTimeOffset.Now) && !P.Loading) _ = P.RefreshAll();
    }

    private static string Label(string t, int? n) => n is { } x ? $"{t}  {x}" : t;

    private void Render()
    {
        FilterAll.Text = Label("全部", P.Counts?.All);
        FilterUnopened.Text = Label("封存中", P.Counts?.Unopened);
        FilterOpened.Text = Label("已开启", P.Counts?.Opened);

        Count.Text = P.Pagination is { } pg && P.Error is null
            ? $"共 {Fmt.Num(pg.Total)} 枚胶囊" + (P.Q.Length == 0 ? "" : $" · 关键词「{P.Q}」")
            : "";
        Body.Opacity = P.Loading && P.Pagination is not null ? 0.6 : 1;

        if (P.Loading && P.Pagination is null)
            Body.Content = new ProgressRing { IsActive = true, Margin = new Thickness(60) };
        else if (P.Error is not null)
            Body.Content = Ui.Empty("广场暂时打不开", "没能连上后端。请确认服务已启动，或稍后再试。", "重试", () => _ = P.RefreshAll());
        else if (P.Items.Count == 0 && P.Pagination is not null)
            Body.Content = P.Q.Length == 0
                ? Ui.Empty("广场上还没有胶囊", "来当第一个写信给未来的人？", "写一枚胶囊", () => M.Go(Section.Create), accent: true)
                : Ui.Empty($"没有找到「{P.Q}」", "换个关键词试试，标题和昵称都可以搜。", "清空搜索", () => Search.Text = "");
        else
        {
            if (!ReferenceEquals(_shown, P.Items))
            {
                _shown = P.Items;
                _grid.Fill(P.Items, P.Rank);
            }
            Body.Content = _grid;
        }
        RenderPager();
    }

    /// 首尾两页 + 当前页前后各一页，中间用省略号
    private void RenderPager()
    {
        Pager.Children.Clear();
        if (P.Pagination is not { TotalPages: > 1 } pg || P.Items.Count == 0) return;
        Button Btn(string text, int page, bool enabled, bool on = false)
        {
            var b = new Button { Content = text, MinWidth = 34, IsEnabled = enabled };
            if (on) b.Style = Ui.Style("AccentButtonStyle");
            b.Click += (_, _) => P.SetPage(page);
            return b;
        }
        Pager.Children.Add(Btn("‹", pg.Page - 1, pg.Page > 1));
        bool gap = false;
        for (int i = 1; i <= pg.TotalPages; i++)
        {
            if (i == 1 || i == pg.TotalPages || Math.Abs(i - pg.Page) <= 1)
            {
                Pager.Children.Add(Btn(i.ToString(), i, true, i == pg.Page));
                gap = false;
            }
            else if (!gap)
            {
                Pager.Children.Add(new TextBlock { Text = "…", VerticalAlignment = VerticalAlignment.Center, Style = Ui.Style("TextSecondary") });
                gap = true;
            }
        }
        Pager.Children.Add(Btn("›", pg.Page + 1, pg.Page < pg.TotalPages));
    }

    // 300ms 防抖
    private async void OnSearchChanged(AutoSuggestBox sender, AutoSuggestBoxTextChangedEventArgs args)
    {
        if (_syncing) return;
        _debounce?.Cancel();
        var cts = _debounce = new CancellationTokenSource();
        try { await Task.Delay(300, cts.Token); } catch (TaskCanceledException) { return; }
        P.SetQ(sender.Text.Trim());
    }

    private void OnSearchSubmitted(AutoSuggestBox sender, AutoSuggestBoxQuerySubmittedEventArgs args)
    {
        _debounce?.Cancel();
        P.SetQ(sender.Text.Trim());
    }

    private void OnFilterChanged(SelectorBar sender, SelectorBarSelectionChangedEventArgs args)
    {
        if (_syncing || sender.SelectedItem is null) return;
        P.SetFilter(Enum.Parse<PlazaFilter>((string)sender.SelectedItem.Tag));
    }

    private void OnSortChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_syncing || Sort is null) return;
        P.SetSort(Sort.SelectedIndex == 1 ? PlazaSort.Hot : PlazaSort.New);
    }

    private void OnCreate(object sender, RoutedEventArgs e) => M.Go(Section.Create);
}
