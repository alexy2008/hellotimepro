"""服务、代理与服务日志。"""

from __future__ import annotations

import asyncio
from datetime import datetime, timezone
from typing import Literal

from fastapi import APIRouter, Depends, Query, Request
from fastapi.responses import StreamingResponse

from hellocore import ops
from hellocore.registry import all_stacks, canonical_name

from .. import auth, tasks
from ..envelope import ApiError, ok
from ..events import sse
from ..schemas import (
    Envelope,
    Logs,
    Proxy,
    ProxyPut,
    ProxySwitchResult,
    Service,
    ServiceActionResult,
    ServiceBulkResult,
    ServiceDetail,
    Task,
)

router = APIRouter(tags=["服务"], dependencies=[Depends(auth.require_admin)])


def _iso(ts):
    return datetime.fromtimestamp(ts, timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z") if ts else None


def to_service(s: dict) -> dict:
    return {
        "name": s["name"], "kind": s["kind"], "port": s["port"], "runtime": s["runtime"], "dir": s["dir"],
        "implemented": s["implemented"], "manageable": s["port"] is not None,
        "status": s["status"], "running": s["running"], "portOpen": s["port_open"], "pid": s["pid"],
        "startedAt": _iso(s["started_at"]), "uptimeSeconds": s["uptime_s"], "cpuPercent": s["cpu_percent"],
        "memoryRssKb": s["memory_rss_kb"], "processCount": s["process_count"],
    }


def to_proxy(p: dict) -> dict:
    return {"target": p["target"], "targetPort": p["target_port"], "targetPortOpen": p["target_port_open"],
            "port": p["port"], "portOpen": p["port_open"], "pid": p["pid"], "pidAlive": p["pid_alive"], "ok": p["ok"]}


def _known(name: str) -> tuple[str, dict]:
    canon = canonical_name(name)
    info = all_stacks().get(canon)
    if not info:
        raise ApiError("NOT_FOUND", f"未知服务：{name}")
    return canon, info


@router.get("/services", response_model=Envelope[list[Service]])
def list_services():
    return ok([to_service(s) for s in ops.op_snapshot()["stacks"]])


@router.get("/services/{name}", response_model=Envelope[ServiceDetail])
def get_service(name: str):
    canon, _ = _known(name)
    snap = next(s for s in ops.op_snapshot()["stacks"] if s["name"] == canon)
    out = to_service(snap)
    health = None
    if snap["port_open"]:
        h = ops.op_health(canon)
        health = {"ok": h["ok"], "latencyMs": h.get("latency_ms"), "error": h.get("error"),
                  "data": h.get("health"),
                  "version": (h.get("health") or {}).get("version") if isinstance(h.get("health"), dict) else None}
    path = ops.log_path(canon)
    out.update({"health": health, "logFile": f"data/logs/{canon}.log",
                "logSizeBytes": path.stat().st_size if path.exists() else 0})
    return ok(out)


Action = Literal["start", "stop", "restart", "stop-external"]
_ACTIONS = {"start": ops.op_start, "stop": ops.op_stop, "restart": ops.op_restart, "stop-external": ops.op_stop_external}


@router.post("/services/restart-all", response_model=Envelope[Task], status_code=202)
def restart_all():
    def run(log):
        res = ops.op_restart_all()
        for r in res["results"]:
            log(f"{r['name']}: {r.get('msg')}")
        return res
    return ok(tasks.start("services.restart_all", "services", run, audit_action="task.services.restart_all",
                          target_label="全部重启"), "已开始全部重启")


@router.post("/services/stop-all", response_model=Envelope[ServiceBulkResult])
def stop_all():
    res = ops.op_stop_all()
    return ok({"message": res["msg"], "results": res["results"]}, res["msg"])


@router.post("/services/{name}/{action}", response_model=Envelope[ServiceActionResult])
def service_action(name: str, action: Action):
    canon, info = _known(name)
    if info["port"] is None:
        raise ApiError("CONFLICT", f"{canon} 是原生端（需在本机前台运行），控制台不提供启停")
    res = _ACTIONS[action](canon)
    if not res["ok"]:
        raise ApiError("NOT_FOUND" if res.get("code") == 2 else "CONFLICT", res["msg"])
    return ok({"name": canon, "message": res["msg"], "pid": res.get("pid"), "port": res.get("port"),
               "ready": res.get("ready"), "already": bool(res.get("already"))}, res["msg"])


@router.get("/services/{name}/logs", response_model=Envelope[Logs])
def get_logs(name: str, lines: int = Query(200, ge=10, le=2000)):
    canon, _ = _known(name)
    path = ops.log_path(canon)
    return ok({"name": canon, "lines": lines, "content": ops.op_logs(canon, lines),
               "sizeBytes": path.stat().st_size if path.exists() else 0})


@router.delete("/services/{name}/logs", response_model=Envelope[None])
def clear_logs(name: str):
    canon, _ = _known(name)
    res = ops.op_clear_log(canon)
    if not res["ok"]:
        raise ApiError("CONFLICT", res["msg"])
    return ok(None, res["msg"])


@router.get("/services/{name}/logs/stream", response_class=StreamingResponse,
            responses={200: {"content": {"text/event-stream": {}},
                             "description": "SSE：snapshot（最后 N 行）→ append（新增内容）/ truncate（被清空）"}})
async def stream_logs(name: str, request: Request, lines: int = Query(100, ge=10, le=2000)):
    canon, _ = _known(name)
    path = ops.log_path(canon)

    async def gen():
        offset = path.stat().st_size if path.exists() else 0
        yield sse("snapshot", {"name": canon, "content": ops.op_logs(canon, lines)})
        idle = 0.0
        while not await request.is_disconnected():
            await asyncio.sleep(0.5)
            idle += 0.5
            size = path.stat().st_size if path.exists() else 0
            if size < offset:
                offset = 0
                yield sse("truncate", {"name": canon})
            if size > offset:
                with path.open("rb") as f:
                    f.seek(offset)
                    chunk = f.read(min(size - offset, 256 * 1024))
                offset += len(chunk)
                idle = 0.0
                yield sse("append", {"name": canon, "text": chunk.decode("utf-8", errors="replace")})
            elif idle >= 15:
                idle = 0.0
                yield ": keepalive\n\n"

    return StreamingResponse(gen(), media_type="text/event-stream",
                             headers={"Cache-Control": "no-store", "X-Accel-Buffering": "no"})


@router.get("/proxy", response_model=Envelope[Proxy])
def get_proxy():
    return ok(to_proxy(ops.op_snapshot()["proxy"]))


@router.put("/proxy", response_model=Envelope[ProxySwitchResult])
def put_proxy(body: ProxyPut):
    res = ops.op_switch(body.target)
    if not res["ok"]:
        raise ApiError("NOT_FOUND" if res.get("code") == 2 else "CONFLICT", res["msg"])
    return ok({**to_proxy(ops.op_snapshot()["proxy"]), "message": res["msg"]}, res["msg"])

