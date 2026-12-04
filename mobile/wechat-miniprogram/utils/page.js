const { useTheme, appearance } = require("../stores/theme");

function paintWindow(state) {
  const backgroundColor = state.themeColors.background;
  wx.setBackgroundColor({ backgroundColor });
  wx.setNavigationBarColor({
    backgroundColor, frontColor: state.themeMode === "dark" ? "#ffffff" : "#000000",
  });
}

function createPage(options) {
  return Page({
    ...options,
    data: { ...appearance(), ...options.data },
    onLoad(query) {
      this.alive = true;
      const sync = () => {
        const state = appearance();
        this.setData(state);
        if (this.visible) paintWindow(state);
      };
      this._unsubTheme = useTheme.subscribe(sync);
      sync();
      if (options.onLoad) options.onLoad.call(this, query || {});
    },
    onShow() {
      this.visible = true;
      paintWindow(appearance());
      const bar = this.getTabBar && this.getTabBar();
      if (bar && options.tab) bar.setData({ selected: options.tab });
      if (options.onShow) options.onShow.call(this);
    },
    onHide() {
      this.visible = false;
      if (options.onHide) options.onHide.call(this);
    },
    onUnload() {
      this.alive = this.visible = false;
      if (this._unsubTheme) this._unsubTheme();
      if (options.onUnload) options.onUnload.call(this);
    },
  });
}
module.exports = { createPage };
