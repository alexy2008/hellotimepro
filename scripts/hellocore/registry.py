"""路径、实现登记表与端口。"""

from __future__ import annotations

import os
from pathlib import Path

# --------------------------------------------------------------
# 路径
# --------------------------------------------------------------
SCRIPTS_DIR = Path(__file__).resolve().parent.parent
REPO = SCRIPTS_DIR.parent  # 代码所在仓库（静态资源、spec 从这里取）
# HELLO_ROOT：运行时根目录（实现目录、data/ 都相对它），默认即仓库根；测试用它把 hello 指向沙箱。
ROOT = Path(os.environ["HELLO_ROOT"]).resolve() if os.environ.get("HELLO_ROOT") else REPO
DATA_DIR = ROOT / "data"
LOG_DIR = DATA_DIR / "logs"
STATE_FILE = DATA_DIR / ".hello-state.json"
STATE_LOCK = DATA_DIR / ".hello-state.lock"
WEB_UI_HTML = SCRIPTS_DIR / "hello-ui.html"

# --------------------------------------------------------------
# 端口登记（docs/02-design.md §4）
# --------------------------------------------------------------
BACKENDS = {
    "spring":   {"dir": "backends/spring-boot",   "port": 29000, "runtime": "jdk"},
    "fastapi":  {"dir": "backends/fastapi",       "port": 29010, "runtime": "python"},
    "gin":      {"dir": "backends/gin",           "port": 29020, "runtime": "go"},
    "elysia":   {"dir": "backends/elysia",        "port": 29030, "runtime": "bun"},
    "nest":     {"dir": "backends/nest",          "port": 29040, "runtime": "node"},
    "aspnet":   {"dir": "backends/aspnet",        "port": 29050, "runtime": "dotnet"},
    "vapor":    {"dir": "backends/vapor",         "port": 29060, "runtime": "swift"},
    "axum":     {"dir": "backends/axum",          "port": 29070, "runtime": "rust"},
    "drogon":   {"dir": "backends/drogon",        "port": 29080, "runtime": "cmake"},
    "ktor":     {"dir": "backends/ktor",          "port": 29090, "runtime": "jdk"},
}

FRONTENDS = {
    "vue":      {"dir": "frontends/vue3-ts",      "port": 7173,  "runtime": "node"},
    "react":    {"dir": "frontends/react-ts",     "port": 7174,  "runtime": "node"},
    "angular":  {"dir": "frontends/angular",      "port": 7175,  "runtime": "node"},
    "svelte":   {"dir": "frontends/svelte",       "port": 7176,  "runtime": "node"},
    "solid":    {"dir": "frontends/solid",        "port": 7180,  "runtime": "node"},
}

FULLSTACKS = {
    "next":     {"dir": "fullstacks/next",        "port": 7177,  "runtime": "node"},
    "nuxt":     {"dir": "fullstacks/nuxt",        "port": 7178,  "runtime": "node"},
    "spring-mvc": {"dir": "fullstacks/spring-mvc","port": 7179,  "runtime": "jdk"},
    "rails":    {"dir": "fullstacks/rails",       "port": 7181,  "runtime": "ruby"},
    "laravel":  {"dir": "fullstacks/laravel",     "port": 7182,  "runtime": "php"},
}

# 桌面 APP（M6）：Web 薄壳，dev 模式拉起被内嵌前端的 dev server，探端口即就绪；端口取 7190–7199。
# electron→angular、tauri→react-ts、wails→vue3-ts、pywebview→solid、deno-desktop→svelte。
# M5 的四个原生复刻端（swiftui / flutter / qt-pyside / winui3）已废弃并于 2026-11-28 删除；
# 原生端改做管理控制台客户端，见 admin/ 与 docs/06-admin-console.md。
DESKTOP = {
    "electron": {"dir": "desktop/electron",       "port": 7190,  "runtime": "node"},
    "tauri":    {"dir": "desktop/tauri",          "port": 7191,  "runtime": "rust"},
    # 7192 已被 react-native 占用。
    "wails":        {"dir": "desktop/wails",        "port": 7193, "runtime": "go"},
    "pywebview":    {"dir": "desktop/pywebview",    "port": 7194, "runtime": "python"},
    "deno-desktop": {"dir": "desktop/deno-desktop", "port": 7195, "runtime": "deno"},
}

