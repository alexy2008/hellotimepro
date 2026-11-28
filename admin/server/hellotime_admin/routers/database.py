"""业务库：状态、连接测试与维护任务（复用 spec/db/db_maintenance.py）。"""

from __future__ import annotations

from dataclasses import replace

from fastapi import APIRouter, Depends

from hellocore.state import State

from .. import auth, bizdb, tasks
from ..envelope import ApiError, ok
from ..schemas import ConnectionTest, ConnectionTestResult, DatabaseStatus, Envelope, ResetRequest, SeedRequest, Task

router = APIRouter(tags=["数据库"], dependencies=[Depends(auth.require_admin)])


@router.get("/database", response_model=Envelope[DatabaseStatus])
def status():
    return ok(bizdb.database_status())


@router.post("/database/test-connection", response_model=Envelope[ConnectionTestResult])
def test_connection(body: ConnectionTest):
    state = State.load()
    cfg = state.db_config
    patch = {k: v for k, v in {
        "pg_host": body.pgHost, "pg_port": body.pgPort, "pg_db": body.pgDb, "pg_user": body.pgUser,
        "pg_pass": body.pgPass or None, "sqlite_path": body.sqlitePath,
    }.items() if v is not None}
    target = bizdb.target_for_config(body.driver or state.db_driver, replace(cfg, **patch))
    return ok(bizdb.test_connection(target))


def _maintenance(kind: str, label: str, steps, params=None):
    target = bizdb.resolve()

    def run(log):
        import db_maintenance  # spec/db，按路径导入

        log(f"目标：{target.driver} {target.safe_url}")
        bizdb.dispose_all()  # 先放掉连接池，SQLite reset 会删文件
        try:
            steps(db_maintenance, target)
        finally:
            bizdb.dispose_all()
        st = bizdb.database_status(target)
        return {"tables": st["tables"], "schemaPresent": st["schemaPresent"]}

    return tasks.start(kind, "database", run, audit_action=f"database.{kind.split('.')[-1]}",
                       audit_params={"driver": target.driver, "name": target.name, **(params or {})},
                       target_label=label)


@router.post("/database/init", response_model=Envelope[Task], status_code=202)
def init():
    return ok(_maintenance("database.init", "初始化数据库",
                           lambda m, t: m.init_schema(t.driver, t.url)), "已开始初始化")


@router.post("/database/reset", response_model=Envelope[Task], status_code=202)
def reset(body: ResetRequest):
    target = bizdb.resolve()
    if body.confirm != target.name:
        raise ApiError("VALIDATION_ERROR", f"确认名不匹配：请输入库名 {target.name}",
                       [{"field": "confirm", "message": f"应为 {target.name}"}])

    def steps(m, t):
        m.reset_schema(t.driver, t.url, yes=True)
        if body.seed:
            m.seed_demo(t.driver, t.url, force=False)

    return ok(_maintenance("database.reset", "重置数据库", steps, {"seed": body.seed}), "已开始重置")


@router.post("/database/seed", response_model=Envelope[Task], status_code=202)
def seed(body: SeedRequest):
    return ok(_maintenance("database.seed", "导入演示数据",
                           lambda m, t: m.seed_demo(t.driver, t.url, force=body.force), {"force": body.force}),
              "已开始导入演示数据")
