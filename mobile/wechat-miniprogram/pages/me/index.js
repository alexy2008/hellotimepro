const { createPage } = require("../../utils/page");
const { api } = require("../../utils/api");
const { useTheme } = require("../../stores/theme");
const { useAuth } = require("../../stores/auth");
const { useCapsule } = require("../../stores/capsule");
const { loginUrl, openCreate, detailUrl } = require("../../utils/navigation");

const metrics = [
  ["created", "已创建"], ["opened", "已开启"], ["unopened", "封存中"],
  ["inPlaza", "发布到广场"], ["favoritesReceived", "收到收藏"], ["favoritesGiven", "我的收藏"],
];
createPage({
  tab: "me",
  data: { user: null, tab: "mine", mine: { items: [] }, favorites: { items: [] }, metrics: [] },
  onLoad() {
    const auth = ({ user }) => this.setData({ user });
    const account = ({ mine, favorites, stats, statsError }) => this.setData({
      mine, favorites, statsError, metrics: stats ? metrics.map(([key, label]) => ({ label, value: stats[key] })) : [],
    });
    this._unsubAuth = useAuth.subscribe(auth);
    this._unsubAccount = useCapsule.subscribe(account);
    auth(useAuth.getState());
    account(useCapsule.getState());
  },
  onShow() {
    const { user, epoch } = useAuth.getState();
    if (!user) return;
    void useCapsule.getState().load(this.data.tab, { retain: true });
    void this.stats();
    const request = this._profileRequest = (this._profileRequest || 0) + 1;
    api.me().then((profile) => {
      if (this.alive && request === this._profileRequest && epoch === useAuth.getState().epoch)
        useAuth.getState().updateUser(profile);
    }).catch(() => {});
  },
  onUnload() { this._unsubAuth(); this._unsubAccount(); },
  stats() { return useCapsule.getState().refreshStats(); },
  select(e) {
    const tab = e.currentTarget.dataset.tab;
    if (tab === this.data.tab) return;
    this.setData({ tab });
    void useCapsule.getState().load(tab, { retain: true });
  },
  retry() { void useCapsule.getState().load(this.data.tab, { retain: true }); },
  next() { void useCapsule.getState().load(this.data.tab, { append: true }); },
  openCard(e) { wx.navigateTo({ url: detailUrl(e.detail.code) }); },
  remove(e) {
    if (this._deleting) return;
    const { id } = e.detail;
    const { epoch } = useAuth.getState();
    this._deleting = true;
    wx.showModal({
      title: "删除胶囊", content: "删除后该胶囊与相关收藏都会移除。", confirmText: "删除",
      confirmColor: this.data.themeColors.danger,
      success: async ({ confirm }) => {
        try {
          if (confirm && epoch === useAuth.getState().epoch) await useCapsule.getState().remove(id);
        } catch (error) {
          if (this.visible) wx.showToast({ title: error.message, icon: "none" });
        } finally { this._deleting = false; }
      },
      fail: () => { this._deleting = false; },
    });
  },
  async favorite(e) {
    const { id, favoritedByMe } = e.detail;
    try { await useCapsule.getState().toggle(id, favoritedByMe); }
    catch (error) { if (this.visible) wx.showToast({ title: error.message, icon: "none" }); }
  },
  goCreate: openCreate,
  settings() { wx.navigateTo({ url: "/pages/settings/index" }); },
  login() { wx.navigateTo({ url: loginUrl("back") }); },
  register() { wx.navigateTo({ url: loginUrl("back", true) }); },
  toggleMotion(e) { useTheme.getState().update({ reduced: e.detail.value }); },
  logout() { void useAuth.getState().logout(); },
});
