"""配置：业务库连接与 LLM（读写 .hello-state.json，与 hello-ui 共享）。"""

from __future__ import annotations

import json
import logging
import os
import time
import uuid
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

from fastapi import APIRouter, Depends

from hellocore import admindb, ops
from hellocore.registry import all_stacks
from hellocore.state import State

from .. import auth
from ..envelope import ApiError, ok
from ..schemas import Config, ConfigSaveResult, DatabaseConfigPut, Envelope, LlmConfigPut, LlmTestResult

router = APIRouter(tags=["配置"], dependencies=[Depends(auth.require_admin)])
logger = logging.getLogger("hellotime_admin.llm")
SESSION_ID = os.environ.get("LLM_SESSION_ID") or str(uuid.uuid4())


def current_config() -> dict:
    st = State.load()
    db, llm = st.db_config, st.llm_config
    return {
        "database": {"driver": st.db_driver, "pgHost": db.pg_host, "pgPort": db.pg_port, "pgDb": db.pg_db,
                     "pgUser": db.pg_user, "pgPassConfigured": bool(db.pg_pass), "sqlitePath": db.sqlite_path},
        "llm": {"enabled": llm.enabled, "provider": llm.provider, "baseUrl": llm.base_url, "model": llm.model,
                "timeoutMs": llm.timeout_ms, "userAgent": llm.user_agent, "apiKeyConfigured": bool(llm.api_key)},
        "envOverrides": [k for k in ("DB_DRIVER", "DB_URL") if os.environ.get(k)],
    }


def _running_servers() -> list[str]:
    stacks = all_stacks()
    return sorted(n for n in State.load().processes if stacks.get(n, {}).get("kind") in ("backend", "fullstack"))


def _check(res: dict) -> None:
    if not res["ok"]:
        raise ApiError("VALIDATION_ERROR", res["msg"])


@router.get("/config", response_model=Envelope[Config])
def get_config():
    return ok(current_config())


@router.put("/config/database", response_model=Envelope[ConfigSaveResult])
def put_database(body: DatabaseConfigPut):
    if body.driver:
        _check(ops.op_set_db_driver(body.driver))
    payload = {"pg_host": body.pgHost, "pg_port": body.pgPort, "pg_db": body.pgDb, "pg_user": body.pgUser,
               "pg_pass": body.pgPass, "clear_pg_pass": body.clearPgPass, "sqlite_path": body.sqlitePath}
    payload = {k: v for k, v in payload.items() if v is not None and v is not False}
    if payload:
        _check(ops.op_set_db_config(payload))
    from .. import bizdb
    bizdb.dispose_all()
    restart = _running_servers()
    return ok({"config": current_config(), "message": "数据库配置已保存", "restartRequired": restart},
              "已保存；运行中的后端 / 全栈重启后生效" if restart else "已保存")


@router.put("/config/llm", response_model=Envelope[ConfigSaveResult])
def put_llm(body: LlmConfigPut):
    payload = {"enabled": body.enabled, "provider": body.provider, "base_url": body.baseUrl, "model": body.model,
               "api_key": body.apiKey, "clear_api_key": body.clearApiKey, "timeout_ms": body.timeoutMs,
               "user_agent": body.userAgent}
    payload = {k: v for k, v in payload.items() if v is not None and not (k == "clear_api_key" and v is False)}
    _check(ops.op_set_llm_config(payload))
    restart = _running_servers()
    return ok({"config": current_config(), "message": "大模型配置已保存", "restartRequired": restart},
              "已保存；运行中的后端 / 全栈重启后生效" if restart else "已保存")


@router.post("/config/llm/test", response_model=Envelope[LlmTestResult])
def test_llm():
    """用当前保存的配置真实调用一次模型（Chat Completions，max_tokens=1）。"""
    llm = State.load().llm_config
    url = llm.base_url.rstrip("/") + "/chat/completions"
    payload = json.dumps({"model": llm.model, "messages": [{"role": "user", "content": "ping"}],
                          "max_tokens": 1}).encode()
    headers = {"Authorization": f"Bearer {llm.api_key}", "Content-Type": "application/json",
               "Accept": "application/json", "User-Agent": llm.user_agent, "x-opencode-session": SESSION_ID}
    logger.info("LLM request  model=%s url=%s", llm.model, url)
    t0 = time.monotonic()
    result = {"ok": False, "model": llm.model, "url": url, "status": None, "latencyMs": 0, "tokens": None,
              "reply": None, "error": None}
    try:
        with urlopen(Request(url, data=payload, headers=headers, method="POST"), timeout=llm.timeout_ms / 1000) as r:
            body = json.loads(r.read().decode("utf-8"))
            result["status"] = r.status
        elapsed = int((time.monotonic() - t0) * 1000)
        usage = body.get("usage") or {}
        tokens = usage.get("total_tokens")
        choice = (body.get("choices") or [{}])[0]
        result.update(ok=True, latencyMs=elapsed, tokens=tokens,
                      reply=((choice.get("message") or {}).get("content") or "")[:200])
        logger.info("LLM response model=%s elapsed_ms=%d tokens=%s", llm.model, elapsed, tokens or "n/a")
    except HTTPError as e:
        elapsed = int((time.monotonic() - t0) * 1000)
        detail = e.read().decode("utf-8", errors="replace").strip()[:300] or str(e)
        result.update(status=e.code, latencyMs=elapsed, error=f"HTTP {e.code}: {detail}")
        logger.warning("LLM error    model=%s elapsed_ms=%d status=%d", llm.model, elapsed, e.code)
    except (URLError, TimeoutError, OSError, ValueError) as e:
        elapsed = int((time.monotonic() - t0) * 1000)
        result.update(latencyMs=elapsed, error=str(getattr(e, "reason", e)))
        logger.warning("LLM error    model=%s elapsed_ms=%d error=%s", llm.model, elapsed, result["error"])
    admindb.record_audit("config.llm_test", target_type="config", target_label=llm.model, ok=result["ok"],
                         params={"url": url, "status": result["status"]},
                         message="连通" if result["ok"] else result["error"])
    return ok(result, "模型连通" if result["ok"] else "模型不可用")
