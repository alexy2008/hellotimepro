"""登录态：不透明会话令牌（Authorization: Bearer <token>），12 小时滑动过期。"""

from __future__ import annotations

import threading
import time
from collections import defaultdict, deque

from fastapi import Request

from hellocore import admindb

from .envelope import ApiError

_FAIL_WINDOW = 60.0
_FAIL_LIMIT = 5
_failures: dict[str, deque] = defaultdict(deque)
_fail_lock = threading.Lock()


def _bearer(request: Request) -> str:
    header = request.headers.get("authorization", "")
    scheme, _, token = header.partition(" ")
    return token.strip() if scheme.lower() == "bearer" else ""


async def require_admin(request: Request) -> dict:
    """依赖：校验会话并把操作来源设为该管理员（async，确保 contextvar 在本请求的上下文里生效）。"""
    token = _bearer(request)
    admin = admindb.resolve_session(token) if token else None
    if not admin:
        raise ApiError("UNAUTHORIZED", "未登录或登录已过期")
    request.state.admin = admin
    request.state.token = token
    admindb.current_actor.set(admindb.Actor("admin", admin["email"], admin["id"]))
    return admin


def check_rate_limit(email: str) -> None:
    key = (email or "").strip().lower()
    now = time.monotonic()
    with _fail_lock:
        q = _failures[key]
        while q and now - q[0] > _FAIL_WINDOW:
            q.popleft()
        if len(q) >= _FAIL_LIMIT:
            raise ApiError("RATE_LIMITED", "登录失败次数过多，请 1 分钟后再试")


def note_failure(email: str) -> None:
    with _fail_lock:
        _failures[(email or "").strip().lower()].append(time.monotonic())


def clear_failures(email: str) -> None:
    with _fail_lock:
        _failures.pop((email or "").strip().lower(), None)
