const { createPage } = require("../../utils/page");
const { usePlaza } = require("../../stores/plaza");
const { useCapsule } = require("../../stores/capsule");
const { useAuth } = require("../../stores/auth");
const { fmtDateTime } = require("../../utils/format");
const { truncate } = require("../../utils/rules");
const { openCreate, confirmFavorite, detailUrl } = require("../../utils/navigation");

const FILTERS = [{ key: "all", name: "全部" }, { key: "opened", name: "已开启" }, { key: "unopened", name: "封存中" }];
createPage({
  tab: "plaza",
  data: { filters: FILTERS, now: 0, q: "", items: [], page: 1, sort: "new", filter: "all" },
  onLoad() {
    const sync = ({ items, loading, page, pagination, sort, filter, counts, overview, featured, error, overviewError }) => {
      this.setData({
        items, loading, page, pagination, sort, filter, counts, featured, error, overviewError, now: Date.now(),
        next: overview && overview.nextOpenAt ? fmtDateTime(overview.nextOpenAt) : "—",
        farthest: overview && overview.farthestOpenAt ? fmtDateTime(overview.farthestOpenAt) : "—",
      });
      clearTimeout(this._due);
      if (!this.visible || !overview || !overview.nextOpenAt) return;
      const delay = Date.parse(overview.nextOpenAt) - Date.now();
      if (delay <= 2147482500) this._due = setTimeout(() => this.refresh(), Math.max(1500, delay + 200));
    };
    this._unsub = usePlaza.subscribe(sync);
    sync(usePlaza.getState());
  },
  onShow() { this.refresh(); },
  onHide() { clearTimeout(this._due); clearTimeout(this._search); },
  onUnload() { this.onHide(); if (this._unsub) this._unsub(); },
  refresh() { clearTimeout(this._search); return usePlaza.getState().refreshAll(); },
  onSort(e) { this.query({ sort: e.currentTarget.dataset.key }); },
  onFilter(e) { this.query({ filter: e.currentTarget.dataset.key }); },
  onSearch(e) {
    const q = truncate(e.detail.value, 50);
    this.setData({ q });
    this.query({ q }, 300);
    return q;
  },
  finishSearch() {
    clearTimeout(this._search);
    void usePlaza.getState().fetch();
  },
  query(change, delay = 0) {
    clearTimeout(this._search);
    const store = usePlaza.getState();
    store.change(change);
    if (delay) this._search = setTimeout(() => store.fetch(), delay);
    else void store.fetch();
  },
  selectPage(e) {
    this.query({ page: this.data.page + Number(e.currentTarget.dataset.delta) });
  },
  openCard(e) { wx.navigateTo({ url: detailUrl(e.detail.code) }); },
  async favorite(e) {
    if (!useAuth.getState().user) return confirmFavorite();
    const { id, favoritedByMe } = e.detail;
    try { await useCapsule.getState().toggle(id, favoritedByMe); }
    catch (error) { if (this.visible) wx.showToast({ title: error.message, icon: "none" }); }
  },
  goCreate: openCreate,
});
