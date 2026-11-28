"""核心操作（命令行、hello-ui 老接口、管理控制台共用）。

返回值保持 hello 一贯的 {ok, code, msg, ...} 结构；写操作统一记审计，
操作来源取自 `admindb.current_actor`（命令行默认 cli，Web 入口各自设置）。
"""

from __future__ import annotations

import functools
import json
import os
import signal
import subprocess
import sys
import time
from typing import Callable, Optional

from . import admindb
from .proc import (
    is_alive,
    process_table,
    resource_usage_for_pid,
    resource_usage_for_port,
    sweep_dead,
    tcp_probe,
    wait_for_port,
)
from .registry import (
    BACKENDS,
    LOG_DIR,
    PROXY_PORT,
    ROOT,
    WEB_UI_HTML,
    all_stacks,
    canonical_name,
)
from .state import LlmConfig, ProcessRecord, State, build_db_url, locked_state


# --------------------------------------------------------------
# 审计装饰器
# --------------------------------------------------------------
def audited(action: str, *, target_type: str | None = None, params: Callable | None = None):
    """包装返回 {ok, msg} 的操作：执行后记一条审计。第一个位置参数视为目标名。"""
    def deco(fn):
        @functools.wraps(fn)
        def wrapper(*args, **kwargs):
            res = fn(*args, **kwargs)
            target = canonical_name(str(args[0])) if (target_type and args) else None
            try:
                p = params(*args, **kwargs) if params else None
            except Exception:
                p = None
            admindb.record_audit(action, target_type=target_type, target_id=target, target_label=target,
                                 params=p, ok=bool(res.get("ok")), message=res.get("msg"))
            return res
        return wrapper
    return deco


def _mask(cfg: dict, secret_keys: tuple[str, ...]) -> dict:
    out = {}
    for k, v in (cfg or {}).items():
        out[k] = ("***" if v else "") if k in secret_keys else v
    return out


# --------------------------------------------------------------
# 启停
# --------------------------------------------------------------
def _start(name: str) -> dict:
    """启动一个实现，返回 {ok, code, msg, pid?, port?}。"""
    requested = name
    name = canonical_name(name)
    stacks = all_stacks()
    if name not in stacks:
        return {"ok": False, "code": 2, "msg": f"未知实现: {requested}"}
    info = stacks[name]
    state = sweep_dead()

    if name in state.processes:
        p = state.processes[name]
        # 纯原生端 port=None：以进程存活判就绪，不能用端口探测（否则恒为未就绪）
        ready = is_alive(p.pid) if p.port is None else tcp_probe(p.port)
        msg = f"已经在运行 pid={p.pid}"
        if not ready:
            msg += "（端口未就绪）" if p.port is not None else "（进程已退出）"
        return {"ok": True, "code": 0, "msg": msg,
                "pid": p.pid, "port": p.port, "already": True, "ready": ready}

    stack_dir = ROOT / info["dir"]
    if not stack_dir.exists():
        return {"ok": False, "code": 3,
                "msg": f"目录不存在: {info['dir']}（该栈还未实现）"}

    run_script = stack_dir / "run"
    if not run_script.exists():
        return {"ok": False, "code": 4,
                "msg": f"缺少启动脚本: {info['dir']}/run"}

    LOG_DIR.mkdir(parents=True, exist_ok=True)
    log_path = LOG_DIR / f"{name}.log"
    log_f = log_path.open("a", buffering=1)
    log_f.write(f"\n\n=== start at {time.strftime('%Y-%m-%d %H:%M:%S')} ===\n")

    try:
        llm = state.llm_config
        db_driver = os.environ.get("DB_DRIVER") or state.db_driver
        db_url = os.environ.get("DB_URL") or build_db_url(db_driver, state.db_config, name)
        proc = subprocess.Popen(
            ["./run"],
            cwd=stack_dir,
            stdout=log_f,
            stderr=subprocess.STDOUT,
            stdin=subprocess.DEVNULL,
            start_new_session=True,
            env={**os.environ,
                 "DB_DRIVER": db_driver,
                 "DB_URL": db_url,
                 "LLM_ENABLED": "true" if llm.enabled else "false",
                 "LLM_PROVIDER": llm.provider,
                 "LLM_BASE_URL": llm.base_url,
                 "LLM_API_KEY": llm.api_key,
                 "LLM_MODEL": llm.model,
                 "LLM_TIMEOUT_MS": str(llm.timeout_ms),
                 "LLM_USER_AGENT": llm.user_agent},
        )
    except Exception as e:
        return {"ok": False, "code": 5, "msg": f"启动失败: {e}"}
    finally:
        log_f.close()

    rec = ProcessRecord(
        name=name, pid=proc.pid, port=info["port"],
        started_at=time.time(), log=str(log_path),
    )
    with locked_state() as st:
        st.processes[name] = rec
    if info["port"] is None:
        # 纯原生目标（如 ios / android）：无 dev server 端口，跳过端口探测，以进程存活判就绪。
        time.sleep(1.0)
        ready = is_alive(proc.pid)
        if not ready:
            sweep_dead()
            return {"ok": False, "code": 8,
                    "msg": f"{name} 启动进程已退出；请查看日志",
                    "pid": proc.pid, "port": None, "ready": False}
        return {"ok": True, "code": 0,
                "msg": f"已启动 {name} pid={proc.pid}（原生窗口，首次需编译稍候）",
                "pid": proc.pid, "port": None, "ready": True}

    try:
        wait_seconds = float(os.environ.get("HELLO_START_WAIT_SECONDS", "15"))
    except ValueError:
        wait_seconds = 15.0
    ready = wait_for_port(info["port"], timeout=wait_seconds)
    if not ready and not is_alive(proc.pid):
        sweep_dead()
        return {"ok": False, "code": 8,
                "msg": f"{name} 启动进程已退出，端口 :{info['port']} 未监听；请查看日志",
                "pid": proc.pid, "port": info["port"], "ready": False}
    msg = f"已启动 {name} pid={proc.pid} port={info['port']}"
    if not ready:
        msg += "（进程仍在启动，端口暂未就绪）"
    return {"ok": True, "code": 0,
            "msg": msg,
            "pid": proc.pid, "port": info["port"], "ready": ready}


