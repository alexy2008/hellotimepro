// 注入主窗口：把胶囊详情卡片渲染成 PNG（data URL）。（契约：spec/desktop/shell.md）
// 依赖壳事先注入的 third_party/html-to-image.js（挂在 window.htmlToImage）；
// 库只存在于壳目录，不进被内嵌前端。皮肤与明暗主题就是用户当前看到的。
(async ({ code }) => {
  const lib = window.htmlToImage;
  if (!lib) throw new Error("出图库未注入");
  const el = document.querySelector('[data-testid="capsule-detail"]');
  if (!el || el.getAttribute("data-code") !== code) throw new Error("页面上找不到这枚胶囊的卡片");
  if (document.fonts && document.fonts.ready) await document.fonts.ready;
  // 给入场动画留一点时间，避免截到半透明的中间帧
  await new Promise((r) => setTimeout(r, 400));
  // html-to-image 把节点连同计算样式克隆进 SVG 再栅格化，克隆里的 CSS 动画会从第一帧重播；
  // 2.0 皮肤的入场动画（信纸展开、逐段淡入，fill-mode: both）第一帧是透明的，图里就成了空白。
  // 出图期间临时关掉动画与过渡，元素停在最终态；出完图立刻移除，页面恢复原样。
  const freeze = document.createElement("style");
  freeze.textContent = "*,*::before,*::after{animation:none!important;transition:none!important}";
  document.head.appendChild(freeze);
  // 内联 SVG（如琥珀皮肤的邮戳）的 fill / stroke 来自皮肤 CSS 的类选择器，克隆后丢失会画成黑块；
  // 出图期间把这些计算值临时写成内联样式，出完图还原。
  const SVG_PROPS = ["fill", "stroke", "stroke-width", "stroke-dasharray", "opacity", "font", "letter-spacing"];
  const patched = [];
  for (const node of el.querySelectorAll("svg *")) {
    const cs = getComputedStyle(node);
    patched.push([node, node.getAttribute("style")]);
    for (const prop of SVG_PROPS) node.style.setProperty(prop, cs.getPropertyValue(prop));
  }
  try {
    const bg = getComputedStyle(document.body).backgroundColor;
    // 卡片根节点常靠 margin: auto 居中（如 React 的 .wrap--narrow），克隆时被固化成像素外边距，
    // 整体右移出画布被裁掉——克隆根节点的外边距清零。
    // 壳注入的页面内入口（data-shell）不属于胶囊内容，不进图
    const filter = (node) => !(node instanceof Element && node.hasAttribute("data-shell"));
    return await lib.toPng(el, { pixelRatio: 2, backgroundColor: bg, cacheBust: true, style: { margin: "0" }, filter });
  } finally {
    freeze.remove();
    for (const [node, style] of patched) {
      if (style === null) node.removeAttribute("style");
      else node.setAttribute("style", style);
    }
  }
})
