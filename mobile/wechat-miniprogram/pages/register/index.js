const { createPage } = require("../../utils/page");
const { api } = require("../../utils/api");
const { useAuth } = require("../../stores/auth");
const { validNickname, validPassword } = require("../../utils/rules");
const { loginUrl, finishAuth, closeAuth } = require("../../utils/navigation");
const avatars = require("../../tokens/avatars");

createPage({
  data: { avatars, avatarId: "", email: "", nickname: "", password: "", busy: false, error: "", nicknameState: "" },
  onLoad(query) {
    this._target = query.target || "create";
    if (useAuth.getState().user) finishAuth(this._target);
  },
  email(e) { this.setData({ email: e.detail.value }); },
  nickname(e) { this.setData({ nickname: e.detail.value, nicknameState: "", error: "" }); },
  password(e) { this.setData({ password: e.detail.value }); },
  pickAvatar(e) { this.setData({ avatarId: e.currentTarget.dataset.id }); },
  async submit() {
    if (this.data.busy) return;
    const { email, nickname, password, avatarId } = this.data;
    if (!email.trim()) return this.setData({ error: "请输入邮箱。" });
    if (!validNickname(nickname.trim())) return this.setData({ nicknameState: "invalid", error: "昵称须为 2–20 个字母、数字、下划线或连字符。" });
    if (!validPassword(password)) return this.setData({ error: "密码须为 8–128 位，且包含字母和数字。" });
    if (!avatarId) return this.setData({ error: "请选择一个头像。" });
    this.setData({ busy: true, error: "", nicknameState: "" });
    const { epoch } = useAuth.getState();
    try {
      const tokens = await api.register({ email: email.trim(), nickname: nickname.trim(), password, avatarId });
      if (!this.visible || useAuth.getState().epoch !== epoch) return;
      useAuth.getState().setTokens(tokens);
      finishAuth(this._target);
    } catch (error) {
      if (this.visible) this.setData({ error: error.message, nicknameState: error.errorCode === "CONFLICT" && Array.isArray(error.details) && error.details.some((detail) => detail.field === "nickname") ? "taken" : "" });
    } finally {
      if (this.alive) this.setData({ busy: false });
    }
  },
  login() { wx.redirectTo({ url: loginUrl(this._target) }); },
  close: closeAuth,
});
