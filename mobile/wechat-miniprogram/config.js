const defaults = { API_BASE: "http://127.0.0.1:9080", WEB_BASE_URL: "http://localhost:7173" };
let extra = {};
try { extra = wx.getExtConfigSync() || {}; } catch (_) {}
function base(key) {
  return String(extra[key] || defaults[key]).replace(/\/+$/, "");
}
module.exports = { API_BASE: base("API_BASE"), WEB_BASE_URL: base("WEB_BASE_URL") };
