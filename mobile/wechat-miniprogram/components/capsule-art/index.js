const { capsuleColors } = require("../../utils/capsule-colors");
Component({
  properties: {
    skin: String, code: String, stage: { type: String, value: "sealed" },
    small: Boolean, reduced: Boolean,
  },
  data: { paint: "" },
  observers: {
    code(code) {
      const c = capsuleColors(code);
      this.setData({ paint: `--cap-light:${c.light};--cap-deep:${c.deep};--cap-accent:${c.accent};--cap-glow:${c.glow}` });
    },
  },
});
