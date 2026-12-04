const { create } = require("../utils/store");
const { api, configureApi } = require("../utils/api");
const KEY = "hellotime.auth";

function persist({ user, refreshToken }) {
  try {
    if (refreshToken) wx.setStorageSync(KEY, { user, refreshToken });
    else wx.removeStorageSync(KEY);
  } catch (_) {}
}

const useAuth = create((set, get) => ({
  user: null, accessToken: null, refreshToken: null, epoch: 0,

  hydrate() {
    try {
      const saved = wx.getStorageSync(KEY);
      if (saved && saved.user && saved.refreshToken) {
        set({ user: saved.user, refreshToken: saved.refreshToken });
      }
    } catch (_) {}
  },
  setTokens({ user, accessToken, refreshToken }) {
    set({ user, accessToken, refreshToken, epoch: get().epoch + 1 });
    persist(get());
  },
  patchTokens({ accessToken, refreshToken }) {
    set({ accessToken, refreshToken });
    persist(get());
  },
  updateUser(user) {
    if (get().user && get().user.id === user.id) {
      set({ user });
      persist(get());
    }
  },
  async logout(callServer = true) {
    const { refreshToken, epoch } = get();
    set({ user: null, accessToken: null, refreshToken: null, epoch: epoch + 1 });
    persist(get());
    if (callServer && refreshToken) {
      try { await api.logout(refreshToken); } catch (_) {}
    }
  },
}));

configureApi({
  current: useAuth.getState,
  rotate: (tokens) => useAuth.getState().patchTokens(tokens),
  lost: () => useAuth.getState().logout(false),
});
module.exports = { useAuth };
