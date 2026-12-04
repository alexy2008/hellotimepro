const { useAuth } = require("../stores/auth");
const { appearance } = require("../stores/theme");
const { WEB_BASE_URL } = require("../config");

const PLAZA = "/pages/plaza/index";
const CREATE = "/pages/create/index";
const ME = "/pages/me/index";
const SETTINGS = "/pages/settings/index";

function loginUrl(target, register = false) {
  const page = register ? "register" : "login";
  return `/pages/${page}/index?target=${encodeURIComponent(target || "back")}`;
}

function confirmLogin(target, title, content) {
  wx.showModal({
    title, content, confirmText: "去登录", confirmColor: appearance().themeColors.accent,
    success: ({ confirm }) => { if (confirm) wx.navigateTo({ url: loginUrl(target) }); },
  });
}
function openCreate() {
  if (useAuth.getState().user) wx.switchTab({ url: CREATE });
  else confirmLogin("create", "登录后创建", "登录或注册后即可封存胶囊。");
}
function confirmFavorite() {
  confirmLogin("back", "登录后收藏", "登录后可将这枚胶囊加入收藏。");
}
function finishAuth(target, fallback = ME) {
  if (target === "create") wx.switchTab({ url: CREATE });
  else if (target === "settings") wx.redirectTo({ url: SETTINGS });
  else if (getCurrentPages().length > 1) wx.navigateBack();
  else wx.switchTab({ url: fallback });
}
function closeAuth() {
  if (getCurrentPages().length > 1) wx.navigateBack();
  else wx.switchTab({ url: PLAZA });
}
function detailUrl(code) { return `/pages/capsule/index?code=${encodeURIComponent(code)}`; }
function copyCode(code) { wx.setClipboardData({ data: code }); }
function copyLink(code) { wx.setClipboardData({ data: `${WEB_BASE_URL}/capsules/${encodeURIComponent(code)}` }); }

module.exports = { PLAZA, CREATE, ME, loginUrl, openCreate, confirmFavorite, finishAuth, closeAuth, detailUrl, copyCode, copyLink };
