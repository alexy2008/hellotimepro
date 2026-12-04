const { useTheme } = require("../../stores/theme");

Component({
  properties: { title: String, back: String, about: Boolean, skin: String, mode: String },
  data: { top: 20, rowHeight: 40, reserved: 96 },
  lifetimes: {
    attached() {
      const { statusBarHeight, windowWidth } = wx.getWindowInfo();
      const menu = wx.getMenuButtonBoundingClientRect();
      this.setData({
        top: statusBarHeight,
        rowHeight: menu.height ? menu.height + 2 * Math.max(0, menu.top - statusBarHeight) : 44,
        reserved: menu.left > 0 ? windowWidth - menu.left + 8 : 96,
      });
    },
  },
  methods: {
    selectSkin(e) { useTheme.getState().update({ skin: e.currentTarget.dataset.skin }); },
    toggleMode() { useTheme.getState().toggle(); },
    goBack() {
      if (getCurrentPages().length > 1) wx.navigateBack();
      else wx.switchTab({ url: this.data.back });
    },
    goAbout() { wx.navigateTo({ url: "/pages/about/index" }); },
  },
});
