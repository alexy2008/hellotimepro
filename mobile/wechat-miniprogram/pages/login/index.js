const { createPage } = require("../../utils/page");
const { api } = require("../../utils/api");
const { useAuth } = require("../../stores/auth");
const { loginUrl, finishAuth, closeAuth } = require("../../utils/navigation");

createPage({
  data: { email: "", password: "", busy: false, error: "" },
  onLoad(query) {
    this._target = query.target || "back";
    if (useAuth.getState().user) finishAuth(this._target);
  },
  email(e) { this.setData({ email: e.detail.value }); },
  password(e) { this.setData({ password: e.detail.value }); },
  async submit() {
    if (this.data.busy) return;
    if (!this.data.email.trim() || !this.data.password) return this.setData({ error: "请输入邮箱和密码。" });
    this.setData({ busy: true, error: "" });
    const { epoch } = useAuth.getState();
    try {
      const tokens = await api.login({ email: this.data.email.trim(), password: this.data.password });
      if (!this.visible || useAuth.getState().epoch !== epoch) return;
      useAuth.getState().setTokens(tokens);
      finishAuth(this._target);
    } catch (error) {
      if (this.visible) this.setData({ error: error.message });
    } finally {
      if (this.alive) this.setData({ busy: false });
    }
  },
  register() { wx.redirectTo({ url: loginUrl(this._target, true) }); },
  close: closeAuth,
});
