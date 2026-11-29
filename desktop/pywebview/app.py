"""
HelloTime Pro · pywebview 壳层（Python）

pywebview 的壳哲学：**借系统 WebView**（macOS WKWebView / Windows WebView2 / Linux WebKitGTK 或 Qt），
壳层用 **Python** 编写，网页调 Python 走 js_api——把一个 Python 对象挂给窗口，
页面里就有 window.pywebview.api.<方法>()，返回 Promise。呼应 backends/fastapi（Python）。

薄封装：主窗口原样加载 frontends/solid 的 Vite dev server（./run 拉起，端口 7194），
不改前端一行代码。主窗口只挂一个只有 open_export 方法的 js_api（MainApi），供壳注入的
页面内「导出胶囊」按钮调用（契约 5.1）；前端代码不调用它。

壳层功能（契约 spec/desktop/shell.md；壳自有窗口页面用 spec/desktop/windows，注入片段在本目录 inject/）：
  · 胶囊 → 导出胶囊…：对话框预填码 → 主窗口导航到该胶囊页 → 注入脚本在页面里取数据或出图
    → 原生保存框 → Python 写文件
  · 关于本壳：只展示壳层技术信息

与另外几个壳的关键差异（教学点）：
  1. 壳窗口页面由本进程起的一个 127.0.0.1 小 HTTP 服务供给（标准库 http.server），
     直接读仓库里的 spec/desktop/windows——Python 不编译，没有 go:embed 那样的限制。
  2. js_api 按窗口挂：两个壳窗口挂 ShellApi，主窗口只挂只有一个方法的 MainApi，
     「只接受壳窗口调用」「主窗口只能打开导出框」都由构造保证。
  3. 主窗口注入用 evaluate_js：带回调时会等 Promise 落定，结果从回调回来，Python 用 Event 等待。
  4. pywebview 的菜单不支持快捷键（MenuAction 没有 shortcut 参数），⌘E 做不了，只能点菜单。
"""

from __future__ import annotations

import base64
import json
import os
import platform
import sys
import threading
import time
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from importlib.metadata import version
from pathlib import Path
from typing import Any

import webview
from webview.menu import Menu, MenuAction

HERE = Path(__file__).resolve().parent
WINDOWS = HERE.parent.parent / "spec" / "desktop" / "windows"
FRONTEND_DIR = HERE.parent.parent / "frontends" / "solid"
RENDERER_URL = os.environ.get("RENDERER_URL", "http://localhost:7194")
NOT_FOUND_CODE = "00000000"
APP_NAME = "HelloTime Pro -- pywebview"
APP_ICON = HERE.parent.parent / "spec" / "desktop" / "icon.png"

INJECT = {
    name: (HERE / "inject" / f"{name}.js").read_text("utf-8")
    for name in ("probe", "fetch-capsule", "render-card", "export-button", "check-entry")
}
HTML_TO_IMAGE_JS = (HERE / "third_party" / "html-to-image.js").read_text("utf-8")
BRIDGE_JS = (HERE / "shell-bridge.js").read_text("utf-8")

main_window: webview.Window | None = None


# ---- 壳窗口页面：本地小 HTTP 服务 --------------------------------------
class ShellPageHandler(SimpleHTTPRequestHandler):
    """供给 spec/desktop/windows；HTML 在 </head> 前插入桥脚本（先于页面脚本定义 shellBridge）。"""

    def do_GET(self) -> None:  # noqa: N802
        path = self.path.split("?", 1)[0]
        if path == "/shell-bridge.js":
            self._send(BRIDGE_JS.encode(), "text/javascript; charset=utf-8")
        elif path.endswith(".html"):
            html = (WINDOWS / path.lstrip("/")).read_text("utf-8")
            html = html.replace("</head>", '<script src="shell-bridge.js"></script></head>', 1)
            self._send(html.encode(), "text/html; charset=utf-8")
        else:
            super().do_GET()

    def _send(self, body: bytes, mime: str) -> None:
        self.send_response(200)
        self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args: Any) -> None:
        pass


