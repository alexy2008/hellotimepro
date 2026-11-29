// ============================================================
// Electron preload（只挂在壳自有窗口上：导出对话框 / 关于本壳）。
// contextIsolation=true 下，页面只能看到这里 expose 的 shellBridge，
// 看不到 Node / ipcRenderer 原始对象 —— 这是 Electron 的安全边界。
// 桥的形状见 spec/desktop/shell.md 第 5 节，五壳一致。
// 主窗口（内嵌前端）不挂任何 preload：前端不感知壳。
// ============================================================
const { contextBridge, ipcRenderer } = require("electron");

contextBridge.exposeInMainWorld("shellBridge", {
  name: "Electron",
  prefill: () => ipcRenderer.invoke("shell:prefill"),
  prepare: (req) => ipcRenderer.invoke("shell:prepare", req),
  save: (file) => ipcRenderer.invoke("shell:save", file),
  aboutInfo: () => ipcRenderer.invoke("shell:about-info"),
  close: () => ipcRenderer.invoke("shell:close"),
  selftestEntry: () => ipcRenderer.invoke("shell:selftest-entry"),
  selftestDone: (report) => ipcRenderer.invoke("shell:selftest-done", report),
});
