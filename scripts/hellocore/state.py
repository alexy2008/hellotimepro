"""data/.hello-state.json 的读写。

命令行和 `hello web` 是不同的进程，Web 服务内部又是多线程，所以：
- 写：一律在 `locked_state()` 里做「读 → 改 → 写」，用 fcntl 文件锁串行化；同线程可重入。
- 存：先写临时文件再 os.replace，不加锁的读者永远读到完整文件。
"""

from __future__ import annotations

import fcntl
import json
import os
import threading
from contextlib import contextmanager
from dataclasses import asdict, dataclass, field
from typing import Iterator, Optional

from .registry import DATA_DIR, ROOT, STATE_FILE, STATE_LOCK


@dataclass
class ProcessRecord:
    name: str
    pid: int
    port: int
    started_at: float
    log: str


@dataclass
class DbConfig:
    pg_host: str = "127.0.0.1"
    pg_port: int = 55432
    pg_db:   str = "hellotime_pro"
    pg_user: str = "hellotime"
    pg_pass: str = "hellotime"
    sqlite_path: str = "data/sqlite/hellotime.db"


@dataclass
class LlmConfig:
    enabled: bool = False
    provider: str = "openai"
    base_url: str = "https://api.openai.com/v1"
    api_key: str = ""
    model: str = "gpt-4.1-mini"
    timeout_ms: int = 30000
    user_agent: str = "hellotimepro"


@dataclass
class State:
    processes: dict = field(default_factory=dict)  # name -> ProcessRecord
    proxy_target: Optional[str] = None             # 当前 :9080 指向的 backend name
    proxy_pid: Optional[int] = None                # :9080 代理进程 PID
    db_driver: str = "postgres"
    db_config: DbConfig = field(default_factory=DbConfig)
    llm_config: LlmConfig = field(default_factory=LlmConfig)

    def save(self):
        DATA_DIR.mkdir(parents=True, exist_ok=True)
        data = {
            "processes": {k: asdict(v) for k, v in self.processes.items()},
            "proxy_target": self.proxy_target,
            "proxy_pid": self.proxy_pid,
            "db_driver": self.db_driver,
            "db_config": asdict(self.db_config),
            "llm_config": asdict(self.llm_config),
        }
        tmp = STATE_FILE.with_name(f"{STATE_FILE.name}.{os.getpid()}.{threading.get_ident()}.tmp")
        tmp.write_text(json.dumps(data, indent=2, ensure_ascii=False))
        os.replace(tmp, STATE_FILE)

    @classmethod
    def load(cls) -> "State":
        if not STATE_FILE.exists():
            return cls()
        try:
            raw = json.loads(STATE_FILE.read_text())
            procs = {k: ProcessRecord(**v) for k, v in raw.get("processes", {}).items()}
            raw_cfg = raw.get("db_config", {})
            cfg = DbConfig(**{k: v for k, v in raw_cfg.items() if k in DbConfig.__dataclass_fields__})
            raw_llm = raw.get("llm_config", {})
            llm = LlmConfig(**{k: v for k, v in raw_llm.items() if k in LlmConfig.__dataclass_fields__})
            return cls(
                processes=procs,
                proxy_target=raw.get("proxy_target"),
                proxy_pid=raw.get("proxy_pid"),
                db_driver=raw.get("db_driver", "postgres"),
                db_config=cfg,
                llm_config=llm,
            )
        except Exception as e:
            print(f"⚠ 状态文件损坏（{e}），重置。")
            return cls()


_held = threading.local()


@contextmanager
def locked_state() -> Iterator[State]:
    """在文件锁内读出最新状态，退出时写回（抛异常则不写）。同一线程内可嵌套。"""
    current = getattr(_held, "state", None)
    if current is not None:
        yield current
        return
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    with open(STATE_LOCK, "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        try:
            state = State.load()
            _held.state = state
            try:
                yield state
            finally:
                _held.state = None
            state.save()
        finally:
            fcntl.flock(lock, fcntl.LOCK_UN)


def sqlite_path_for(target: str | None, base: str) -> str:
    """
    把 `<base_dir>/hellotime.db` 派生为 `<base_dir>/hellotime-<target>.db`。

    约定：每个实现独占一份 SQLite 文件，避免 schema/data 混入相互踩。
    state.db_config.sqlite_path 仅作"基名/模板"。
    """
    if target:
        d, fname = os.path.split(base)
        name, ext = os.path.splitext(fname)
        fname = f"{name}-{target}{ext}"
        base = os.path.join(d, fname) if d else fname
    if not os.path.isabs(base):
        base = str(ROOT / base)
    return base


def build_db_url(driver: str, cfg: DbConfig, target: str | None = None) -> str:
    if driver == "sqlite":
        path = sqlite_path_for(target, cfg.sqlite_path)
        return f"sqlite:///{path}"
    return f"postgresql://{cfg.pg_user}:{cfg.pg_pass}@{cfg.pg_host}:{cfg.pg_port}/{cfg.pg_db}"
