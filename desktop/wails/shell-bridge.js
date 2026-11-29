// Wails 侧的 shellBridge：资源服务器在壳窗口 HTML 的 </head> 前插入本脚本，先于页面脚本运行。
// 每个方法经 Wails 运行时 Call.ByName 调到 Go 的 ShellService 方法（见 main.go）。
// 桥的形状见 spec/desktop/shell.md 第 5 节，五壳一致。
// 对照：Electron 用 preload + contextBridge，Tauri 用 initialization_script 包装 invoke。
window.shellBridge = (() => {
  const runtime = import("/wails/runtime.js");
  const call = async (method, ...args) => (await runtime).Call.ByName("main.ShellService." + method, ...args);
  return {
    name: "Wails",
    prefill: () => call("Prefill"),
    prepare: ({ code, format }) => call("Prepare", code, format),
    save: (file) => call("Save", file),
    aboutInfo: () => call("AboutInfo"),
    close: () => call("Close"),
    selftestEntry: () => call("SelftestEntry"),
    selftestDone: (report) => call("SelftestDone", report),
  };
})();
