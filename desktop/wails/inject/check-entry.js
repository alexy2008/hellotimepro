// 注入主窗口（仅自测）：检查页面内入口是否就位，并模拟点击一次。（契约：spec/desktop/shell.md 第 6 节 entry 步骤）
// 「点击是否真的到达壳」由壳自己判断（主窗口通道被调用时壳记一笔），这里只负责页面一侧。
(async () => {
  // 按钮由 MutationObserver 在下一帧补回，给它一点时间
  for (let i = 0; i < 20 && !document.querySelector('[data-shell="export"]'); i++) {
    await new Promise((r) => setTimeout(r, 100));
  }
  const btn = document.querySelector('[data-shell="export"]');
  const copy = document.querySelector('[data-testid="capsule-detail"] [data-testid="copy-code"]');
  const result = {
    present: !!btn && document.querySelectorAll('[data-shell="export"]').length === 1,
    sameClass: !!btn && !!copy && btn.className === copy.className,
  };
  if (btn) btn.click();
  return result;
})