def start_shell_server() -> str:
    handler = partial(ShellPageHandler, directory=str(WINDOWS))
    server = ThreadingHTTPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return f"http://127.0.0.1:{server.server_address[1]}"


SHELL_BASE = start_shell_server()


# ---- 主窗口注入：evaluate_js + 回调 --------------------------------------
def run_in_page(snippet: str, args: dict[str, Any], timeout: float = 15.0) -> Any:
    """在主窗口页面里执行一个注入片段（函数表达式），等待其结果；页面脚本抛错时抛 RuntimeError。"""
    if main_window is None:
        raise RuntimeError("主窗口已关闭")
    # 包成永远 resolve 的信封，避免回调里分不清结果与错误
    script = (
        f"Promise.resolve(({snippet})({json.dumps(args)}))"
        ".then((v) => ({ ok: true, value: v }), (e) => ({ ok: false, error: String((e && e.message) || e) }))"
    )
    done = threading.Event()
    box: dict[str, Any] = {}

    def on_result(result: Any) -> None:
        box["result"] = json.loads(result) if isinstance(result, str) else result
        done.set()

    main_window.evaluate_js(script, callback=on_result)
    if not done.wait(timeout):
        raise TimeoutError("timeout")
    result = box["result"] or {}
    if not result.get("ok"):
        raise RuntimeError(result.get("error") or "页面脚本出错")
    return result.get("value")


def probe() -> dict[str, Any] | None:
    try:
        return run_in_page(INJECT["probe"], {}, timeout=2)
    except Exception:
        return None  # 页面正在加载


def navigate_to_capsule(code: str) -> str:
    """把主窗口带到 /capsules/<code>，等页面给出结论：ok / notfound / timeout。"""
    target = f"/capsules/{code}"
    first = probe()
    if not first or first.get("detailCode") != code:
        origin = first["origin"] if first else RENDERER_URL
        # 整页加载：不依赖各前端路由的内部实现；登录态由前端用自己的 refresh token 恢复。
        main_window.load_url(origin + target)
        time.sleep(0.3)
    deadline = time.monotonic() + 20
    while time.monotonic() < deadline:
        p = probe()
        if p and p.get("detailCode") == code:
            return "ok"
        if p and p.get("notFound") and p.get("path") == target:
            return "notfound"
        time.sleep(0.3)
    return "timeout"


def read_clipboard() -> str:
    """pywebview 没有剪贴板 API：macOS 用 pyobjc 的 NSPasteboard（pywebview 在 macOS 上本就依赖 pyobjc），其他平台走系统命令。"""
    try:
        if sys.platform == "darwin":
            from AppKit import NSPasteboard, NSPasteboardTypeString

            return NSPasteboard.generalPasteboard().stringForType_(NSPasteboardTypeString) or ""
        import subprocess

        cmd = (
            ["powershell", "-NoProfile", "-Command", "Get-Clipboard"]
            if sys.platform == "win32"
            else ["sh", "-c", "wl-paste -n 2>/dev/null || xclip -selection clipboard -o"]
        )
        return subprocess.run(cmd, capture_output=True, text=True, timeout=3).stdout
    except Exception:
        return ""


def about_info() -> dict[str, Any]:
    engine = {"darwin": "WKWebView", "win32": "WebView2"}.get(sys.platform, "WebKitGTK / Qt WebEngine")
    try:
        frontend_version = json.loads((FRONTEND_DIR / "package.json").read_text("utf-8")).get("version", "?")
    except OSError:
        frontend_version = "?"
    current = main_window.get_current_url() if main_window else None
    rows = [
        ("桌面壳", f"pywebview {version('pywebview')}"),
        ("渲染引擎", f"系统 WebView · {engine}"),
        ("壳语言", f"Python {platform.python_version()}"),
        ("桥接方式", "js_api（window.pywebview.api.<方法>）；主窗口注入用 evaluate_js + 回调等 Promise"),
        ("内嵌前端", f"frontends/solid（{frontend_version}）"),
        ("当前地址", current or "—"),
        ("平台", f"{sys.platform} {platform.machine()}"),
    ]
    return {"title": "关于本壳 · pywebview", "rows": [{"label": k, "value": v} for k, v in rows]}


