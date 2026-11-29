// ============================================================
// Electron 主窗口 preload（契约 spec/desktop/shell.md 5.1）：只暴露一个无参函数。
// 页面内「导出胶囊」按钮（inject/export-button.js，由主进程注入）点击时调用它，
// 主进程收到后打开导出对话框。不接收数据、不返回数据；被内嵌前端的代码不调用它。
// ============================================================
const { contextBridge, ipcRenderer } = require("electron");

contextBridge.exposeInMainWorld("__helloShellOpenExport", () => ipcRenderer.send("shell:page-open-export"));
