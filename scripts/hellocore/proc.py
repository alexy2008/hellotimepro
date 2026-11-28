"""进程、端口探测与资源占用。"""

from __future__ import annotations

import os
import socket
import subprocess
import time

from .state import State, locked_state


def _pid_stat(pid: int) -> str:
    try:
        out = subprocess.run(
            ["ps", "-o", "stat=", "-p", str(pid)],
            capture_output=True,
            text=True,
            timeout=1,
        )
        if out.returncode == 0:
            return out.stdout.strip()
    except Exception:
        pass
    return ""


def is_alive(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except (OSError, ProcessLookupError):
        return False
    stat = _pid_stat(pid)
    if stat and "Z" in stat[:3]:
        return False
    return True


def tcp_probe(port: int | None, host: str = "127.0.0.1", timeout: float = 0.25) -> bool:
    if port is None:
        return False
    try:
        with socket.create_connection((host, int(port)), timeout=timeout):
            return True
    except Exception:
        return False


def wait_for_port(port: int | None, *, timeout: float = 15.0, host: str = "127.0.0.1") -> bool:
    deadline = time.time() + max(0.0, timeout)
    while time.time() <= deadline:
        if tcp_probe(port, host=host, timeout=0.2):
            return True
        time.sleep(0.2)
    return tcp_probe(port, host=host, timeout=0.2)


def process_table() -> dict[int, dict]:
    """Return pid -> {pgid, cpu_percent, rss_kb, stat} from a single ps scan."""
    try:
        out = subprocess.run(
            ["ps", "-axo", "pid=,pgid=,%cpu=,rss=,stat="],
            capture_output=True,
            text=True,
            timeout=2,
        )
    except Exception:
        return {}
    rows = {}
    for line in out.stdout.splitlines():
        parts = line.split(None, 4)
        if len(parts) < 5:
            continue
        try:
            pid = int(parts[0])
            rows[pid] = {
                "pgid": int(parts[1]),
                "cpu_percent": float(parts[2]),
                "rss_kb": int(parts[3]),
                "stat": parts[4],
            }
        except ValueError:
            continue
    return rows


def listener_pids(port: int | None) -> list[int]:
    if port is None:
        return []
    try:
        out = subprocess.run(
            ["lsof", "-ti", f"TCP:{port}", "-sTCP:LISTEN"],
            capture_output=True,
            text=True,
            timeout=2,
        )
        return [int(p) for p in out.stdout.split() if p.strip().isdigit()]
    except Exception:
        return []


def resource_usage_for_pid(pid: int | None, proc_table: dict[int, dict]) -> dict:
    if pid is None or pid not in proc_table:
        return {"cpu_percent": None, "memory_rss_kb": None, "process_count": 0}
    root = proc_table[pid]
    pgid = root["pgid"]
    members = [
        row for row in proc_table.values()
        if row["pgid"] == pgid and "Z" not in row["stat"][:3]
    ]
    return {
        "cpu_percent": round(sum(row["cpu_percent"] for row in members), 1),
        "memory_rss_kb": sum(row["rss_kb"] for row in members),
        "process_count": len(members),
    }


def resource_usage_for_port(port: int | None, proc_table: dict[int, dict]) -> dict:
    pids = listener_pids(port)
    if not pids:
        return {"cpu_percent": None, "memory_rss_kb": None, "process_count": 0}
    seen_pgids = set()
    cpu = 0.0
    rss = 0
    count = 0
    for pid in pids:
        if pid not in proc_table:
            continue
        pgid = proc_table[pid]["pgid"]
        if pgid in seen_pgids:
            continue
        seen_pgids.add(pgid)
        usage = resource_usage_for_pid(pid, proc_table)
        if usage["cpu_percent"] is not None:
            cpu += usage["cpu_percent"]
            rss += usage["memory_rss_kb"] or 0
            count += usage["process_count"]
    return {
        "cpu_percent": round(cpu, 1) if count else None,
        "memory_rss_kb": rss if count else None,
        "process_count": count,
    }


def sweep_dead() -> State:
    """清理已死亡进程，返回清理后的最新状态。"""
    state = State.load()
    dead = [name for name, p in state.processes.items() if not is_alive(p.pid)]
    proxy_dead = state.proxy_pid is not None and not is_alive(state.proxy_pid)
    if not dead and not proxy_dead:
        return state
    with locked_state() as st:
        for name in [n for n, p in st.processes.items() if not is_alive(p.pid)]:
            del st.processes[name]
        if st.proxy_pid is not None and not is_alive(st.proxy_pid):
            st.proxy_pid = None
        return st
