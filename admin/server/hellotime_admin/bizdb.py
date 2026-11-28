"""业务库访问（SQLAlchemy Core，PG 与 SQLite 都支持）。

连接来源与 `hello start` 交给后端的一致：优先 DB_URL / DB_DRIVER 环境变量；否则读
.hello-state.json 的驱动与连接配置——SQLite 时每个实现独占一个文件，取 :9080 当前指向的后端那份。

跨库差异（见 docs/dev-notes.md、docs/05-upgrade-2.0.md §1）：
- UUID：PG 原生 uuid；SQLite 是 TEXT，FastAPI 与种子数据写 32 位 hex，个别实现写带横线的形式。
  所以 SQLite 下按 lower(replace(id,'-','')) 比较，先查出库里的原值，后续语句再用原值等值匹配。
- 时间：PG 原生 timestamptz；SQLite 是 ISO 文本（格式不完全统一），比较与按日分桶都过一遍 julianday()/date()。
- 业务规则（删除级联、favorite_count）在这里显式维护，不依赖外键（SQLite 外键可能是关的）。
"""

from __future__ import annotations

import os
import re
import threading
import time
import uuid
from contextlib import contextmanager
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Iterator, Optional

from sqlalchemy import create_engine, event, text
from sqlalchemy.engine import Connection, Engine
from sqlalchemy.exc import SQLAlchemyError

from hellocore.state import DbConfig, State, build_db_url

from .envelope import ApiError


# --------------------------------------------------------------
# 连接
# --------------------------------------------------------------
@dataclass(frozen=True)
class Target:
    driver: str           # postgres | sqlite
    url: str              # SQLAlchemy URL
    source: str           # env | state
    backend: Optional[str]  # SQLite 时对应的实现名（:9080 当前指向）

    @property
    def is_pg(self) -> bool:
        return self.driver != "sqlite"

    @property
    def name(self) -> str:
        """用于 reset 二次确认的库名：PG 为数据库名，SQLite 为文件名。"""
        if self.is_pg:
            return self.url.rsplit("/", 1)[-1].split("?", 1)[0]
        return Path(sqlite_file(self.url)).name

    @property
    def safe_url(self) -> str:
        return sanitize(self.url)


def sanitize(url: str) -> str:
    return re.sub(r":([^:@/]+)@", ":***@", url)


def sqlite_file(url: str) -> str:
    return url.split("sqlite:///", 1)[1]


def normalize_url(driver: str, url: str) -> str:
    if driver == "sqlite":
        return url
    scheme, sep, rest = url.partition("://")
    if sep and scheme in ("postgres", "postgresql"):
        return f"postgresql+psycopg://{rest}"
    return url


def resolve(state: Optional[State] = None) -> Target:
    env_url = os.environ.get("DB_URL")
    state = state or State.load()
    if env_url:
        driver = os.environ.get("DB_DRIVER") or ("sqlite" if env_url.startswith("sqlite") else "postgres")
        return Target(driver, normalize_url(driver, env_url), "env", None)
    driver = os.environ.get("DB_DRIVER") or state.db_driver
    backend = state.proxy_target if driver == "sqlite" else None
    return Target(driver, normalize_url(driver, build_db_url(driver, state.db_config, backend)), "state", backend)


def target_for_config(driver: str, cfg: DbConfig) -> Target:
    """按给定配置（未保存的也可以）构造连接目标，供连接测试用。"""
    state = State.load()
    backend = state.proxy_target if driver == "sqlite" else None
    return Target(driver, normalize_url(driver, build_db_url(driver, cfg, backend)), "test", backend)


_engines: dict[str, Engine] = {}
_engines_lock = threading.Lock()


def make_engine(target: Target, *, connect_timeout: int = 5) -> Engine:
    if target.is_pg:
        return create_engine(target.url, future=True, pool_pre_ping=True, pool_size=5, max_overflow=5,
                             connect_args={"connect_timeout": connect_timeout})
    engine = create_engine(target.url, future=True, connect_args={"check_same_thread": False, "timeout": 10})

    @event.listens_for(engine, "connect")
    def _pragmas(dbapi_conn, _rec):
        dbapi_conn.execute("PRAGMA foreign_keys = ON")
        dbapi_conn.execute("PRAGMA busy_timeout = 10000")

    return engine


