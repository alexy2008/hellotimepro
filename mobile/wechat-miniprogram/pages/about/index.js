const { createPage } = require("../../utils/page");
const { api } = require("../../utils/api");

createPage({
  data: { stack: null, status: "", error: "" },
  onLoad() { void this.reload(); },
  async reload() {
    this.setData({ status: "正在连接…", error: "" });
    try {
      const data = await api.health();
      const db = data.stack.items.find((item) => item.role === "database");
      if (this.alive) this.setData({ stack: data.stack, status: `服务在线 · API ${data.version} · ${db ? db.name : "数据库未知"}` });
    } catch (error) {
      if (this.alive) this.setData({ stack: null, status: "服务暂不可用", error: error.message });
    }
  },
});
