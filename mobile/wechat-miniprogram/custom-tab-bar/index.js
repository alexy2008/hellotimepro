const { useTheme, appearance } = require("../stores/theme");
const { openCreate } = require("../utils/navigation");

Component({
  data: {
    ...appearance(),
    selected: "plaza",
    tabs: [
      { name: "plaza", label: "广场", icon: "⌂" },
      { name: "open", label: "开启", icon: "◷" },
      { name: "create", label: "创建", icon: "＋" },
      { name: "me", label: "我的", icon: "♙" },
    ],
  },
  lifetimes: {
    attached() {
      const sync = () => this.setData(appearance());
      this.unsubscribe = useTheme.subscribe(sync);
      sync();
    },
    detached() { if (this.unsubscribe) this.unsubscribe(); },
  },
  pageLifetimes: {
    show() {
      const route = getCurrentPages().slice(-1)[0];
      if (route) this.setData({ selected: route.route.split("/")[1] });
    },
  },
  methods: {
    switchTab(e) {
      const tab = e.currentTarget.dataset.name;
      if (tab === this.data.selected) return;
      if (tab === "create") openCreate();
      else wx.switchTab({ url: `/pages/${tab}/index` });
    },
  },
});
