const { isoToLocalInput, pad2 } = require("../../utils/format");
const { timeRange, localTimestamp, addCalendarYears } = require("../../utils/rules");

const hour = 3600000;
const day = 24 * hour;
const presets = [
  { key: "soon", label: "稍后" }, { key: "hour", label: "1 小时" },
  { key: "day", label: "1 天" }, { key: "month", label: "30 天" }, { key: "year", label: "1 年" },
];
const marks = Array.from({ length: 12 }, (_, i) => {
  const angle = i * Math.PI / 6;
  return { i, left: (50 + 40 * Math.sin(angle)).toFixed(2), top: (50 - 40 * Math.cos(angle)).toFixed(2) };
});

Component({
  properties: { value: String, skin: String, accent: String },
  data: { date: "", time: "", start: "", end: "", track: 0, clockMode: "hour", angle: 0, marks, presets },
  observers: {
    value() { this.sync(); },
  },
  lifetimes: { attached() { this.sync(); } },
  methods: {
    sync() {
      if (!this.data.value) return;
      const date = this.data.value.slice(0, 10);
      const time = this.data.value.slice(11);
      const { min, max } = timeRange();
      const current = localTimestamp(this.data.value);
      const progress = Math.max(0, Math.min(1, (current - min) / (max - min)));
      const [h, m] = time.split(":").map(Number);
      const angle = this.data.clockMode === "hour" ? h % 12 * 30 : m * 6;
      this.setData({
        date, time, angle, track: Math.round(progress ** (1 / 2.8) * 100),
        start: isoToLocalInput(new Date(min).toISOString()).slice(0, 10),
        end: isoToLocalInput(new Date(max).toISOString()).slice(0, 10),
      });
    },
    emit(value) {
      const selected = localTimestamp(value);
      if (!Number.isFinite(selected)) return;
      const { min, max } = timeRange();
      const clamped = Math.max(min, Math.min(max, selected));
      this.triggerEvent("change", { value: isoToLocalInput(new Date(clamped).toISOString()) });
    },
    pickDate(e) { this.emit(`${e.detail.value}T${this.data.time}`); },
    pickTime(e) { this.emit(`${this.data.date}T${e.detail.value}`); },
    pickPreset(e) {
      const now = Date.now();
      const slots = { soon: now + 120000, hour: now + hour, day: now + day, month: now + 30 * day, year: addCalendarYears(now, 1) };
      this.emit(isoToLocalInput(new Date(slots[e.currentTarget.dataset.key]).toISOString()));
    },
    slide(e) {
      const { min, max } = timeRange();
      const time = min + (e.detail.value / 100) ** 2.8 * (max - min);
      this.emit(isoToLocalInput(new Date(time).toISOString()));
    },
    setClockMode(e) {
      this.setData({ clockMode: e.currentTarget.dataset.mode });
      this.sync();
    },
    editClock(turn) {
      let [h, m] = this.data.time.split(":").map(Number);
      if (this.data.clockMode === "hour") h = (h >= 12 ? 12 : 0) + Math.round(turn * 12) % 12;
      else m = Math.round(turn * 60) % 60;
      this.emit(`${this.data.date}T${pad2(h)}:${pad2(m)}`);
    },
    tapClock(e) {
      const touch = e.changedTouches && e.changedTouches[0];
      if (!touch) return;
      this.createSelectorQuery().select(".clock-face").boundingClientRect((box) => {
        if (!box) return;
        const x = touch.clientX - box.left - box.width / 2;
        const y = touch.clientY - box.top - box.height / 2;
        if (Math.hypot(x, y) < 8) return;
        this.editClock((Math.atan2(x, -y) / (Math.PI * 2) + 1) % 1);
      }).exec();
    },
    togglePeriod() {
      const [h, m] = this.data.time.split(":").map(Number);
      this.emit(`${this.data.date}T${pad2((h + 12) % 24)}:${pad2(m)}`);
    },
  },
});
