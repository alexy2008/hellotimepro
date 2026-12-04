const { create } = require("../utils/store");
const palette = require("../tokens/palette");
const KEY = "hellotime.appearance";

function save(skin, mode, reduced) {
  try { wx.setStorageSync(KEY, { skin, mode, reduced }); } catch (_) {}
}

const useTheme = create((set, get) => ({
  skin: "paper",
  mode: "light",
  reduced: false,
  hydrate() {
    try {
      const saved = wx.getStorageSync(KEY) || {};
      set({
        skin: saved.skin === "amber" ? "amber" : "paper",
        mode: saved.mode === "dark" ? "dark" : "light",
        reduced: saved.reduced === true,
      });
    } catch (_) {}
  },
  update(change) {
    set(change);
    const { skin, mode, reduced } = get();
    save(skin, mode, reduced);
  },
  toggle() { get().update({ mode: get().mode === "dark" ? "light" : "dark" }); },
}));

function appearance() {
  const { skin, mode, reduced } = useTheme.getState();
  const colors = palette[skin][mode];
  return {
    skin, themeMode: mode, reduced,
    themeColors: {
      accent: colors["color-accent"], danger: colors["color-danger"],
      background: colors["color-bg"],
    },
  };
}
module.exports = { useTheme, appearance };
