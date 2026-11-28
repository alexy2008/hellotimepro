"""日志：审计、LLM 调用统计；任务与事件流。"""

from __future__ import annotations

from datetime import datetime
from typing import Literal, Optional

from fastapi import APIRouter, Depends, Query, Request
from fastapi.responses import StreamingResponse

from hellocore import admindb

from .. import auth, events, llm_stats, tasks
from ..envelope import ApiError, ok, page
from ..schemas import AuditEntry, Envelope, LlmCall, LlmStats, Page, Task

router = APIRouter(tags=["日志与事件"], dependencies=[Depends(auth.require_admin)])

ActorType = Literal["admin", "hello-ui", "cli", "system"]


def _iso_param(name: str, value: Optional[str]) -> Optional[str]:
    if value is None:
        return None
    try:
        dt = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        raise ApiError("VALIDATION_ERROR", f"{name} 需要 ISO 8601 时间", [{"field": name, "message": "需要 ISO 8601 时间"}])
    return admindb.now_iso(dt if dt.tzinfo else dt.astimezone())


@router.get("/audit-logs", response_model=Envelope[Page[AuditEntry]])
def audit_logs(actorType: Optional[ActorType] = None,
               action: Optional[str] = Query(None, max_length=60, description="精确匹配；以 .* 结尾按前缀匹配，如 capsule.*"),
               targetType: Optional[str] = Query(None, max_length=30), targetId: Optional[str] = Query(None, max_length=80),
               since: Optional[str] = None, until: Optional[str] = None,
               page_no: int = Query(1, ge=1, alias="page"), pageSize: int = Query(20, ge=1, le=100)):
    items, total = admindb.query_audit(actor_type=actorType, action=action, target_type=targetType,
                                       target_id=targetId, since=_iso_param("since", since),
                                       until=_iso_param("until", until), page=page_no, page_size=pageSize)
    return ok(page(items, page_no, pageSize, total))


@router.get("/llm/stats", response_model=Envelope[LlmStats])
def llm_stats_view(hours: int = Query(24, ge=1, le=720), service: Optional[str] = Query(None, max_length=40)):
    return ok(llm_stats.stats(hours, service))


@router.get("/llm/calls", response_model=Envelope[Page[LlmCall]])
def llm_calls(hours: int = Query(24, ge=1, le=720), service: Optional[str] = Query(None, max_length=40),
              kind: Optional[Literal["response", "error"]] = None,
              page_no: int = Query(1, ge=1, alias="page"), pageSize: int = Query(20, ge=1, le=100)):
    items, total = llm_stats.calls(hours, service, kind, page_no, pageSize)
    return ok(page(items, page_no, pageSize, total))


@router.get("/tasks", response_model=Envelope[list[Task]])
def list_tasks():
    return ok(tasks.recent())


@router.get("/tasks/{id}", response_model=Envelope[Task])
def get_task(id: str):
    t = tasks.get(id)
    if not t:
        raise ApiError("NOT_FOUND", "任务不存在（任务只保存在内存里，服务重启后丢失）")
    return ok(t)


@router.get("/events", response_class=StreamingResponse,
            responses={200: {"content": {"text/event-stream": {}},
                             "description": "SSE：ready / service.status / proxy.status / task.progress / "
                                            "task.done / audit.created，每 15 秒一次 keepalive 注释"}})
async def event_stream(request: Request):
    return StreamingResponse(events.stream(request), media_type="text/event-stream",
                             headers={"Cache-Control": "no-store", "X-Accel-Buffering": "no"})
