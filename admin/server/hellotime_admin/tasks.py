"""耗时操作的后台任务（数据库 init / reset / seed、全部重启）。

- 任务只存在内存里，进程重启即丢失。
- 同一分组（database / services）同时只能有一个任务在跑，否则 409 CONFLICT。
- 任务线程里 print 的内容逐行进入任务日志并推送 task.progress（按线程路由 stdout）。
"""

from __future__ import annotations

import contextvars
import io
import sys
import threading
import traceback
import uuid
from typing import Any, Callable, Optional

from hellocore import admindb
from hellocore.admindb import now_iso

from .envelope import ApiError
from .events import bus

_tasks: dict[str, dict] = {}
_lock = threading.Lock()
_MAX_KEEP = 50


class _ThreadRoutedStdout(io.TextIOBase):
    """把登记过的线程的 stdout 写入各自的任务日志，其余线程照常输出。"""

    def __init__(self, original):
        self._original = original
        self._writers: dict[int, Callable[[str], None]] = {}
        self._buffers: dict[int, str] = {}

    def register(self, writer: Callable[[str], None]) -> None:
        self._writers[threading.get_ident()] = writer

    def unregister(self) -> None:
        tid = threading.get_ident()
        rest = self._buffers.pop(tid, "")
        writer = self._writers.pop(tid, None)
        if writer and rest.strip():
            writer(rest)

    def write(self, s: str) -> int:
        tid = threading.get_ident()
        writer = self._writers.get(tid)
        if writer is None:
            return self._original.write(s)
        buf = self._buffers.get(tid, "") + s
        *lines, rest = buf.split("\n")
        self._buffers[tid] = rest
        for line in lines:
            writer(line)
        return len(s)

    def flush(self) -> None:
        self._original.flush()

    def isatty(self) -> bool:
        return self._original.isatty()


_router: Optional[_ThreadRoutedStdout] = None


def _install_router() -> _ThreadRoutedStdout:
    global _router
    if _router is None:
        _router = _ThreadRoutedStdout(sys.stdout)
        sys.stdout = _router
    return _router


def public(task: dict) -> dict:
    return {k: v for k, v in task.items() if not k.startswith("_")}


def get(task_id: str) -> Optional[dict]:
    with _lock:
        t = _tasks.get(task_id)
        return public(t) if t else None


def recent(limit: int = 20) -> list[dict]:
    with _lock:
        items = sorted(_tasks.values(), key=lambda t: t["startedAt"], reverse=True)[:limit]
        return [public(t) for t in items]


def start(kind: str, group: str, fn: Callable[[Callable[[str], None]], Any], *,
          audit_action: str, audit_params: Any = None, target_label: str | None = None) -> dict:
    """启动任务。fn(log) 返回结果对象；抛异常即失败。"""
    with _lock:
        for t in _tasks.values():
            if t["group"] == group and t["status"] == "running":
                raise ApiError("CONFLICT", f"已有{t['label']}任务在执行（{t['id']}）")
        task = {
            "id": str(uuid.uuid4()),
            "kind": kind,
            "group": group,
            "label": target_label or kind,
            "status": "running",
            "startedAt": now_iso(),
            "finishedAt": None,
            "log": [],
            "result": None,
            "error": None,
        }
        _tasks[task["id"]] = task
        if len(_tasks) > _MAX_KEEP:
            for old in sorted(_tasks.values(), key=lambda t: t["startedAt"])[: len(_tasks) - _MAX_KEEP]:
                if old["status"] != "running":
                    _tasks.pop(old["id"], None)

    router = _install_router()

    def log(line: str) -> None:
        line = line.rstrip()
        if not line:
            return
        with _lock:
            task["log"].append(line)
        bus.publish("task.progress", {"id": task["id"], "kind": kind, "line": line})

    def run() -> None:
        router.register(log)
        ok = True
        try:
            result = fn(log)
            with _lock:
                task["status"], task["result"] = "succeeded", result
        except Exception as e:  # noqa: BLE001 - 任务失败要把原因带回给界面
            ok = False
            msg = str(e) or e.__class__.__name__
            log("✗ " + msg)
            if not isinstance(e, (ValueError, OSError)):
                for line in traceback.format_exc().splitlines()[-6:]:
                    log(line)
            with _lock:
                task["status"], task["error"] = "failed", msg
        finally:
            router.unregister()
            with _lock:
                task["finishedAt"] = now_iso()
            admindb.record_audit(audit_action, target_type="task", target_id=task["id"],
                                 target_label=target_label, params=audit_params, ok=ok,
                                 message=task["error"] or "完成")
            bus.publish("task.done", {"id": task["id"], "kind": kind, "status": task["status"],
                                      "error": task["error"]})

    ctx = contextvars.copy_context()
    threading.Thread(target=ctx.run, args=(run,), name=f"task-{kind}", daemon=True).start()
    return public(task)
