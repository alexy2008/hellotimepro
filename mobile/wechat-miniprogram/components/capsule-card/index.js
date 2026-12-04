const { countdownLabel, fmtDateTime, fmtNumber } = require("../../utils/format");
const { capsuleColors } = require("../../utils/capsule-colors");

Component({
  properties: { item: Object, skin: String, showDelete: Boolean, featured: Boolean, now: Number },
  data: { countdown: "", date: "", count: "", progress: 0, paint: "" },
  observers: {
    "item, now": function (item, now) {
      if (!item) return;
      const end = new Date(item.openAt).getTime();
      const start = new Date(item.createdAt).getTime();
      const progress = item.isOpened ? 100 : Math.max(0, Math.min(99, ((now || Date.now()) - start) / (end - start) * 100));
      this.setData({
        countdown: item.isOpened ? "已开启" : countdownLabel(item.openAt, now || Date.now()),
        date: fmtDateTime(item.openAt), count: fmtNumber(item.favoriteCount || 0),
        progress: Number.isFinite(progress) ? progress : 0,
        paint: capsuleColors(item.code).deep,
      });
    },
  },
  methods: {
    onOpen() { this.triggerEvent("opencard", { code: this.data.item.code }); },
    onFav() {
      const { id, favoritedByMe } = this.data.item;
      this.triggerEvent("favtoggle", { id, favoritedByMe: !!favoritedByMe });
    },
    onDelete() { this.triggerEvent("deletecard", { id: this.data.item.id }); },
  },
});