def engine_for(target: Target) -> Engine:
    with _engines_lock:
        eng = _engines.get(target.url)
        if eng is None:
            if not target.is_pg and not Path(sqlite_file(target.url)).exists():
                raise ApiError("CONFLICT", f"业务库文件不存在：{sqlite_file(target.url)}（先初始化数据库）")
            eng = make_engine(target)
            _engines[target.url] = eng
        return eng


def dispose_all() -> None:
    with _engines_lock:
        for eng in _engines.values():
            eng.dispose()
        _engines.clear()


class Db:
    """一次请求内的业务库句柄：带方言辅助函数。"""

    def __init__(self, target: Target, conn: Connection):
        self.t = target
        self.conn = conn
        self.pg = target.is_pg

    # ---------- 方言辅助 ----------
    def id_eq(self, col: str, param: str) -> str:
        return f"{col} = CAST(:{param} AS uuid)" if self.pg else f"lower(replace({col}, '-', '')) = :{param}"

    def id_val(self, value: uuid.UUID | str) -> str:
        u = value if isinstance(value, uuid.UUID) else uuid.UUID(str(value))
        return str(u) if self.pg else u.hex

    def ts_le_now(self, col: str) -> str:
        return f"{col} <= now()" if self.pg else f"julianday({col}) <= julianday('now')"

    def ts_gt_now(self, col: str) -> str:
        return f"{col} > now()" if self.pg else f"julianday({col}) > julianday('now')"

    def ts_ge(self, col: str, param: str) -> str:
        return f"{col} >= :{param}" if self.pg else f"julianday({col}) >= julianday(:{param})"

    def ts_lt(self, col: str, param: str) -> str:
        return f"{col} < :{param}" if self.pg else f"julianday({col}) < julianday(:{param})"

    def ts_param(self, dt: datetime):
        return dt if self.pg else dt.astimezone(timezone.utc).isoformat()

    def now_param(self):
        return self.ts_param(datetime.now(timezone.utc))

    def day_bucket(self, col: str) -> str:
        """按本机时区（固定偏移）取日期 YYYY-MM-DD。"""
        if self.pg:
            return f"to_char(({col} AT TIME ZONE 'UTC') + make_interval(mins => :tzmin), 'YYYY-MM-DD')"
        return f"date({col}, :tzmod)"

    def tz_params(self) -> dict:
        mins = tz_offset_minutes()
        return {"tzmin": mins} if self.pg else {"tzmod": f"{mins:+d} minutes"}

    def like(self, col: str, param: str) -> str:
        return f"lower({col}) LIKE :{param} ESCAPE '\\'"

    # ---------- 执行 ----------
    def all(self, sql: str, **params) -> list[dict]:
        return [dict(r._mapping) for r in self.conn.execute(text(sql), params)]

    def one(self, sql: str, **params) -> Optional[dict]:
        row = self.conn.execute(text(sql), params).first()
        return dict(row._mapping) if row else None

    def scalar(self, sql: str, **params) -> Any:
        return self.conn.execute(text(sql), params).scalar()

    def exec(self, sql: str, **params) -> int:
        return self.conn.execute(text(sql), params).rowcount


@contextmanager
def session(*, write: bool = False) -> Iterator[Db]:
    target = resolve()
    try:
        eng = engine_for(target)
        ctx = eng.begin() if write else eng.connect()
        with ctx as conn:
            yield Db(target, conn)
    except ApiError:
        raise
    except SQLAlchemyError as e:
        raise ApiError("INTERNAL_ERROR", f"业务库访问失败：{_short(e)}") from e


def _short(e: Exception) -> str:
    msg = str(getattr(e, "orig", None) or e).strip().splitlines()
    return msg[0][:300] if msg else e.__class__.__name__


