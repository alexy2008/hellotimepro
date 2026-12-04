const { api } = require("../../utils/api");
const { codeOf } = require("../../utils/rules");
const { detailUrl } = require("../../utils/navigation");
const { offer } = require("../../utils/handoff");

Component({
  data: { code: "", cells: Array.from({ length: 8 }, (_, i) => ({ i, char: "" })), busy: false, error: "" },
  lifetimes: { detached() { this.cancel(); } },
  pageLifetimes: { hide() { this.cancel(); } },
  methods: {
    cancel() {
      this._seq = (this._seq || 0) + 1;
      if (this.data.busy) this.setData({ busy: false });
    },
    update(value) {
      const code = codeOf(value);
      if (code === this.data.code && !this.data.error) return code;
      this.cancel();
      this.setData({ code, cells: Array.from({ length: 8 }, (_, i) => ({ i, char: code[i] || "" })), error: "" });
      if (code.length === 8) void this.open();
      return code;
    },
    input(e) { return this.update(e.detail.value); },
    paste() {
      const seq = this._seq;
      wx.getClipboardData({
        success: ({ data }) => { if (seq === this._seq) this.update(data); },
        fail: () => { if (seq === this._seq) this.setData({ error: "无法读取剪贴板" }); },
      });
    },
    async open() {
      if (this.data.busy || this.data.code.length !== 8) return;
      this.cancel();
      const seq = this._seq;
      const { code } = this.data;
      this.setData({ busy: true, error: "" });
      try {
        const capsule = await api.capsuleByCode(code);
        if (seq !== this._seq) return;
        offer(capsule);
        wx.hideKeyboard();
        wx.navigateTo({ url: detailUrl(capsule.code), fail: () => {
          if (seq === this._seq) this.setData({ error: "无法打开详情，请重试" });
        } });
      } catch (error) {
        if (seq === this._seq) this.setData({ error: error.status === 404 ? "查无此码，请核对胶囊码。" : error.message });
      } finally {
        if (seq === this._seq) this.setData({ busy: false });
      }
    },
  },
});