# ---- js_api：只挂在壳窗口上 -------------------------------------------
class ShellApi:
    """挂给导出对话框 / 关于本壳窗口的 js_api。属性一律加下划线，pywebview 只暴露公开方法。"""

    def __init__(self) -> None:
        self._window: webview.Window | None = None

    def prefill(self) -> dict[str, Any]:
        p = probe() or {}
        return {
            "pageCode": p.get("detailCode") or p.get("receiptCode"),
            "clipboardText": read_clipboard(),
            "draft": bool(p.get("draft")),
        }

    def prepare(self, code: str, fmt: str) -> dict[str, Any]:
        nav = navigate_to_capsule(code)
        if nav != "ok":
            return {"status": nav}
        try:
            if fmt == "png":
                if not run_in_page("() => !!window.htmlToImage", {}, timeout=5):
                    main_window.evaluate_js(HTML_TO_IMAGE_JS + ";true")
                return {"status": "ok", "dataUrl": run_in_page(INJECT["render-card"], {"code": code}, timeout=30)}
            res = run_in_page(INJECT["fetch-capsule"], {"code": code})
            body = res.get("body") or {}
            if res.get("status") == 404:
                return {"status": "notfound"}
            if res.get("status") == 200 and body.get("success"):
                return {"status": "ok", "capsule": body.get("data")}
            return {"status": "error", "message": body.get("message") or f"HTTP {res.get('status')}"}
        except Exception as e:  # noqa: BLE001
            return {"status": "error", "message": str(e)}

    def save(self, file: dict[str, str]) -> dict[str, Any]:
        name = file["fileName"]
        data = base64.b64decode(file["content"]) if file["encoding"] == "base64" else file["content"].encode()
        out = os.environ.get("HELLO_SELFTEST_OUT")
        if out:
            path = Path(out) / name
        else:
            ext = name.rsplit(".", 1)[-1]
            chosen = self._window.create_file_dialog(
                webview.FileDialog.SAVE,
                directory=str(Path.home() / "Downloads"),
                save_filename=name,
                file_types=(f"{ext.upper()} (*.{ext})",),
            )
            if not chosen:
                return {"ok": False, "canceled": True}
            path = Path(chosen if isinstance(chosen, str) else chosen[0])
        try:
            path.write_bytes(data)
            return {"ok": True, "path": str(path)}
        except OSError as e:
            return {"ok": False, "error": str(e)}

    def about_info(self) -> dict[str, Any]:
        return about_info()

    def close(self) -> None:
        if self._window:
            threading.Thread(target=self._window.destroy, daemon=True).start()

    def selftest_entry(self) -> dict[str, Any]:
        before = page_entry_clicks
        result = run_in_page(INJECT["check-entry"], {}, timeout=5)
        deadline = time.monotonic() + 2
        while page_entry_clicks == before and time.monotonic() < deadline:
            time.sleep(0.1)
        return {**result, "clicked": page_entry_clicks > before}

    def selftest_done(self, report: dict[str, Any]) -> None:
        steps = {s["step"]: s for s in report.get("steps", [])}
        ok = (
            "error" not in report
            and all(steps.get(f"export-{f}", {}).get("status") == "saved" for f in ("json", "md", "png"))
            and steps.get("prefill-after", {}).get("pageCode") == report.get("code")
            and all(steps.get("entry", {}).get(k) for k in ("present", "sameClass", "clicked"))
            and steps.get("export-missing", {}).get("status") == "notfound"
        )
        report["about"] = about_info()
        report["ok"] = ok
        out = Path(os.environ["HELLO_SELFTEST_OUT"]) / "report.json"
        out.write_text(json.dumps(report, ensure_ascii=False, indent=2), "utf-8")
        print(f"[selftest] {'PASS' if ok else 'FAIL'} → {out}", flush=True)
        threading.Timer(0.2, os._exit, args=(0 if ok else 1,)).start()


# ---- 主窗口通道（契约 5.1）与页面内入口（契约 3.4） ----------------------------
page_entry_clicks = 0


