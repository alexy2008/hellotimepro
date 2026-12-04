const { createPage } = require("../../utils/page");
const { api } = require("../../utils/api");
const { useAuth } = require("../../stores/auth");
const { useTheme } = require("../../stores/theme");
const { isoToLocalInput, fmtDateTime } = require("../../utils/format");
const { length, truncate, timeRange, localTimestamp, addCalendarYears } = require("../../utils/rules");
const { loginUrl, detailUrl, copyCode, copyLink } = require("../../utils/navigation");

const blank = () => ({ title: "", content: "", openLocal: isoToLocalInput(new Date(Date.now() + 3600000).toISOString()), inPlaza: true });
function storageKey(id) { return `hellotime.draft.${id}`; }

createPage({
  tab: "create",
  data: { ...blank(), hasUser: false, titleLen: 0, contentLen: 0, busy: false, aiBusy: false, recoBusy: false, recos: [], receipt: null },

  onLoad() {
    const sync = (session) => {
      if (session.epoch === this._epoch) return;
      this._epoch = session.epoch;
      this._revision = (this._revision || 0) + 1;
      this._ai = (this._ai || 0) + 1;
      clearTimeout(this._seal);
      this._owner = session.user && session.user.id;
      let draft = blank();
      if (this._owner) {
        try { draft = wx.getStorageSync(storageKey(this._owner)) || draft; } catch (_) {}
      }
      this.setData({
        ...draft, hasUser: !!this._owner, titleLen: length(draft.title), contentLen: length(draft.content), error: "", aiInfo: "",
        busy: false, aiBusy: false, receipt: null, sealed: false,
      });
    };
    this._unsub = useAuth.subscribe(sync);
    sync(useAuth.getState());
  },

  onShow() {
    if (this.data.hasUser && !this.data.recos.length && !this.data.recoBusy) void this.loadRecos();
  },
  onHide() {
    clearTimeout(this._seal);
    if (this.data.receipt && !this.data.sealed) this.setData({ sealed: true });
  },
  onUnload() { clearTimeout(this._seal); if (this._unsub) this._unsub(); },
  snapshot() {
    const { title, content, openLocal, inPlaza } = this.data;
    return { title, content, openLocal, inPlaza };
  },
  edit(patch, manual = true) {
    if (!this._owner) return;
    this._revision++;
    if (manual) {
      this._ai++;
      this.setData({ aiBusy: false, aiInfo: "", error: "" });
    }
    this.setData(patch);
    try { wx.setStorageSync(storageKey(this._owner), this.snapshot()); } catch (_) {}
  },
  setTitle(e) {
    const title = truncate(e.detail.value, 60);
    this.edit({ title, titleLen: length(title) });
    return title;
  },
  setContent(e) {
    const content = truncate(e.detail.value, 5000);
    this.edit({ content, contentLen: length(content) });
    return content;
  },
  setTime(e) { this.edit({ openLocal: e.detail.value }); },
  setPrivacy(e) { this.edit({ inPlaza: e.detail.value }, false); },

  async loadRecos() {
    if (this.data.recoBusy) return;
    this.setData({ recoBusy: true, recoError: "", recoEmpty: false });
    try {
      const result = await api.capsuleRecommendations({ count: 4, locale: "zh-CN" });
      if (this.alive) this.setData({ recos: result.items, recoEmpty: result.items.length === 0 });
    } catch (error) {
      if (this.alive) this.setData({ recoError: error.message });
    } finally {
      if (this.alive) this.setData({ recoBusy: false });
    }
  },

  pickReco(e) {
    const reco = this.data.recos[e.currentTarget.dataset.index];
    if (reco) {
      this.edit({ title: reco.title, titleLen: length(reco.title) });
      void this.runAI();
    }
  },

  async runAI() {
    if (!this._owner || this.data.aiBusy) return;
    const seq = ++this._ai;
    const title = this.data.title.trim();
    this.setData({ aiBusy: true, aiInfo: "", error: "" });
    try {
      const result = await api.suggestCapsule(title ? { title } : {});
      if (!this.alive || seq !== this._ai) return;
      const suggested = Date.parse(result.openAt);
      const { min, max } = timeRange();
      const openLocal = isoToLocalInput(new Date(Math.max(min, Math.min(max, suggested))).toISOString());
      this.edit({
        title: title ? this.data.title : result.title, titleLen: title ? this.data.titleLen : length(result.title),
        content: result.content, contentLen: length(result.content), openLocal,
        aiInfo: `已生成草稿，建议 ${result.openInDays} 天后开启 · ${result.generatedBy === "local-template" ? "本地模板" : result.generatedBy}`,
      }, false);
    } catch (error) {
      if (this.alive && seq === this._ai) this.setData({ error: error.message });
    } finally {
      if (this.alive && seq === this._ai) this.setData({ aiBusy: false });
    }
  },

  async submit() {
    if (!this._owner || this.data.busy || this.data.receipt) return;
    const { title, content, openLocal, inPlaza } = this.snapshot();
    const openAt = localTimestamp(openLocal);
    const now = Date.now();
    if (!title.trim() || !content.trim()) return this.setData({ error: "请填写标题和正文。" });
    if (!(openAt > now + 60000 && openAt <= addCalendarYears(now, 10))) return this.setData({ error: "开启时间须晚于当前时间 60 秒，且在 10 个日历年内。" });
    const revision = this._revision;
    const epoch = this._epoch;
    this._ai++;
    this.setData({ busy: true, aiBusy: false, error: "" });
    try {
      const receipt = await api.createCapsule({ title: title.trim(), content: content.trim(), openAt: new Date(openAt).toISOString(), inPlaza });
      if (!this.alive || epoch !== this._epoch) return;
      if (revision === this._revision) {
        try { wx.removeStorageSync(storageKey(this._owner)); } catch (_) {}
        this.setData({ ...blank(), titleLen: 0, contentLen: 0 });
      }
      const sealed = !this.visible || useTheme.getState().reduced;
      this.setData({ receipt: { ...receipt, date: fmtDateTime(receipt.openAt) }, sealed, aiInfo: "" });
      if (!sealed) this._seal = setTimeout(() => { if (this.alive) this.setData({ sealed: true }); }, 690);
    } catch (error) {
      if (this.alive && epoch === this._epoch) this.setData({ error: error.message });
    } finally {
      if (this.alive && epoch === this._epoch) this.setData({ busy: false });
    }
  },

  newCapsule() { clearTimeout(this._seal); this.setData({ receipt: null, sealed: false }); },
  viewCapsule() { wx.navigateTo({ url: detailUrl(this.data.receipt.code) }); },
  copyCode() { copyCode(this.data.receipt.code); },
  copyLink() { copyLink(this.data.receipt.code); },
  login() { wx.navigateTo({ url: loginUrl("create") }); },
  register() { wx.navigateTo({ url: loginUrl("create", true) }); },
  onShareAppMessage() {
    const receipt = this.data.receipt;
    return receipt ? { title: receipt.title, path: detailUrl(receipt.code) } : { title: "HelloTime Pro", path: "/pages/plaza/index" };
  },
});