def _stop(name: str) -> dict:
    requested = name
    name = canonical_name(name)
    if name not in all_stacks():
        return {"ok": False, "code": 2, "msg": f"未知实现: {requested}"}
    state = sweep_dead()
    if name not in state.processes:
        return {"ok": True, "code": 0, "msg": f"{name} 不在运行中"}
    p = state.processes[name]
    try:
        os.killpg(os.getpgid(p.pid), signal.SIGTERM)
        for _ in range(50):
            if not is_alive(p.pid):
                break
            time.sleep(0.1)
        if is_alive(p.pid):
            os.killpg(os.getpgid(p.pid), signal.SIGKILL)
    except ProcessLookupError:
        pass
    except PermissionError as e:
        return {"ok": False, "code": 6, "msg": f"无法杀进程 {p.pid}: {e}"}
    with locked_state() as st:
        st.processes.pop(name, None)
    return {"ok": True, "code": 0, "msg": f"已停止 {name}"}


op_start = audited("service.start", target_type="service")(_start)
op_stop = audited("service.stop", target_type="service")(_stop)


@audited("service.restart", target_type="service")
def op_restart(name: str) -> dict:
    _stop(name)
    return _start(name)


@audited("service.stop_external", target_type="service")
def op_stop_external(name: str) -> dict:
    """Kill the process listening on the stack's port (externally-started service)."""
    name = canonical_name(name)
    stacks = all_stacks()
    if name not in stacks:
        return {"ok": False, "code": 2, "msg": f"未知实现: {name}"}
    port = stacks[name]["port"]
    try:
        out = subprocess.run(
            ["lsof", "-ti", f"TCP:{port}"],
            capture_output=True, text=True, timeout=3,
        )
        pids = [int(p) for p in out.stdout.split() if p.strip().isdigit()]
    except Exception as e:
        return {"ok": False, "code": 7, "msg": f"lsof 失败: {e}"}
    if not pids:
        return {"ok": True, "code": 0, "msg": f"端口 {port} 无进程监听"}
    killed = []
    for pid in pids:
        try:
            try:
                os.killpg(os.getpgid(pid), signal.SIGTERM)
            except (ProcessLookupError, OSError):
                os.kill(pid, signal.SIGTERM)
            for _ in range(30):
                if not is_alive(pid):
                    break
                time.sleep(0.1)
            if is_alive(pid):
                os.kill(pid, signal.SIGKILL)
            killed.append(pid)
        except PermissionError as e:
            return {"ok": False, "code": 6, "msg": f"无权 kill pid {pid}: {e}"}
        except ProcessLookupError:
            killed.append(pid)
    # 如果该进程之前也被 hello 管理（不寻常但可能），清一下状态
    if name in State.load().processes:
        with locked_state() as st:
            st.processes.pop(name, None)
    return {"ok": True, "code": 0, "msg": f"已停止 {name}（pid {killed}）"}


