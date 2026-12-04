const { createPage } = require("../../utils/page");
const { api } = require("../../utils/api");
const { useAuth } = require("../../stores/auth");
const { useCapsule } = require("../../stores/capsule");
const { useTheme } = require("../../stores/theme");
const { receive } = require("../../utils/handoff");
const { countdownTo, fmtDateTime, pad2 } = require("../../utils/format");
const { codeOf } = require("../../utils/rules");
const { confirmFavorite, copyCode, copyLink, detailUrl } = require("../../utils/navigation");

createPage({
  data: { code: "", cap: null, stage: "sealed", loading: true, error: "", checking: false, units: [], date: "", favoriteBusy: false },
  onLoad(query) {
    this._generation = 0;
    this._delay = 1000;
    this._epoch = useAuth.getState().epoch;
    this.setData({ code: codeOf(query.code) });
    this._unsubscribeAuth = useAuth.subscribe(({ epoch }) => {
      if (this._epoch === epoch) return;
      this._epoch = epoch;
      if (this.visible) void this.load();
    });
  },
  onShow() {
    const entry = receive(this.data.code);
    if (entry && (entry.isOpened || Date.parse(entry.openAt) > Date.now())) this.apply(entry);
    else void this.load();
  },
  onHide() {
    this._generation++;
    this.stop();
    if (this.data.stage === "opening") this.setData({ stage: "opened" });
  },
  onUnload() {
    this.onHide();
    if (this._unsubscribeAuth) this._unsubscribeAuth();
  },
  stop() {
    clearTimeout(this._poll);
    clearTimeout(this._tick);
    clearTimeout(this._opening);
  },
  async load(poll = false) {
    this.stop();
    const generation = ++this._generation;
    if (this.data.code.length !== 8) {
      this.setData({ loading: false, error: "查无此码，请核对胶囊码。" });
      return;
    }
    this.setData({ loading: !this.data.cap, checking: poll, error: "" });
    try {
      const cap = await api.capsuleByCode(this.data.code);
      if (generation !== this._generation || !this.visible) return;
      this.apply(cap, poll);
    } catch (error) {
      if (generation !== this._generation || !this.visible) return;
      if (error.status === 404) {
        this.setData({ cap: null, loading: false, checking: false, error: "查无此码。胶囊可能已被删除。" });
      } else if (poll && this.data.cap) {
        this.setData({ loading: false, checking: false, error: "暂时无法确认开启状态" });
        this.retryLater();
      } else {
        this.setData({ loading: false, checking: false, error: error.message });
      }
    }
  },
  apply(cap, poll = false) {
    const animate = cap.isOpened && this.data.cap && !this.data.cap.isOpened && !useTheme.getState().reduced;
    this.setData({
      cap: { ...cap, content: cap.isOpened ? cap.content : null },
      stage: cap.isOpened ? (animate ? "opening" : "opened") : "sealed",
      date: fmtDateTime(cap.openAt), loading: false, checking: false, error: "",
    });
    if (animate) this._opening = setTimeout(() => { if (this.visible) this.setData({ stage: "opened" }); }, 850);
    if (cap.isOpened) return;
    if (!poll) this._delay = 1000;
    this.tick(poll);
  },
  tick(poll = false) {
    if (!this.visible || !this.data.cap) return;
    const cd = countdownTo(this.data.cap.openAt);
    const units = [cd.days, cd.hours, cd.minutes, cd.seconds].map((v, i) => ({ v: pad2(v), label: "天时分秒"[i], key: `${i}:${v}` }));
    this.setData({ units });
    if (cd.expired) {
      if (poll) this.retryLater();
      else void this.load(true);
    } else {
      this._tick = setTimeout(() => this.tick(), Math.min(1000, Math.max(60, Date.parse(this.data.cap.openAt) - Date.now() + 25)));
    }
  },
  retryLater() {
    this._poll = setTimeout(() => this.load(true), this._delay);
    this._delay = Math.min(5000, this._delay + 1000);
  },
  retry() { this._delay = 1000; void this.load(); },
  copyCode() { copyCode(this.data.code); },
  copyLink() { copyLink(this.data.code); },
  onShareAppMessage() {
    return { title: this.data.cap ? this.data.cap.title : "HelloTime Pro 时光胶囊", path: detailUrl(this.data.code) };
  },
  async favorite() {
    if (!useAuth.getState().user) return confirmFavorite();
    if (this.data.favoriteBusy || !this.data.cap) return;
    const { id, favoritedByMe, favoriteCount } = this.data.cap;
    const epoch = this._epoch;
    this.setData({ favoriteBusy: true });
    try {
      const result = await useCapsule.getState().toggle(id, favoritedByMe, favoriteCount);
      if (result && this.alive && this.data.cap && epoch === this._epoch) this.setData({ cap: { ...this.data.cap, ...result } });
    } catch (error) {
      if (this.visible && epoch === this._epoch) wx.showToast({ title: error.message, icon: "none" });
    } finally {
      if (this.alive) this.setData({ favoriteBusy: false });
    }
  },
});
