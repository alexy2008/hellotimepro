const { createPage } = require("../../utils/page");
const { api } = require("../../utils/api");
const { useAuth } = require("../../stores/auth");
const { validNickname, validPassword } = require("../../utils/rules");
const { loginUrl } = require("../../utils/navigation");
const avatars = require("../../tokens/avatars");

createPage({
  data: { user: null, avatars, nickname: "", avatarId: "", current: "", password: "", confirm: "", nicknameState: "" },
  onLoad() {
    const { user } = useAuth.getState();
    if (!user) {
      wx.redirectTo({ url: loginUrl("settings") });
      return;
    }
    this.setData({ user, nickname: user.nickname, avatarId: user.avatarId });
    this._unsubscribe = useAuth.subscribe(({ user }) => {
      if (!user) this.setData({ user: null, nickname: "", avatarId: "", current: "", password: "", confirm: "" });
    });
  },
  onUnload() { if (this._unsubscribe) this._unsubscribe(); },
  input(e) {
    const { name } = e.currentTarget.dataset;
    const patch = { [name]: e.detail.value };
    if (name === "nickname") Object.assign(patch, { nicknameState: "", profileError: "", profileInfo: "" });
    this.setData(patch);
  },
  pickAvatar(e) { this.setData({ avatarId: e.currentTarget.dataset.id, profileInfo: "" }); },
  reset() {
    const { user } = this.data;
    if (user) this.setData({ nickname: user.nickname, avatarId: user.avatarId, profileInfo: "", profileError: "", nicknameState: "" });
  },
  async save() {
    const { user, nickname, avatarId, profileBusy } = this.data;
    if (!user || profileBusy) return;
    const next = nickname.trim();
    if (!validNickname(next)) return this.setData({ profileError: "昵称须为 2–20 个字母、数字、下划线或连字符。", nicknameState: "invalid" });
    if (next === user.nickname && avatarId === user.avatarId) return this.setData({ profileInfo: "没有改动", profileError: "" });
    this.setData({ profileBusy: true, profileError: "", profileInfo: "", nicknameState: "" });
    const { epoch } = useAuth.getState();
    try {
      const updated = await api.updateProfile({ nickname: next, avatarId });
      if (this.alive && epoch === useAuth.getState().epoch) {
        useAuth.getState().updateUser(updated);
        this.setData({ user: updated, profileInfo: "已保存" });
      }
    } catch (error) {
      if (this.alive && epoch === useAuth.getState().epoch) this.setData({ profileError: error.message, nicknameState: error.errorCode === "CONFLICT" && Array.isArray(error.details) && error.details.some((detail) => detail.field === "nickname") ? "taken" : "" });
    } finally {
      if (this.alive) this.setData({ profileBusy: false });
    }
  },
  async changePassword() {
    const { current, password, confirm, user, passwordBusy } = this.data;
    if (passwordBusy || !user) return;
    if (!current) return this.setData({ passwordError: "请输入当前密码。" });
    if (!validPassword(password)) return this.setData({ passwordError: "新密码须为 8–128 位，且包含字母和数字。" });
    if (password !== confirm) return this.setData({ passwordError: "两次输入的新密码不一致。" });
    const { epoch } = useAuth.getState();
    this.setData({ passwordBusy: true, passwordError: "" });
    try {
      await api.changePassword({ currentPassword: current, newPassword: password });
      if (epoch !== useAuth.getState().epoch) return;
      void useAuth.getState().logout(false);
      if (this.visible) {
        wx.showToast({ title: "密码已更新，请重新登录", icon: "none" });
        wx.redirectTo({ url: loginUrl("settings") });
      }
    } catch (error) {
      if (this.alive && epoch === useAuth.getState().epoch) this.setData({ passwordError: error.message });
    } finally {
      if (this.alive) this.setData({ passwordBusy: false });
    }
  },
  login() { wx.redirectTo({ url: loginUrl("settings") }); },
});