@audited("service.restart_all")
def op_restart_all() -> dict:
    names = list(sweep_dead().processes.keys())
    results = []
    for n in names:
        results.append({"name": n, **_stop(n)})
    for n in names:
        results.append({"name": n, **_start(n)})
    return {"ok": True, "msg": f"已重启 {len(names)} 个", "results": results}


@audited("service.stop_all")
def op_stop_all() -> dict:
    names = list(sweep_dead().processes.keys())
    results = [{"name": n, **_stop(n)} for n in names]
    return {"ok": True, "msg": f"已停止 {len(names)} 个", "results": results}


# --------------------------------------------------------------
# :9080 代理
# --------------------------------------------------------------
_PROXY_SCRIPT = """
import socket, threading, sys

target_port = int(sys.argv[1])

def pipe(src, dst):
    try:
        while True:
            d = src.recv(4096)
            if not d:
                break
            dst.sendall(d)
    except Exception:
        pass
    finally:
        for s in (src, dst):
            try: s.close()
            except Exception: pass

srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
srv.bind(('0.0.0.0', {proxy_port}))
srv.listen(128)
while True:
    c, _ = srv.accept()
    try:
        b = socket.create_connection(('127.0.0.1', target_port), timeout=None)
        threading.Thread(target=pipe, args=(c, b), daemon=True).start()
        threading.Thread(target=pipe, args=(b, c), daemon=True).start()
    except Exception:
        c.close()
"""


def _kill_proxy_pid(pid: Optional[int]) -> None:
    """Kill a proxy process by PID (best-effort)."""
    if pid is None:
        return
    try:
        try:
            os.killpg(os.getpgid(pid), signal.SIGTERM)
        except (ProcessLookupError, OSError):
            os.kill(pid, signal.SIGTERM)
        for _ in range(20):
            if not is_alive(pid):
                break
            time.sleep(0.05)
        if is_alive(pid):
            os.kill(pid, signal.SIGKILL)
    except (ProcessLookupError, PermissionError):
        pass


def _kill_port(port: int) -> None:
    """Kill whatever process is listening on port (best-effort, handles orphans)."""
    try:
        out = subprocess.run(
            ["lsof", "-ti", f"TCP:{port}"],
            capture_output=True, text=True, timeout=3,
        )
        for p in out.stdout.split():
            if p.strip().isdigit():
                _kill_proxy_pid(int(p))
    except Exception:
        pass


