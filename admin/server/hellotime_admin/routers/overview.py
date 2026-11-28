"""总览与统计。"""

from __future__ import annotations

from fastapi import APIRouter, Depends, Query

from hellocore import admindb, ops

from .. import auth, bizdb, llm_stats
from ..envelope import ApiError, ok
from ..schemas import CapsuleListItem, Envelope, Overview, Trends, UpcomingOpenings

router = APIRouter(tags=["总览"], dependencies=[Depends(auth.require_admin)])


@router.get("/overview", response_model=Envelope[Overview])
def overview():
    snap = ops.op_snapshot()
    stacks = snap["stacks"]
    target = bizdb.resolve()
    status = bizdb.database_status(target)
    business, business_error = None, None
    if status["reachable"] and status["schemaPresent"]:
        try:
            with bizdb.session() as db:
                business = bizdb.business_overview(db)
        except ApiError as e:
            business_error = e.message
    else:
        business_error = status["error"] or "业务库尚未初始化"
    try:
        admindb.connect().close()
        admin_db = {"ok": True, "path": str(admindb.db_path())}
    except Exception as e:  # pragma: no cover
        admin_db = {"ok": False, "path": str(admindb.db_path()), "error": str(e)}
    return ok({
        "generatedAt": admindb.now_iso(),
        "timezone": bizdb.tz_label(),
        "system": {
            "services": {
                "total": len(stacks),
                "implemented": sum(1 for s in stacks if s["implemented"]),
                "running": sum(1 for s in stacks if s["running"]),
                "ready": sum(1 for s in stacks if s["status"] == "ready"),
                "external": sum(1 for s in stacks if s["status"] == "external"),
            },
            "proxy": {"target": snap["proxy"]["target"], "ok": snap["proxy"]["ok"]},
            "database": {"driver": status["driver"], "name": status["name"], "reachable": status["reachable"],
                         "error": status["error"]},
            "adminDb": admin_db,
        },
        "business": business,
        "businessError": business_error,
        "llm24h": llm_stats.stats(24)["totals"],
    })


@router.get("/stats/trends", response_model=Envelope[Trends])
def trends(days: int = Query(30, ge=1, le=365)):
    with bizdb.session() as db:
        return ok({"timezone": bizdb.tz_label(), "days": bizdb.trends(db, days)})


@router.get("/stats/upcoming-openings", response_model=Envelope[UpcomingOpenings])
def upcoming(days: int = Query(30, ge=1, le=365)):
    with bizdb.session() as db:
        return ok({"timezone": bizdb.tz_label(), "days": bizdb.upcoming_openings(db, days)})


@router.get("/stats/top-capsules", response_model=Envelope[list[CapsuleListItem]])
def top_capsules(limit: int = Query(10, ge=1, le=50)):
    with bizdb.session() as db:
        return ok(bizdb.top_capsules(db, limit))
