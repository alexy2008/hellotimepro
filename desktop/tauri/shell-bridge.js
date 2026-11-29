// Tauri 侧的 shellBridge：经 initialization_script 注入到壳自有窗口（导出对话框 / 关于本壳），
// 在页面脚本运行前就位。每个方法都映射到 Rust 的 #[tauri::command]（见 src-tauri/src/lib.rs）。
// 桥的形状见 spec/desktop/shell.md 第 5 节，五壳一致。
// Electron 侧对应的是 preload + contextBridge（desktop/electron/shell-preload.cjs）。
window.shellBridge = (() => {
  const invoke = (cmd, args) => window.__TAURI__.core.invoke(cmd, args);
  return {
    name: "Tauri",
    prefill: () => invoke("shell_prefill"),
    prepare: ({ code, format }) => invoke("shell_prepare", { code, format }),
    save: (file) => invoke("shell_save", { file }),
    aboutInfo: () => invoke("shell_about_info"),
    close: () => invoke("shell_close"),
    selftestEntry: () => invoke("shell_selftest_entry"),
    selftestDone: (report) => invoke("shell_selftest_done", { report }),
  };
})();
