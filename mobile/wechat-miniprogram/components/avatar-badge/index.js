const avatars = require("../../tokens/avatars");
const byId = Object.fromEntries(avatars.map((item) => [item.id, item]));

Component({
  properties: { name: String, avatarId: String, skin: { type: String, value: "paper" }, size: { type: Number, value: 38 } },
  data: { ink: "", image: "", initial: "", visible: true },
  observers: {
    "name, avatarId, skin": function (name, id, skin) {
      const avatar = byId[id] || byId.neo;
      this.setData({
        ink: avatar.primaryColor,
        image: `/assets/avatars/${skin === "amber" ? "amber-" : ""}${avatar.id}.png`,
        initial: [...(name || avatar.name)][0],
        visible: true,
      });
    },
  },
  methods: { onImgError() { this.setData({ visible: false }); } },
});
