"""LLM 调用统计：增量解析 data/logs/<service>.log 里的 `LLM request/response/error` 行。

依据 CLAUDE.md 的「LLM 调用日志规范」（统一前缀 + model= / elapsed_ms= / tokens= / status= / error=），
对业务后端零侵入。时间取行首的时间戳（带时区按时区，不带时区按本机时区）；
行首没有时间戳的，取本服务读到该行的时间。只保存在内存里（最多 20000 条）。
"""

from __future__ import annotations

import re
import threading
from collections import deque
from datetime import datetime, timedelta, timezone
from typing import Optional

from hellocore.registry import LOG_DIR

POLL_SECONDS = 2.0
MAX_RECORDS = 20000

_PREFIX = re.compile(r"LLM (request|response|error)\b")
_TS = re.compile(r"(\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:[.,]\d+)?(?:Z|[+-]\d{2}:?\d{2})?)")
_KV = re.compile(r"\b(model|url|elapsed_ms|tokens|status|attempt)=(\S+)")
_ERR = re.compile(r"\berror=(.+?)(?:\s+\(will retry\))?\s*$")

_records: deque = deque(maxlen=MAX_RECORDS)
_offsets: dict[str, int] = {}
_lock = threading.Lock()
_stop = threading.Event()
_thread: Optional[threading.Thread] = None


def _parse_ts(text: str) -> Optional[datetime]:
    m = _TS.search(text[:64])
    if not m:
        return None
    raw = m.group(1).replace(",", ".").replace(" ", "T")
    if raw.endswith("Z"):
        raw = raw[:-1] + "+00:00"
    elif re.search(r"[+-]\d{4}$", raw):
        raw = raw[:-2] + ":" + raw[-2:]
    try:
        dt = datetime.fromisoformat(raw)
    except ValueError:
        return None
    if dt.tzinfo is None:
        dt = dt.astimezone()  # 无时区按本机时区解释
    return dt.astimezone(timezone.utc)


def parse_line(service: str, line: str, seen_at: datetime) -> Optional[dict]:
    m = _PREFIX.search(line)
    if not m:
        return None
    rest = line[m.end():]
    kv = dict(_KV.findall(rest))
    err = _ERR.search(rest)

    def as_int(v):
        try:
            return int(v)
        except (TypeError, ValueError):
            return None

    at = _parse_ts(line) or seen_at
    return {
        "service": service,
        "kind": m.group(1),
        "at": at.isoformat(timespec="milliseconds").replace("+00:00", "Z"),
        "_at": at,
        "model": kv.get("model"),
        "url": kv.get("url"),
        "elapsedMs": as_int(kv.get("elapsed_ms")),
        "tokens": as_int(kv.get("tokens")),
        "status": as_int(kv.get("status")),
        "error": err.group(1).strip()[:300] if err else None,
    }


def scan_once() -> None:
    if not LOG_DIR.exists():
        return
    now = datetime.now(timezone.utc)
    for path in sorted(LOG_DIR.glob("*.log")):
        service = path.stem
        try:
            size = path.stat().st_size
        except OSError:
            continue
        offset = _offsets.get(service, 0)
        if size < offset:  # 日志被清空 / 轮转
            offset = 0
        if size == offset:
            _offsets[service] = offset
            continue
        try:
            with path.open("rb") as f:
                f.seek(offset)
                chunk = f.read(size - offset)
        except OSError:
            continue
        # 只消费到最后一个换行，半行留到下次
        cut = chunk.rfind(b"\n")
        if cut < 0:
            continue
        _offsets[service] = offset + cut + 1
        text = chunk[: cut + 1].decode("utf-8", errors="replace")
        parsed = [r for r in (parse_line(service, ln, now) for ln in text.splitlines()) if r]
        if parsed:
            with _lock:
                _records.extend(parsed)


def _loop() -> None:
    while True:
        try:
            scan_once()
        except Exception:
            pass
        if _stop.wait(POLL_SECONDS):
            break


def start() -> None:
    global _thread
    _stop.clear()
    _thread = threading.Thread(target=_loop, name="llm-log-tailer", daemon=True)
    _thread.start()


def stop() -> None:
    _stop.set()


def _window(hours: int, service: Optional[str]) -> list[dict]:
    since = datetime.now(timezone.utc) - timedelta(hours=hours)
    with _lock:
        return [r for r in _records
                if r["kind"] in ("response", "error") and r["_at"] >= since
                and (service is None or r["service"] == service)]


def _percentile(values: list[int], p: float) -> Optional[int]:
    if not values:
        return None
    values = sorted(values)
    k = max(0, min(len(values) - 1, int(round(p * (len(values) - 1)))))
    return values[k]


def _summary(rows: list[dict]) -> dict:
    ok = sum(1 for r in rows if r["kind"] == "response")
    elapsed = [r["elapsedMs"] for r in rows if r["elapsedMs"] is not None]
    return {
        "calls": len(rows),
        "ok": ok,
        "errors": len(rows) - ok,
        "successRate": round(ok / len(rows), 4) if rows else None,
        "p50Ms": _percentile(elapsed, 0.5),
        "p95Ms": _percentile(elapsed, 0.95),
        "tokens": sum(r["tokens"] or 0 for r in rows),
    }


def stats(hours: int = 24, service: Optional[str] = None) -> dict:
    rows = _window(hours, service)

    def group(key: str) -> list[dict]:
        buckets: dict[str, list] = {}
        for r in rows:
            buckets.setdefault(r[key] or "unknown", []).append(r)
        return sorted(({key: k, **_summary(v)} for k, v in buckets.items()), key=lambda x: -x["calls"])

    return {"hours": hours, "service": service, "totals": _summary(rows),
            "byService": group("service"), "byModel": group("model")}


def calls(hours: int, service: Optional[str], kind: Optional[str], page: int, page_size: int) -> tuple[list[dict], int]:
    rows = [r for r in _window(hours, service) if kind is None or r["kind"] == kind]
    rows.sort(key=lambda r: r["_at"], reverse=True)
    total = len(rows)
    chunk = rows[(page - 1) * page_size: page * page_size]
    return [{k: v for k, v in r.items() if not k.startswith("_")} for r in chunk], total