# --------------------------------------------------------------
# 值转换
# --------------------------------------------------------------
def tz_offset_minutes() -> int:
    raw = os.environ.get("ADMIN_TZ_OFFSET_MINUTES")
    if raw:
        try:
            return int(raw)
        except ValueError:
            pass
    off = datetime.now().astimezone().utcoffset() or timedelta(0)
    return int(off.total_seconds() // 60)


def tz_label() -> str:
    m = tz_offset_minutes()
    sign = "+" if m >= 0 else "-"
    return f"{sign}{abs(m) // 60:02d}:{abs(m) % 60:02d}"


def local_tz() -> timezone:
    return timezone(timedelta(minutes=tz_offset_minutes()))


def parse_ts(v: Any) -> Optional[datetime]:
    if v is None:
        return None
    if isinstance(v, datetime):
        return v if v.tzinfo else v.replace(tzinfo=timezone.utc)
    s = str(v).strip().replace(" ", "T", 1)
    if s.endswith("Z"):
        s = s[:-1] + "+00:00"
    try:
        dt = datetime.fromisoformat(s)
    except ValueError:
        return None
    return dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)


def iso(v: Any) -> Optional[str]:
    dt = parse_ts(v)
    if dt is None:
        return None if v is None else str(v)
    return dt.astimezone(timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")


def uid(v: Any) -> Optional[str]:
    if v is None:
        return None
    try:
        return str(v if isinstance(v, uuid.UUID) else uuid.UUID(str(v)))
    except ValueError:
        return str(v)


def like_pattern(q: str) -> str:
    q = q.strip().lower().replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
    return f"%{q}%"


def is_opened(open_at: Any) -> bool:
    dt = parse_ts(open_at)
    return bool(dt and dt <= datetime.now(timezone.utc))


# --------------------------------------------------------------
# 用户
# --------------------------------------------------------------
USER_SORTS = {
    "createdAt": "u.created_at",
    "email": "u.email",
    "nickname": "u.nickname",
    "capsuleCount": "capsule_count",
    "favoriteCount": "favorite_count",
}


def _user_counts(db: Db) -> str:
    active = f"t.revoked_at IS NULL AND {db.ts_gt_now('t.expires_at')}"
    return f"""
        (SELECT COUNT(*) FROM capsules c WHERE c.owner_id = u.id) AS capsule_count,
        (SELECT COUNT(*) FROM favorites f WHERE f.user_id = u.id) AS favorite_count,
        (SELECT COUNT(*) FROM refresh_tokens t WHERE t.user_id = u.id AND {active}) AS active_sessions"""


def _user_row(r: dict) -> dict:
    return {
        "id": uid(r["id"]),
        "email": r["email"],
        "nickname": r["nickname"],
        "avatarId": r["avatar_id"],
        "createdAt": iso(r["created_at"]),
        "capsuleCount": int(r.get("capsule_count") or 0),
        "favoriteCount": int(r.get("favorite_count") or 0),
        "activeSessionCount": int(r.get("active_sessions") or 0),
    }


def _user_where(db: Db, q: Optional[str]) -> tuple[str, dict]:
    if not q or not q.strip():
        return "", {}
    return f"WHERE ({db.like('u.email', 'pat')} OR {db.like('u.nickname', 'pat')})", {"pat": like_pattern(q)}


def list_users(db: Db, *, q: Optional[str], sort: str, order: str, page: int, page_size: int,
               limit_all: Optional[int] = None) -> tuple[list[dict], int]:
    where, params = _user_where(db, q)
    total = db.scalar(f"SELECT COUNT(*) FROM users u {where}", **params)
    col = USER_SORTS[sort]
    direction = "ASC" if order == "asc" else "DESC"
    limit, offset = (limit_all, 0) if limit_all else (page_size, (page - 1) * page_size)
    rows = db.all(
        f"""SELECT u.id, u.email, u.nickname, u.avatar_id, u.created_at, {_user_counts(db)}
              FROM users u {where}
             ORDER BY {col} {direction}, u.id ASC LIMIT :limit OFFSET :offset""",
        **params, limit=limit, offset=offset)
    return [_user_row(r) for r in rows], int(total or 0)


def find_user_raw_id(db: Db, user_id: uuid.UUID) -> Any:
    raw = db.scalar(f"SELECT id FROM users WHERE {db.id_eq('id', 'uid')}", uid=db.id_val(user_id))
    if raw is None:
        raise ApiError("NOT_FOUND", "用户不存在")
    return raw


def get_user(db: Db, user_id: uuid.UUID) -> dict:
    raw = find_user_raw_id(db, user_id)
    r = db.one(f"""SELECT u.id, u.email, u.nickname, u.avatar_id, u.created_at, u.updated_at, {_user_counts(db)}
                     FROM users u WHERE u.id = :raw""", raw=raw)
    stats = db.one(
        f"""SELECT COUNT(*) AS total,
                   COALESCE(SUM(CASE WHEN {db.ts_le_now('open_at')} THEN 1 ELSE 0 END), 0) AS opened,
                   COALESCE(SUM(CASE WHEN in_plaza THEN 1 ELSE 0 END), 0) AS in_plaza,
                   COALESCE(SUM(favorite_count), 0) AS favorites_received
              FROM capsules WHERE owner_id = :raw""", raw=raw) or {}
    out = _user_row(r)
    out["updatedAt"] = iso(r["updated_at"])
    total = int(stats.get("total") or 0)
    opened = int(stats.get("opened") or 0)
    out["stats"] = {
        "capsules": total,
        "sealed": total - opened,
        "opened": opened,
        "inPlaza": int(stats.get("in_plaza") or 0),
        "favoritesGiven": out["favoriteCount"],
        "favoritesReceived": int(stats.get("favorites_received") or 0),
    }
    return out


def user_sessions(db: Db, user_id: uuid.UUID, page: int, page_size: int) -> tuple[list[dict], int]:
    raw = find_user_raw_id(db, user_id)
    total = db.scalar("SELECT COUNT(*) FROM refresh_tokens WHERE user_id = :raw", raw=raw)
    rows = db.all("""SELECT id, family_id, created_at, expires_at, revoked_at FROM refresh_tokens
                      WHERE user_id = :raw ORDER BY created_at DESC LIMIT :limit OFFSET :offset""",
                  raw=raw, limit=page_size, offset=(page - 1) * page_size)
    now = datetime.now(timezone.utc)
    items = []
    for r in rows:
        exp = parse_ts(r["expires_at"])
        items.append({
            "id": uid(r["id"]),
            "familyId": uid(r["family_id"]),
            "createdAt": iso(r["created_at"]),
            "expiresAt": iso(r["expires_at"]),
            "revokedAt": iso(r["revoked_at"]),
            "active": r["revoked_at"] is None and bool(exp and exp > now),
        })
    return items, int(total or 0)


def revoke_sessions(db: Db, user_id: uuid.UUID) -> int:
    raw = find_user_raw_id(db, user_id)
    return db.exec("UPDATE refresh_tokens SET revoked_at = :now WHERE user_id = :raw AND revoked_at IS NULL",
                   now=db.now_param(), raw=raw)


def delete_user(db: Db, user_id: uuid.UUID) -> dict:
    raw = find_user_raw_id(db, user_id)
    if db.pg:
        db.one("SELECT id FROM users WHERE id = :raw FOR UPDATE", raw=raw)
    label = db.scalar("SELECT email FROM users WHERE id = :raw", raw=raw)
    # 1) 他收藏过的胶囊各自 -1（不低于 0）
    db.exec("""UPDATE capsules
                  SET favorite_count = CASE WHEN favorite_count > 0 THEN favorite_count - 1 ELSE 0 END
                WHERE id IN (SELECT capsule_id FROM favorites WHERE user_id = :raw)""", raw=raw)
    given = db.exec("DELETE FROM favorites WHERE user_id = :raw", raw=raw)
    # 2) 他胶囊上的收藏 → 他的胶囊 → 他的 refresh token → 用户本身
    received = db.exec("DELETE FROM favorites WHERE capsule_id IN (SELECT id FROM capsules WHERE owner_id = :raw)",
                       raw=raw)
    capsules = db.exec("DELETE FROM capsules WHERE owner_id = :raw", raw=raw)
    tokens = db.exec("DELETE FROM refresh_tokens WHERE user_id = :raw", raw=raw)
    db.exec("DELETE FROM users WHERE id = :raw", raw=raw)
    return {"email": label, "deletedCapsules": capsules, "deletedFavorites": given + received,
            "deletedSessions": tokens}


# --------------------------------------------------------------
# 胶囊
# --------------------------------------------------------------
CAPSULE_SORTS = {
    "createdAt": "c.created_at",
    "openAt": "c.open_at",
    "favoriteCount": "c.favorite_count",
    "title": "c.title",
}

_CAPSULE_COLS = """c.id, c.code, c.title, substr(c.content, 1, 80) AS preview, length(c.content) AS content_length,
                   c.open_at, c.created_at, c.in_plaza, c.favorite_count,
                   u.id AS owner_id, u.nickname AS owner_nickname, u.avatar_id AS owner_avatar, u.email AS owner_email"""


def _capsule_row(r: dict) -> dict:
    return {
        "id": uid(r["id"]),
        "code": r["code"],
        "title": r["title"],
        "contentPreview": r.get("preview"),
        "contentLength": int(r.get("content_length") or 0),
        "owner": {"id": uid(r["owner_id"]), "nickname": r["owner_nickname"], "avatarId": r["owner_avatar"],
                  "email": r["owner_email"]},
        "openAt": iso(r["open_at"]),
        "createdAt": iso(r["created_at"]),
        "inPlaza": bool(r["in_plaza"]),
        "favoriteCount": int(r["favorite_count"] or 0),
        "isOpened": is_opened(r["open_at"]),
    }


def _capsule_where(db: Db, *, q: Optional[str], status: Optional[str], in_plaza: Optional[bool],
                   owner_id: Optional[uuid.UUID]) -> tuple[str, dict]:
    where, params = [], {}
    if q and q.strip():
        where.append(f"({db.like('c.title', 'pat')} OR {db.like('c.code', 'pat')})")
        params["pat"] = like_pattern(q)
    if status == "sealed":
        where.append(db.ts_gt_now("c.open_at"))
    elif status == "opened":
        where.append(db.ts_le_now("c.open_at"))
    if in_plaza is not None:
        where.append("c.in_plaza = :plaza")
        params["plaza"] = in_plaza
    if owner_id is not None:
        where.append(db.id_eq("c.owner_id", "owner"))
        params["owner"] = db.id_val(owner_id)
    return ("WHERE " + " AND ".join(where)) if where else "", params


def list_capsules(db: Db, *, q=None, status=None, in_plaza=None, owner_id=None, sort="createdAt", order="desc",
                  page=1, page_size=20, limit_all: Optional[int] = None) -> tuple[list[dict], int]:
    where, params = _capsule_where(db, q=q, status=status, in_plaza=in_plaza, owner_id=owner_id)
    total = db.scalar(f"SELECT COUNT(*) FROM capsules c {where}", **params)
    direction = "ASC" if order == "asc" else "DESC"
    limit, offset = (limit_all, 0) if limit_all else (page_size, (page - 1) * page_size)
    rows = db.all(f"""SELECT {_CAPSULE_COLS} FROM capsules c JOIN users u ON u.id = c.owner_id {where}
                      ORDER BY {CAPSULE_SORTS[sort]} {direction}, c.id ASC LIMIT :limit OFFSET :offset""",
                  **params, limit=limit, offset=offset)
    return [_capsule_row(r) for r in rows], int(total or 0)


def find_capsule_raw_id(db: Db, capsule_id: uuid.UUID) -> Any:
    raw = db.scalar(f"SELECT id FROM capsules WHERE {db.id_eq('id', 'cid')}", cid=db.id_val(capsule_id))
    if raw is None:
        raise ApiError("NOT_FOUND", "胶囊不存在")
    return raw


def get_capsule(db: Db, capsule_id: uuid.UUID) -> dict:
    raw = find_capsule_raw_id(db, capsule_id)
    r = db.one(f"""SELECT {_CAPSULE_COLS}, c.content, c.updated_at
                     FROM capsules c JOIN users u ON u.id = c.owner_id WHERE c.id = :raw""", raw=raw)
    out = _capsule_row(r)
    out["content"] = r["content"]
    out["updatedAt"] = iso(r["updated_at"])
    return out


def capsule_favorites(db: Db, capsule_id: uuid.UUID, page: int, page_size: int) -> tuple[list[dict], int]:
    raw = find_capsule_raw_id(db, capsule_id)
    total = db.scalar("SELECT COUNT(*) FROM favorites WHERE capsule_id = :raw", raw=raw)
    rows = db.all("""SELECT u.id, u.email, u.nickname, u.avatar_id, f.created_at AS favorited_at
                       FROM favorites f JOIN users u ON u.id = f.user_id
                      WHERE f.capsule_id = :raw ORDER BY f.created_at DESC, u.id LIMIT :limit OFFSET :offset""",
                  raw=raw, limit=page_size, offset=(page - 1) * page_size)
    return [{"id": uid(r["id"]), "email": r["email"], "nickname": r["nickname"], "avatarId": r["avatar_id"],
             "favoritedAt": iso(r["favorited_at"])} for r in rows], int(total or 0)


def user_favorites(db: Db, user_id: uuid.UUID, page: int, page_size: int) -> tuple[list[dict], int]:
    raw = find_user_raw_id(db, user_id)
    total = db.scalar("SELECT COUNT(*) FROM favorites WHERE user_id = :raw", raw=raw)
    rows = db.all(f"""SELECT {_CAPSULE_COLS}, f.created_at AS favorited_at
                        FROM favorites f JOIN capsules c ON c.id = f.capsule_id JOIN users u ON u.id = c.owner_id
                       WHERE f.user_id = :raw ORDER BY f.created_at DESC, c.id LIMIT :limit OFFSET :offset""",
                  raw=raw, limit=page_size, offset=(page - 1) * page_size)
    items = []
    for r in rows:
        item = _capsule_row(r)
        item["favoritedAt"] = iso(r["favorited_at"])
        items.append(item)
    return items, int(total or 0)


def set_in_plaza(db: Db, capsule_id: uuid.UUID, value: bool) -> dict:
    raw = find_capsule_raw_id(db, capsule_id)
    db.exec("UPDATE capsules SET in_plaza = :v, updated_at = :now WHERE id = :raw",
            v=value, now=db.now_param(), raw=raw)
    return get_capsule(db, capsule_id)


def delete_capsule(db: Db, capsule_id: uuid.UUID) -> dict:
    raw = find_capsule_raw_id(db, capsule_id)
    info = db.one("SELECT code, title FROM capsules WHERE id = :raw", raw=raw)
    favs = db.exec("DELETE FROM favorites WHERE capsule_id = :raw", raw=raw)
    db.exec("DELETE FROM capsules WHERE id = :raw", raw=raw)
    return {"code": info["code"], "title": info["title"], "deletedFavorites": favs}


# --------------------------------------------------------------
# 统计
# --------------------------------------------------------------
def _local_midnight(days_ago: int = 0) -> datetime:
    now = datetime.now(local_tz())
    return now.replace(hour=0, minute=0, second=0, microsecond=0) - timedelta(days=days_ago)


def business_overview(db: Db) -> dict:
    today = db.ts_param(_local_midnight())
    r = db.one(f"""SELECT
            (SELECT COUNT(*) FROM users) AS users,
            (SELECT COUNT(*) FROM users WHERE {db.ts_ge('created_at', 'today')}) AS today_users,
            (SELECT COUNT(*) FROM capsules) AS capsules,
            (SELECT COUNT(*) FROM capsules WHERE {db.ts_le_now('open_at')}) AS opened,
            (SELECT COUNT(*) FROM capsules WHERE in_plaza) AS in_plaza,
            (SELECT COUNT(*) FROM capsules WHERE {db.ts_ge('created_at', 'today')}) AS today_capsules,
            (SELECT COUNT(*) FROM favorites) AS favorites""", today=today) or {}
    total = int(r.get("capsules") or 0)
    opened = int(r.get("opened") or 0)
    return {
        "users": int(r.get("users") or 0),
        "capsules": total,
        "sealed": total - opened,
        "opened": opened,
        "inPlaza": int(r.get("in_plaza") or 0),
        "favorites": int(r.get("favorites") or 0),
        "todayUsers": int(r.get("today_users") or 0),
        "todayCapsules": int(r.get("today_capsules") or 0),
    }


def _bucket_counts(db: Db, table: str, col: str, start: datetime, end: Optional[datetime] = None) -> dict[str, int]:
    conds = [db.ts_ge(col, "start")]
    params: dict = {"start": db.ts_param(start), **db.tz_params()}
    if end is not None:
        conds.append(db.ts_lt(col, "end"))
        params["end"] = db.ts_param(end)
    bucket = db.day_bucket(col)
    rows = db.all(f"SELECT {bucket} AS d, COUNT(*) AS n FROM {table} WHERE {' AND '.join(conds)} GROUP BY {bucket}",
                  **params)
    return {str(r["d"]): int(r["n"]) for r in rows}


def trends(db: Db, days: int) -> list[dict]:
    start = _local_midnight(days - 1)
    users = _bucket_counts(db, "users", "created_at", start)
    caps = _bucket_counts(db, "capsules", "created_at", start)
    out = []
    for i in range(days):
        d = (start + timedelta(days=i)).strftime("%Y-%m-%d")
        out.append({"date": d, "users": users.get(d, 0), "capsules": caps.get(d, 0)})
    return out


def upcoming_openings(db: Db, days: int) -> list[dict]:
    start = _local_midnight()
    end = start + timedelta(days=days)
    counts = _bucket_counts(db, "capsules", "open_at", datetime.now(timezone.utc), end)
    return [{"date": (start + timedelta(days=i)).strftime("%Y-%m-%d"),
             "count": counts.get((start + timedelta(days=i)).strftime("%Y-%m-%d"), 0)} for i in range(days)]


def top_capsules(db: Db, limit: int) -> list[dict]:
    rows = db.all(f"""SELECT {_CAPSULE_COLS} FROM capsules c JOIN users u ON u.id = c.owner_id
                      ORDER BY c.favorite_count DESC, c.created_at DESC, c.id LIMIT :limit""", limit=limit)
    return [_capsule_row(r) for r in rows]


# --------------------------------------------------------------
# 库状态与连接测试
# --------------------------------------------------------------
BUSINESS_TABLES = ("users", "capsules", "favorites", "refresh_tokens")


def database_status(target: Optional[Target] = None) -> dict:
    target = target or resolve()
    out = {
        "driver": target.driver,
        "url": target.safe_url,
        "name": target.name,
        "source": target.source,
        "backend": target.backend,
        "reachable": False,
        "error": None,
        "latencyMs": None,
        "schemaPresent": False,
        "tables": [],
        "sizeBytes": None,
    }
    if not target.is_pg:
        path = Path(sqlite_file(target.url))
        if not path.exists():
            out["error"] = f"文件不存在：{path}"
            return out
        out["sizeBytes"] = path.stat().st_size
    t0 = time.monotonic()
    try:
        eng = engine_for(target)
        with eng.connect() as conn:
            db = Db(target, conn)
            db.scalar("SELECT 1")
            out["reachable"] = True
            out["latencyMs"] = int((time.monotonic() - t0) * 1000)
            if db.pg:
                existing = {r["table_name"] for r in db.all(
                    "SELECT table_name FROM information_schema.tables WHERE table_schema = 'public'")}
                out["sizeBytes"] = int(db.scalar("SELECT pg_database_size(current_database())") or 0)
            else:
                existing = {r["name"] for r in db.all("SELECT name FROM sqlite_master WHERE type = 'table'")}
            out["schemaPresent"] = "users" in existing
            out["tables"] = [{"name": t, "rows": int(db.scalar(f"SELECT COUNT(*) FROM {t}") or 0)}
                             for t in BUSINESS_TABLES if t in existing]
    except ApiError as e:
        out["error"] = e.message
    except SQLAlchemyError as e:
        out["error"] = _short(e)
    return out


def test_connection(target: Target) -> dict:
    t0 = time.monotonic()
    if not target.is_pg:
        path = Path(sqlite_file(target.url))
        if not path.exists():
            return {"ok": False, "driver": target.driver, "url": target.safe_url, "latencyMs": None,
                    "schemaPresent": False, "error": f"文件不存在：{path}"}
    eng = make_engine(target, connect_timeout=3)
    try:
        with eng.connect() as conn:
            conn.execute(text("SELECT 1"))
            if target.is_pg:
                present = bool(conn.execute(text(
                    "SELECT 1 FROM information_schema.tables WHERE table_schema='public' AND table_name='users'")).first())
            else:
                present = bool(conn.execute(text(
                    "SELECT 1 FROM sqlite_master WHERE type='table' AND name='users'")).first())
        return {"ok": True, "driver": target.driver, "url": target.safe_url,
                "latencyMs": int((time.monotonic() - t0) * 1000), "schemaPresent": present, "error": None}
    except SQLAlchemyError as e:
        return {"ok": False, "driver": target.driver, "url": target.safe_url, "latencyMs": None,
                "schemaPresent": False, "error": _short(e)}
    finally:
        eng.dispose()