def _start_proxy(target_port: int) -> dict:
    """Start a Python TCP proxy on PROXY_PORT → target_port."""
    script = _PROXY_SCRIPT.format(proxy_port=PROXY_PORT)
    proc = subprocess.Popen(
        [sys.executable, "-c", script, str(target_port)],
        start_new_session=True,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    if wait_for_port(PROXY_PORT, timeout=2.0):
        return {"ok": True, "pid": proc.pid}
    if not is_alive(proc.pid):
        return {"ok": False, "pid": proc.pid, "msg": f"代理进程已退出，未能监听 :{PROXY_PORT}"}
    return {"ok": False, "pid": proc.pid, "msg": f"代理未能监听 :{PROXY_PORT}"}


@audited("proxy.switch", target_type="proxy")
def op_switch(backend: str) -> dict:
    requested = backend
    backend = canonical_name(backend)
    if backend not in BACKENDS:
        return {"ok": False, "code": 2, "msg": f"未知后端: {requested}"}
    target_port = BACKENDS[backend]["port"]
    # Kill existing proxy (tracked PID first, then sweep the port for orphans)
    _kill_proxy_pid(State.load().proxy_pid)
    _kill_port(PROXY_PORT)
    proxy = _start_proxy(target_port)
    if not proxy["ok"]:
        _kill_proxy_pid(proxy.get("pid"))
        with locked_state() as st:
            st.proxy_pid = None
        return {"ok": False, "code": 7, "msg": proxy.get("msg", "代理启动失败")}
    pid = proxy["pid"]
    with locked_state() as st:
        st.proxy_target = backend
        st.proxy_pid = pid
    target_ready = tcp_probe(target_port)
    suffix = "" if target_ready else "；目标后端当前未监听"
    return {"ok": True, "code": 0,
            "msg": f":{PROXY_PORT} → {backend} (:{target_port})，代理 pid={pid}{suffix}",
            "pid": pid, "target_port": target_port, "target_ready": target_ready}


# --------------------------------------------------------------
# 配置
# --------------------------------------------------------------
def _truthy(v) -> bool:
    if isinstance(v, bool):
        return v
    return str(v).strip().lower() in ("1", "true", "yes", "on")


@audited("config.db_driver", params=lambda driver: {"driver": driver})
def op_set_db_driver(driver: str) -> dict:
    if driver not in ("postgres", "sqlite"):
        return {"ok": False, "code": 2, "msg": f"未知 DB_DRIVER: {driver}"}
    with locked_state() as st:
        st.db_driver = driver
    return {"ok": True, "code": 0, "msg": f"DB_DRIVER = {driver}（重启已运行的服务后生效）"}


@audited("config.database", params=lambda cfg: _mask(cfg, ("pg_pass",)))
def op_set_db_config(cfg: dict) -> dict:
    pg_port = None
    if "pg_port" in cfg:
        try:
            pg_port = int(cfg["pg_port"])
        except (ValueError, TypeError):
            return {"ok": False, "code": 2, "msg": "pg_port 必须是数字"}
    with locked_state() as st:
        c = st.db_config
        for k in ("pg_host", "pg_db", "pg_user", "sqlite_path"):
            if k in cfg and cfg[k] is not None:
                setattr(c, k, str(cfg[k]).strip())
        if _truthy(cfg.get("clear_pg_pass", False)):
            c.pg_pass = ""
        elif "pg_pass" in cfg and cfg["pg_pass"] is not None:
            # 空值表示 UI 里“留空保持不变”，避免每次 snapshot 泄露或清空密码。
            pwd = str(cfg["pg_pass"])
            if pwd:
                c.pg_pass = pwd
        if pg_port is not None:
            c.pg_port = pg_port
    return {"ok": True, "code": 0, "msg": "数据库连接已保存（重启服务后生效）"}


@audited("config.llm", params=lambda cfg: _mask(cfg, ("api_key",)))
def op_set_llm_config(cfg: dict) -> dict:
    timeout_ms = None
    if "timeout_ms" in cfg:
        try:
            timeout_ms = max(1000, min(60000, int(cfg["timeout_ms"])))
        except (ValueError, TypeError):
            return {"ok": False, "code": 2, "msg": "LLM_TIMEOUT_MS 必须是数字"}
    with locked_state() as st:
        c = st.llm_config
        if "enabled" in cfg:
            c.enabled = _truthy(cfg["enabled"])
        for k in ("provider", "base_url", "model"):
            if k in cfg and cfg[k] is not None:
                val = str(cfg[k]).strip()
                if val:
                    setattr(c, k, val)
        if _truthy(cfg.get("clear_api_key", False)):
            c.api_key = ""
        elif "api_key" in cfg and cfg["api_key"] is not None:
            key = str(cfg["api_key"]).strip()
            if key:
                c.api_key = key
        if "user_agent" in cfg and cfg["user_agent"] is not None:
            # 留空即恢复默认值
            c.user_agent = str(cfg["user_agent"]).strip() or LlmConfig.user_agent
        if timeout_ms is not None:
            c.timeout_ms = timeout_ms
    return {"ok": True, "code": 0, "msg": "大模型配置已保存（重启服务后生效）"}


# --------------------------------------------------------------
# 日志
# --------------------------------------------------------------
def log_path(name: str):
    return LOG_DIR / f"{canonical_name(name)}.log"


def op_logs(name: str, n: int = 200) -> str:
    path = log_path(name)
    if not path.exists():
        return ""
    with path.open("rb") as f:
        f.seek(0, 2)
        size = f.tell()
        # 取最近 ~64KB，足够覆盖几百行
        back = min(size, 65536)
        f.seek(size - back)
        text = f.read().decode("utf-8", errors="replace")
    lines = text.splitlines()[-n:]
    return "\n".join(lines)


@audited("service.clear_log", target_type="service")
def op_clear_log(name: str) -> dict:
    name = canonical_name(name)
    try:
        log_path(name).write_text("", encoding="utf-8")
        return {"ok": True, "msg": f"已清空 {name} 日志"}
    except Exception as e:
        return {"ok": False, "msg": str(e)}


# --------------------------------------------------------------
# 健康探测与快照
# --------------------------------------------------------------
def op_health(name: str, timeout: float = 3.0) -> dict:
    """调用实现的 /api/v1/health 端点，返回技术栈信息。"""
    from urllib.error import HTTPError, URLError
    from urllib.request import urlopen
    name = canonical_name(name)
    stacks = all_stacks()
    if name not in stacks:
        return {"ok": False, "error": "未知实现"}
    port = stacks[name]["port"]
    t0 = time.time()
    try:
        with urlopen(f"http://127.0.0.1:{port}/api/v1/health", timeout=timeout) as r:
            body = json.loads(r.read().decode("utf-8"))
            health = body.get("data") if isinstance(body, dict) and "data" in body else body
            return {
                "ok": True,
                "latency_ms": int((time.time() - t0) * 1000),
                "body": body,
                "health": health,
            }
    except (HTTPError, URLError, OSError, ValueError) as e:
        return {"ok": False, "error": str(e)}


def op_snapshot() -> dict:
    """构造 web 前端轮询用的快照。并发 TCP 探活，识别外部启动的服务。"""
    from concurrent.futures import ThreadPoolExecutor

    state = sweep_dead()
    stacks = all_stacks()
    now = time.time()
    proc_table = process_table()

    stack_list = list(stacks.items())
    with ThreadPoolExecutor(max_workers=len(stack_list)) as ex:
        port_open_map = dict(zip(
            [n for n, _ in stack_list],
            ex.map(lambda x: tcp_probe(x[1]["port"]), stack_list),
        ))

    items = []
    for name, info in stack_list:
        rec = state.processes.get(name)
        stack_dir = ROOT / info["dir"]
        running = rec is not None
        port_open = port_open_map.get(name, False)
        native = info["port"] is None  # 纯原生：无端口可探，进程在即就绪
        if running and (port_open or native):
            status = "ready"
        elif running:
            status = "starting"
        elif port_open:
            status = "external"
        else:
            status = "stopped"
        usage = (
            resource_usage_for_pid(rec.pid, proc_table)
            if rec
            else resource_usage_for_port(info["port"], proc_table) if port_open else
            {"cpu_percent": None, "memory_rss_kb": None, "process_count": 0}
        )
        items.append({
            "name": name,
            "kind": info["kind"],
            "port": info["port"],
            "runtime": info["runtime"],
            "dir": info["dir"],
            "implemented": stack_dir.exists() and (stack_dir / "run").exists(),
            "running": running,
            "ready": running and (port_open or native),
            "external": (not running) and port_open,
            "status": status,
            "port_open": port_open,
            "pid": rec.pid if rec else None,
            "started_at": rec.started_at if rec else None,
            "uptime_s": int(now - rec.started_at) if rec else 0,
            "cpu_percent": usage["cpu_percent"],
            "memory_rss_kb": usage["memory_rss_kb"],
            "process_count": usage["process_count"],
        })
    llm = state.llm_config
    db = state.db_config
    proxy_target = state.proxy_target
    proxy_target_info = stacks.get(proxy_target) if proxy_target else None
    proxy_target_port = proxy_target_info["port"] if proxy_target_info else None
    proxy_port_open = tcp_probe(PROXY_PORT)
    proxy_target_open = tcp_probe(proxy_target_port)
    proxy_pid_alive = state.proxy_pid is not None and is_alive(state.proxy_pid)
    return {
        "stacks": items,
        "proxy_target": proxy_target,
        "proxy_port": PROXY_PORT,
        "proxy": {
            "target": proxy_target,
            "target_port": proxy_target_port,
            "target_port_open": proxy_target_open,
            "port": PROXY_PORT,
            "port_open": proxy_port_open,
            "pid": state.proxy_pid,
            "pid_alive": proxy_pid_alive,
            "ok": proxy_port_open and proxy_target_open,
        },
        "db_driver": state.db_driver,
        "db_config": {
            "pg_host": db.pg_host,
            "pg_port": db.pg_port,
            "pg_db": db.pg_db,
            "pg_user": db.pg_user,
            "pg_pass_configured": bool(db.pg_pass),
            "sqlite_path": db.sqlite_path,
        },
        "llm_config": {
            "enabled": llm.enabled,
            "provider": llm.provider,
            "base_url": llm.base_url,
            "model": llm.model,
            "timeout_ms": llm.timeout_ms,
            "user_agent": llm.user_agent,
            "api_key_configured": bool(llm.api_key),
        },
        "now": now,
    }


# --------------------------------------------------------------
# hello-ui 页面（从 scripts/hello-ui.html 读取；回退到内嵌提示页）
# --------------------------------------------------------------
def load_web_html() -> str:
    if WEB_UI_HTML.exists():
        try:
            return WEB_UI_HTML.read_text(encoding="utf-8")
        except Exception:
            pass
    return (
        '<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"/>'
        '<title>HelloTime Pro · dev-manager</title>'
        '<style>body{font-family:sans-serif;background:#0e0e1c;color:#f5f5fa;'
        'display:flex;align-items:center;justify-content:center;min-height:100vh;margin:0}'
        '.box{text-align:center;padding:40px}</style></head><body>'
        '<div class="box"><h2>&#x26A0; UI 文件缺失</h2>'
        '<p>找不到 <code>scripts/hello-ui.html</code>，请检查仓库完整性。</p></div>'
        '</body></html>'
    )