# 移动客户端：纯 API 消费者，复用后端契约。
# react-native（Expo）dev 模式下 `./run` 拉起 Metro dev server（端口 7192），探端口即就绪；
# RN 无 Vite 代理，fetch 直连 :9080（EXPO_PUBLIC_API_BASE 可覆盖）。
# port=None 的纯原生端（ios / flutter-mobile / android / wechat）以 run 进程存活判就绪。
MOBILE = {
    "react-native":   {"dir": "mobile/react-native", "port": 7192, "runtime": "node"},
    # ios（SwiftUI 原生）：`./run` 编译+装+前台启动模拟器 app；URLSession 直连 :9080。
    "ios":            {"dir": "mobile/ios",          "port": None, "runtime": "xcode"},
    # flutter-mobile：工程在 mobile/flutter/app（2026-11-28 从 desktop/flutter 迁入），
    # ./run = flutter run -d iOS 模拟器，Dart http 直连 :9080。
    "flutter-mobile": {"dir": "mobile/flutter",      "port": None, "runtime": "flutter"},
    # android（Jetpack Compose 原生）：./run 起模拟器（独立会话防 stop 误杀）+ installDebug
    # + am start；OkHttp 经 10.0.2.2:9080 直连宿主反代（模拟器里 127.0.0.1 是模拟器自身）。
    "android":        {"dir": "mobile/android",      "port": None, "runtime": "kotlin"},
    # wechat（原生微信小程序）：./run 走微信开发者工具 CLI open --project，随后前台 keepalive；
    # 模拟器跑在宿主 macOS 上，wx.request 直连 127.0.0.1:9080；project.config.json 关 urlCheck。
    "wechat":         {"dir": "mobile/wechat-miniprogram", "port": None, "runtime": "miniprogram"},
}


def _env_port(var: str, default):
    raw = os.environ.get(var)
    if not raw:
        return default
    try:
        return int(raw)
    except ValueError:
        return default


# 端口覆盖（测试用，默认值不变）：HELLO_PROXY_PORT、HELLO_PORT_<NAME>（名字大写、- 换 _）。
for _table in (BACKENDS, FRONTENDS, FULLSTACKS, DESKTOP, MOBILE):
    for _name, _info in _table.items():
        _info["port"] = _env_port("HELLO_PORT_" + _name.upper().replace("-", "_"), _info["port"])

PROXY_PORT = _env_port("HELLO_PROXY_PORT", 9080)
WEBUI_PORT = 9090

ALIASES = {
    "spring-boot": "spring",
    "react-ts": "react",
    "vue3-ts": "vue",
    "svelte-ts": "svelte",
    "solid-ts": "solid",
    "wechat-miniprogram": "wechat",
    "miniprogram": "wechat",
    "weixin": "wechat",
    "deno": "deno-desktop",
}


def all_stacks() -> dict:
    """返回 name -> {dir, port, runtime, kind}。"""
    merged = {}
    for k, v in BACKENDS.items():
        merged[k] = {**v, "kind": "backend"}
    for k, v in FRONTENDS.items():
        merged[k] = {**v, "kind": "frontend"}
    for k, v in FULLSTACKS.items():
        merged[k] = {**v, "kind": "fullstack"}
    for k, v in DESKTOP.items():
        merged[k] = {**v, "kind": "desktop"}
    for k, v in MOBILE.items():
        merged[k] = {**v, "kind": "mobile"}
    return merged


def canonical_name(name: str) -> str:
    return ALIASES.get(name, name)
