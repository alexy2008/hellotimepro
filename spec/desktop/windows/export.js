// 导出胶囊对话框（壳自有窗口；规范资源，五壳原样使用，见 spec/desktop/shell.md 7.1）。
// 契约：spec/desktop/shell.md（行为见 3.2、文件格式见 3.3、桥见 5、自测见 6）。
//
// 本文件只认 window.shellBridge，由各壳在页面脚本运行前注入：
//   Electron → preload + contextBridge；Tauri → initialization_script 包装 invoke。
// 桥的形状（全部返回 Promise）：
//   name                         壳名，写进导出文件
//   prefill()                    → { pageCode, clipboardText, draft }
//   prepare({ code, format })    → { status: "ok", capsule? , dataUrl? } | { status: "notfound" | "timeout" }
//                                  | { status: "error", message }
//                                  （壳会先把主窗口导航到该胶囊页，再在页面里取数据或出图）
//   save({ fileName, encoding, content }) → { ok: true, path } | { ok: false, canceled?, error? }
//   close()
//   selftestEntry()              → { present, sameClass, clicked }，仅自测模式：检查主窗口里的页面内入口
//   selftestDone(report)         仅自测模式（?auto=<code>）使用
"use strict";

const bridge = window.shellBridge;
const CODE_RE = /^[A-Z0-9]{8}$/;
const LINK_RE = /\/capsules\/([A-Za-z0-9]{8})(?=[/?#]|$)/;

const $ = (id) => document.getElementById(id);
const input = $("code");
const source = $("source");
const notice = $("notice");
const submit = $("submit");
const cancel = $("cancel");

let draft = false;
let busy = false;
let done = false;

/** 剪贴板文本 → 胶囊码：本身就是 8 位码，或是含 /capsules/<code> 的链接（详情页「复制链接」的产物）。 */
function codeFromClipboard(text) {
  if (typeof text !== "string") return null;
  const t = text.trim();
  if (/^[A-Za-z0-9]{8}$/.test(t)) return t.toUpperCase();
  const m = LINK_RE.exec(t);
  return m ? m[1].toUpperCase() : null;
}

function normalize(v) {
  return v.toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, 8);
}

function showNotice(text, tone) {
  notice.textContent = text;
  notice.dataset.tone = tone || "info";
  notice.hidden = !text;
}

function refresh() {
  const v = input.value;
  input.setAttribute("aria-invalid", v.length > 0 && !CODE_RE.test(v) ? "true" : "false");
  submit.disabled = busy || done || !CODE_RE.test(v);
  submit.textContent = busy ? "导出中…" : draft ? "离开并导出" : "导出";
}

function format() {
  return document.querySelector('input[name="format"]:checked').value;
}

function localTime(iso) {
  if (!iso) return "—";
  const d = new Date(iso);
  return isNaN(d) ? iso : `${d.toLocaleString("zh-CN", { hour12: false })}（${iso}）`;
}

function toJson(capsule) {
  const doc = { exportedAt: new Date().toISOString(), exportedBy: bridge.name, capsule };
  return JSON.stringify(doc, null, 2) + "\n";
}

function toMarkdown(c) {
  const lines = [
    `# ${c.title}`,
    "",
    `- 胶囊码：\`${c.code}\``,
    `- 创建者：${c.creator ? c.creator.nickname : "—"}`,
    `- 创建时间：${localTime(c.createdAt)}`,
    `- 开启时间：${localTime(c.openAt)}`,
    `- 状态：${c.isOpened ? "已开启" : "未开启"}`,
    `- 公开到广场：${c.inPlaza ? "是" : "否"}`,
    `- 收藏数：${c.favoriteCount}`,
    "",
    "---",
    "",
    c.content != null ? c.content : "（未到开启时间，正文尚未解封。）",
    "",
    `> 由 HelloTime Pro · ${bridge.name} 桌面壳导出于 ${localTime(new Date().toISOString())}`,
    "",
  ];
  return lines.join("\n");
}

/** 跑一次完整导出；返回 { status, path? , message? }，界面提示也在这里。 */
async function runExport(code, fmt) {
  const prep = await bridge.prepare({ code, format: fmt });
  if (prep.status === "notfound") return { status: "notfound", message: `查无此胶囊：${code}` };
  if (prep.status === "timeout") return { status: "timeout", message: "等待胶囊页加载超时，请确认后端在运行后重试。" };
  if (prep.status !== "ok") return { status: "error", message: prep.message || "导出失败" };

  let file;
  if (fmt === "png") {
    const comma = prep.dataUrl.indexOf(",");
    file = { fileName: `capsule-${code}.png`, encoding: "base64", content: prep.dataUrl.slice(comma + 1) };
  } else if (fmt === "md") {
    file = { fileName: `capsule-${code}.md`, encoding: "utf8", content: toMarkdown(prep.capsule) };
  } else {
    file = { fileName: `capsule-${code}.json`, encoding: "utf8", content: toJson(prep.capsule) };
  }
  const saved = await bridge.save(file);
  if (saved.ok) return { status: "saved", path: saved.path };
  if (saved.canceled) return { status: "canceled" };
  return { status: "error", message: saved.error || "写文件失败" };
}

async function onSubmit() {
  const code = input.value;
  if (!CODE_RE.test(code) || busy) return;
  busy = true;
  showNotice("");
  refresh();
  try {
    const r = await runExport(code, format());
    if (r.status === "saved") {
      done = true;
      draft = false;
      showNotice(`已保存到 ${r.path}`, "ok");
      cancel.textContent = "完成";
    } else if (r.status !== "canceled") {
      showNotice(r.message, "error");
    }
    // 导航过后主窗口已离开创建页，不再需要「离开并导出」的提醒
    if (r.status !== "error") draft = false;
  } catch (e) {
    showNotice(String((e && e.message) || e), "error");
  } finally {
    busy = false;
    refresh();
  }
}

async function init() {
  const pre = await bridge.prefill();
  draft = !!pre.draft;
  const fromClip = codeFromClipboard(pre.clipboardText);
  if (pre.pageCode) {
    input.value = pre.pageCode;
    source.textContent = "已填入当前胶囊页的胶囊码。";
  } else if (fromClip) {
    input.value = fromClip;
    source.textContent = "已填入剪贴板里的胶囊码。";
  }
  if (draft) showNotice("主窗口在创建页且有未封存的内容，导出会先跳转到胶囊页，这些内容将会丢失。", "error");
  refresh();
  input.focus();
  input.select();
  return pre;
}

// 自测模式：壳以 ?auto=<code>&missing=<code> 打开本窗口，按三种格式依次导出（壳在自测时直接写文件、
// 不弹保存框），再回读一次预填、检查主窗口里的页面内入口、试一枚不存在的码，把报告交回壳。覆盖除点击与原生保存框之外的整条链路。
async function selftest(code, missing) {
  const report = { shell: bridge.name, code, steps: [] };
  try {
    report.steps.push({ step: "prefill-before", ...(await bridge.prefill()) });
    for (const fmt of ["json", "md", "png"]) {
      report.steps.push({ step: `export-${fmt}`, ...(await runExport(code, fmt)) });
    }
    const after = await bridge.prefill();
    report.steps.push({ step: "prefill-after", pageCode: after.pageCode, draft: after.draft });
    report.steps.push({ step: "entry", ...(await bridge.selftestEntry()) });
    if (missing) report.steps.push({ step: "export-missing", ...(await runExport(missing, "json")) });
  } catch (e) {
    report.error = String((e && e.message) || e);
  }
  await bridge.selftestDone(report);
}

input.addEventListener("input", () => {
  const n = normalize(input.value);
  if (n !== input.value) input.value = n;
  if (done) {
    done = false;
    cancel.textContent = "取消";
    showNotice("");
  }
  refresh();
});
input.addEventListener("keydown", (e) => {
  if (e.key === "Enter") onSubmit();
  if (e.key === "Escape") bridge.close();
});
submit.addEventListener("click", onSubmit);
cancel.addEventListener("click", () => bridge.close());

const params = new URLSearchParams(location.search);
if (params.get("auto")) {
  selftest(params.get("auto"), params.get("missing"));
} else {
  init().catch((e) => {
    showNotice(String((e && e.message) || e), "error");
    refresh();
  });
}
