"""hello-ui 老接口：自 scripts/hello 的标准库服务器 1:1 迁移。

路径、请求体解析（非法 JSON 当作 {}）、`n` 的钳制、返回结构 `{ok, data|result, msg}`、
未知路由 `404 {"ok": false, "msg": "not found"}` 都与迁移前一致，回归由
verification/scripts/verify-hello-manager.sh 把关。这些接口不需要登录（只监听本机），
操作照样记审计，来源为 hello-ui。
"""

from __future__ import annotations

import json
from typing import Any

from fastapi import APIRouter, Request
from fastapi.responses import HTMLResponse, JSONResponse, Response

from hellocore import admindb, ops
from hellocore.registry import REPO

router = APIRouter(include_in_schema=False)

NO_STORE = {"Cache-Control": "no-store"}


class LegacyJSON(JSONResponse):
    media_type = "application/json; charset=utf-8"

    def render(self, content: Any) -> bytes:
        return json.dumps(content, ensure_ascii=False).encode("utf-8")


def _json(payload: dict, status: int = 200) -> LegacyJSON:
    return LegacyJSON(payload, status_code=status, headers=NO_STORE)


def not_found() -> LegacyJSON:
    return _json({"ok": False, "msg": "not found"}, 404)


async def _body(request: Request) -> dict:
    raw = await request.body()
    if not raw:
        return {}
    try:
        data = json.loads(raw.decode("utf-8"))
    except Exception:
        return {}
    return data if isinstance(data, dict) else {}


def _as_hello_ui(fn, *args):
    token = admindb.current_actor.set(admindb.HELLO_UI_ACTOR)
    try:
        return fn(*args)
    finally:
        admindb.current_actor.reset(token)


# ---------------- 页面与静态资源 ----------------
@router.get("/")
@router.get("/index.html")
def index() -> HTMLResponse:
    return HTMLResponse(ops.load_web_html(), headers=NO_STORE)


@router.get("/spec/styles/{css}")
def spec_css(css: str) -> Response:
    if css not in ("tokens.css", "palette.css"):
        return not_found()
    path = REPO / "spec" / "styles" / css
    try:
        body = path.read_bytes()
    except Exception:
        return not_found()
    return Response(body, media_type="text/css; charset=utf-8", headers=NO_STORE)


# ---------------- 读 ----------------
@router.get("/api/snapshot")
def snapshot():
    return _json({"ok": True, "data": ops.op_snapshot()})


@router.get("/api/health/{name:path}")
def health(name: str):
    return _json({"ok": True, "data": ops.op_health(name)})


@router.get("/api/logs/{name:path}")
def logs(name: str, request: Request):
    n = 200
    try:
        n = max(10, min(2000, int(request.query_params.get("n", "200"))))
    except ValueError:
        pass
    return _json({"ok": True, "data": {"name": name, "n": n, "content": ops.op_logs(name, n)}})


# ---------------- 写 ----------------
@router.post("/api/start/{name:path}")
def start(name: str):
    return _json({"ok": True, "result": _as_hello_ui(ops.op_start, name)})


@router.post("/api/stop/{name:path}")
def stop(name: str):
    return _json({"ok": True, "result": _as_hello_ui(ops.op_stop, name)})


@router.post("/api/stop-external/{name:path}")
def stop_external(name: str):
    return _json({"ok": True, "result": _as_hello_ui(ops.op_stop_external, name)})


@router.post("/api/restart/{name:path}")
def restart(name: str):
    return _json({"ok": True, "result": _as_hello_ui(ops.op_restart, name)})


@router.post("/api/clear-log/{name:path}")
def clear_log(name: str):
    return _json({"ok": True, "result": _as_hello_ui(ops.op_clear_log, name)})


@router.post("/api/switch")
async def switch(request: Request):
    target = str((await _body(request)).get("backend", "")).strip()
    return _json({"ok": True, "result": await _threaded(ops.op_switch, target)})


@router.post("/api/db-driver")
async def db_driver(request: Request):
    drv = str((await _body(request)).get("driver", "")).strip()
    return _json({"ok": True, "result": await _threaded(ops.op_set_db_driver, drv)})


@router.post("/api/db-config")
async def db_config(request: Request):
    body = await _body(request)
    return _json({"ok": True, "result": await _threaded(ops.op_set_db_config, body)})


@router.post("/api/llm-config")
async def llm_config(request: Request):
    body = await _body(request)
    return _json({"ok": True, "result": await _threaded(ops.op_set_llm_config, body)})


@router.post("/api/restart-all")
def restart_all():
    return _json({"ok": True, "result": _as_hello_ui(ops.op_restart_all)})


@router.post("/api/stop-all")
def stop_all():
    return _json({"ok": True, "result": _as_hello_ui(ops.op_stop_all)})


async def _threaded(fn, *args):
    """需要读请求体的路由是 async 的，阻塞操作放线程池跑。"""
    from starlette.concurrency import run_in_threadpool
    return await run_in_threadpool(_as_hello_ui, fn, *args)
