// 注入主窗口：在页面里按码取胶囊详情。（契约：spec/desktop/shell.md）
// 与页面同源，走被内嵌前端自己的 /api 路由（dev 模式即前端 dev server 的代理）；
// GET /api/v1/capsules/{code} 在契约里是 security: []，凭码即可见，不涉及鉴权。
(async ({ code }) => {
  const res = await fetch("/api/v1/capsules/" + encodeURIComponent(code), {
    headers: { Accept: "application/json" },
    cache: "no-store",
  });
  let body = null;
  try {
    body = await res.json();
  } catch {
    body = null;
  }
  return { status: res.status, body };
})
