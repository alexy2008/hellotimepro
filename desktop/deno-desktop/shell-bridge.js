// Deno desktop 侧的 shellBridge：main.ts 的 Deno.serve 在壳窗口 HTML 的 </head> 前插入本脚本。
// Deno 在每个窗口的页面脚本运行前就注入了全局 bindings（一个 Proxy），这里只是把它包成统一形状；
// 每个方法对应 main.ts 里 win.bind 注册的同名异步函数。
// 例外是 prepare：Deno 侧拆成 prepareStart（发起，立即返回任务号）+ preparePoll（轮询结果），
// 避开「绑定调用未返回时主窗口导航会卡住回传」的问题，这里再把它包回一个 Promise。
// 桥的形状见 spec/desktop/shell.md 第 5 节，五壳一致。
window.shellBridge = {
  name: "Deno desktop",
  prefill: () => bindings.prefill(),
  prepare: async ({ code, format }) => {
    const id = await bindings.prepareStart(code, format);
    for (;;) {
      const result = await bindings.preparePoll(id);
      if (result) return result;
      await new Promise((r) => setTimeout(r, 200));
    }
  },
  save: (file) => bindings.save(file),
  aboutInfo: () => bindings.aboutInfo(),
  close: () => bindings.close(),
  selftestEntry: () => bindings.selftestEntry(),
  selftestDone: (report) => bindings.selftestDone(report),
};
