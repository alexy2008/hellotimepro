"""统一事件流（SSE）：service.status / proxy.status / task.progress / task.done / audit.created。

- 事件可能来自任意线程（任务线程、审计回调、状态监视线程），经 call_soon_threadsafe 投递到事件循环。
- 服务状态变化由后台线程每 2 秒对比一次快照得出，只在有订阅者时才跑。
"""

from __future__ import annotations

import asyncio
import json
import threading
import time
from typing import AsyncIterator, Optional

from fastapi import Request

from hellocore import admindb, ops
from hellocore.admindb import now_iso

KEEPALIVE_SECONDS = 15
WATCH_INTERVAL = float(__import__("os").environ.get("ADMIN_WATCH_INTERVAL", "2"))


class EventBus:
    def __init__(self) -> None:
        self._subs: set[asyncio.Queue] = set()
        self._loop: Optional[asyncio.AbstractEventLoop] = None
        self._lock = threading.Lock()

    def attach_loop(self) -> None:
        self._loop = asyncio.get_running_loop()

    def subscribe(self) -> asyncio.Queue:
        q: asyncio.Queue = asyncio.Queue(maxsize=1000)
        with self._lock:
            self._subs.add(q)
        return q

    def unsubscribe(self, q: asyncio.Queue) -> None:
        with self._lock:
            self._subs.discard(q)

    @property
    def subscriber_count(self) -> int:
        return len(self._subs)

    def publish(self, type_: str, data: dict) -> None:
        loop = self._loop
        if loop is None or loop.is_closed():
            return
        evt = {"type": type_, "at": now_iso(), "data": data}
        try:
            loop.call_soon_threadsafe(self._fanout, evt)
        except RuntimeError:
            pass

    def _fanout(self, evt: dict) -> None:
        with self._lock:
            subs = list(self._subs)
        for q in subs:
            try:
                q.put_nowait(evt)
            except asyncio.QueueFull:
                pass  # 慢消费者丢事件，不拖累其他订阅者


bus = EventBus()
admindb.audit_listeners.append(lambda entry: bus.publish("audit.created", entry))


def sse(event: str, data) -> str:
    return f"event: {event}\ndata: {json.dumps(data, ensure_ascii=False)}\n\n"


async def stream(request: Request) -> AsyncIterator[str]:
    q = bus.subscribe()
    try:
        yield sse("ready", {"at": now_iso()})
        while True:
            if await request.is_disconnected():
                break
            try:
                evt = await asyncio.wait_for(q.get(), timeout=KEEPALIVE_SECONDS)
            except asyncio.TimeoutError:
                yield ": keepalive\n\n"
                continue
            yield sse(evt["type"], {"at": evt["at"], **evt["data"]})
    finally:
        bus.unsubscribe(q)


# --------------------------------------------------------------
# 服务状态监视
# --------------------------------------------------------------
_stop = threading.Event()
_thread: Optional[threading.Thread] = None


def _watch() -> None:
    prev: Optional[dict] = None
    prev_proxy: Optional[tuple] = None
    while not _stop.wait(WATCH_INTERVAL):
        if bus.subscriber_count == 0:
            prev, prev_proxy = None, None
            continue
        try:
            snap = ops.op_snapshot()
        except Exception:
            continue
        cur = {s["name"]: s["status"] for s in snap["stacks"]}
        proxy = (snap["proxy"]["target"], snap["proxy"]["ok"])
        if prev is not None:
            for name, status in cur.items():
                if prev.get(name) != status:
                    bus.publish("service.status", {"name": name, "from": prev.get(name), "to": status})
            if proxy != prev_proxy:
                bus.publish("proxy.status", {"target": proxy[0], "ok": proxy[1]})
        prev, prev_proxy = cur, proxy


def start_watcher() -> None:
    global _thread
    _stop.clear()
    _thread = threading.Thread(target=_watch, name="service-watcher", daemon=True)
    _thread.start()


def stop_watcher() -> None:
    _stop.set()
    if _thread:
        _thread.join(timeout=WATCH_INTERVAL + 1)
    time.sleep(0)
