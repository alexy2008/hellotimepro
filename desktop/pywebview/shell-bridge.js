// pywebview 侧的 shellBridge：app.py 的本地 HTTP 服务在壳窗口 HTML 的 </head> 前插入本脚本。
// pywebview 把 js_api（Python 的 ShellApi 对象）挂到 window.pywebview.api，但要等 pywebviewready 事件
// 之后才可用——所以每次调用先等它就绪。方法名即 Python 方法名（snake_case）。
// 桥的形状见 spec/desktop/shell.md 第 5 节，五壳一致。
window.shellBridge = (() => {
  const ready = new Promise((resolve) => {
    if (window.pywebview && window.pywebview.api && window.pywebview.api.prefill) resolve();
    else window.addEventListener("pywebviewready", () => resolve(), { once: true });
  });
  const call = async (method, ...args) => {
    await ready;
    return window.pywebview.api[method](...args);
  };
  return {
    name: "pywebview",
    prefill: () => call("prefill"),
    prepare: ({ code, format }) => call("prepare", code, format),
    save: (file) => call("save", file),
    aboutInfo: () => call("about_info"),
    close: () => call("close"),
    selftestEntry: () => call("selftest_entry"),
    selftestDone: (report) => call("selftest_done", report),
  };
})();
