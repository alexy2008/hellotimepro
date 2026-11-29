// 注入主窗口：探测页面状态。只读 spec/ui/testids.md 规定的钩子，不依赖任何前端内部实现。（契约：spec/desktop/shell.md）
// 约定：每个注入片段都是一个函数表达式，壳用 `(片段)(参数 JSON)` 调用，返回值或 Promise。
(() => {
  const q = (s) => document.querySelector(s);
  const detail = q('[data-testid="capsule-detail"]');
  const receipt = q('[data-testid="sealed-receipt"]');
  const title = q('[data-testid="create-title"]');
  const content = q('[data-testid="create-content"]');
  const filled = (el) => !!(el && typeof el.value === "string" && el.value.trim());
  return {
    origin: location.origin,
    path: location.pathname,
    detailCode: detail ? detail.getAttribute("data-code") : null,
    receiptCode: receipt ? receipt.getAttribute("data-code") : null,
    notFound: !!q('[data-testid="detail-not-found"]'),
    // 在创建页填了内容、还没封存：导航离开会丢失草稿
    draft: location.pathname === "/create" && !receipt && (filled(title) || filled(content)),
  };
})
