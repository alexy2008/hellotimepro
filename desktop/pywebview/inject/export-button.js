// 注入主窗口：在胶囊详情页的「复制胶囊码」后面插一个「导出胶囊」按钮，并一直守着它。（契约：spec/desktop/shell.md 3.4）
// 每次主窗口整页加载后由壳注入一次；重复注入是安全的（第二次直接返回）。
// 样式不自带：class 照抄 copy-code 按钮，图标 svg 的 class 照抄 copy-code 里的图标——
// 于是按钮随皮肤（paper / amber）与明暗自动变化。点击时调壳在本页定义的 window.__helloShellOpenExport()。
(() => {
  if (window.__helloShellEntry) return "already";
  window.__helloShellEntry = true;

  // 「下载」图标：描边路径，颜色由皮肤的 .ic 等类给（stroke: currentColor）
  const ICON_PATH = '<path d="M12 4v11"/><path d="M7.5 10.5 12 15l4.5-4.5"/><path d="M5 19h14"/>';

  const ensure = () => {
    const detail = document.querySelector('[data-testid="capsule-detail"]');
    const copy = detail && detail.querySelector('[data-testid="copy-code"]');
    if (!copy || !copy.parentElement) return;
    const existing = document.querySelector('[data-shell="export"]');
    if (existing && existing.previousElementSibling === copy) return;
    if (existing) existing.remove(); // 前端重排后位置不对：拿掉重插

    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = copy.className;
    btn.setAttribute("data-shell", "export");
    const copyIcon = copy.querySelector("svg");
    const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    svg.setAttribute("viewBox", "0 0 24 24");
    svg.setAttribute("aria-hidden", "true");
    if (copyIcon && copyIcon.getAttribute("class")) svg.setAttribute("class", copyIcon.getAttribute("class"));
    svg.innerHTML = ICON_PATH;
    btn.append(svg, document.createTextNode("导出胶囊"));
    btn.addEventListener("click", () => {
      if (typeof window.__helloShellOpenExport === "function") window.__helloShellOpenExport();
    });
    copy.insertAdjacentElement("afterend", btn);
  };

  // 前端重新渲染（切换胶囊、到点开启、切换皮肤）会把按钮冲掉：观察整页，缺了就补
  let queued = false;
  new MutationObserver(() => {
    if (queued) return;
    queued = true;
    requestAnimationFrame(() => {
      queued = false;
      ensure();
    });
  }).observe(document.documentElement, { childList: true, subtree: true });
  ensure();
  return "installed";
})