class MainApi:
    """挂给主窗口的 js_api：只有一个无参方法，供页面内「导出胶囊」按钮调用。"""

    def open_export(self) -> None:
        global page_entry_clicks
        page_entry_clicks += 1
        open_export()


def install_page_entry() -> None:
    """每次主窗口加载完成：定义通道函数 + 安装「导出胶囊」按钮（SPA 路由切换由脚本里的 MutationObserver 接管）。"""
    script = (
        "window.__helloShellOpenExport = () => window.pywebview && window.pywebview.api.open_export();"
        f"({INJECT['export-button']})();"
    )
    try:
        main_window.evaluate_js(script)
    except Exception:  # noqa: BLE001
        pass


# ---- 壳自有窗口与菜单 ---------------------------------------------------
shell_windows: dict[str, webview.Window] = {}


def open_shell_window(name: str, title: str, size: tuple[int, int], query: str = "") -> None:
    existing = shell_windows.get(name)
    if existing is not None:
        existing.show()
        return
    api = ShellApi()
    url = f"{SHELL_BASE}/{name}.html" + (f"?{query}" if query else "")
    win = webview.create_window(title, url, js_api=api, width=size[0], height=size[1], resizable=False, text_select=True)
    api._window = win
    shell_windows[name] = win
    win.events.closed += lambda: shell_windows.pop(name, None)


def open_export(query: str = "") -> None:
    open_shell_window("export", "导出胶囊", (440, 360), query)


def open_about() -> None:
    open_shell_window("about", "关于本壳", (480, 380))


def build_menu() -> list[Menu]:
    about = MenuAction("关于本壳", open_about)
    capsule = Menu("胶囊", [MenuAction("导出胶囊…", open_export)])
    if sys.platform == "darwin":
        # 标题为 "__app__" 的菜单项会并入 macOS 应用菜单（pywebview 约定）；编辑菜单 pywebview 默认就带
        return [Menu("__app__", [about]), capsule]
    return [capsule, Menu("帮助", [about])]


def set_app_name() -> None:
    """契约 3.6：macOS 菜单栏的应用名取自 bundle 的 CFBundleName；未打包时那是「Python」。
    在 GUI 启动前改写主 bundle 的 infoDictionary，菜单栏就会显示我们的名字（进程名仍是 python）。"""
    if sys.platform != "darwin":
        return
    try:
        from Foundation import NSBundle

        info = NSBundle.mainBundle().infoDictionary()
        info["CFBundleName"] = APP_NAME
        info["CFBundleDisplayName"] = APP_NAME
    except Exception:  # noqa: BLE001
        pass


def selftest(code: str) -> None:
    """自测模式（./test 使用）：主页面可探测后，自动打开导出窗口跑完整链路。"""
    deadline = time.monotonic() + 90
    while probe() is None:
        if time.monotonic() > deadline:
            print("[selftest] 主页面 90s 内不可探测", flush=True)
            os._exit(1)
        time.sleep(0.5)
    open_export(f"auto={code}&missing={NOT_FOUND_CODE}")
    time.sleep(120)
    print("[selftest] 总超时", flush=True)
    os._exit(1)


def main() -> None:
    global main_window
    main_window = webview.create_window(
        APP_NAME,
        RENDERER_URL,
        width=1180,
        height=820,
        min_size=(380, 400),
        text_select=True,  # pywebview 默认禁止选中文字；被内嵌前端应保持浏览器里的行为
        js_api=MainApi(),  # 只有 open_export 一个方法（契约 5.1）
    )
    main_window.events.loaded += install_page_entry
    main_window.events.closed += lambda: os._exit(0)
    code = os.environ.get("HELLO_SELFTEST_CODE")
    # private_mode=False：pywebview 默认无痕，localStorage 不落盘，前端的登录态与皮肤设置每次启动都会丢
    set_app_name()
    webview.start(
        selftest if code else None,
        (code,) if code else None,
        menu=build_menu(),
        private_mode=False,
        icon=str(APP_ICON),  # 文档说只支持 GTK/QT，但 macOS（cocoa）实现里同样会设 NSApp 的应用图标
    )


if __name__ == "__main__":
    main()
