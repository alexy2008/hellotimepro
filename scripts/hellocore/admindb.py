"""data/admin.db：管理员、会话与审计日志（标准库 sqlite3）。

与业务库分开存放：`verify-contract.sh` 与 `./scripts/db reset` 都会清空业务库，
管理员账号和审计记录不能跟着丢。路径可用 ADMIN_DB 覆盖（测试用）。
"""

from __future__ import annotations

import base64
import contextvars
import hashlib
import hmac
import json
import os
import secrets
import sqlite3
import sys
import threading
import uuid
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Callable, Optional

from .registry import DATA_DIR

SESSION_TTL = timedelta(hours=12)

SCHEMA = """
CREATE TABLE IF NOT EXISTS admins (
    id            TEXT PRIMARY KEY,
    email         TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    display_name  TEXT NOT NULL,
    created_at    TEXT NOT NULL,
    last_login_at TEXT,
    disabled_at   TEXT
);
CREATE TABLE IF NOT EXISTS admin_sessions (
    id           TEXT PRIMARY KEY,
    admin_id     TEXT NOT NULL REFERENCES admins (id) ON DELETE CASCADE,
    token_hash   TEXT NOT NULL UNIQUE,
    created_at   TEXT NOT NULL,
    expires_at   TEXT NOT NULL,
    last_seen_at TEXT NOT NULL,
    user_agent   TEXT
);
CREATE INDEX IF NOT EXISTS admin_sessions_admin_ix ON admin_sessions (admin_id);
CREATE TABLE IF NOT EXISTS audit_logs (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    at           TEXT NOT NULL,
    actor_type   TEXT NOT NULL,
    actor_id     TEXT,
    actor_label  TEXT NOT NULL,
    action       TEXT NOT NULL,
    target_type  TEXT,
    target_id    TEXT,
    target_label TEXT,
    params_json  TEXT,
    result       TEXT NOT NULL,
    message      TEXT
);
CREATE INDEX IF NOT EXISTS audit_logs_at_ix     ON audit_logs (at DESC);
CREATE INDEX IF NOT EXISTS audit_logs_action_ix ON audit_logs (action);
CREATE INDEX IF NOT EXISTS audit_logs_target_ix ON audit_logs (target_type, target_id);
"""


def db_path() -> Path:
    raw = os.environ.get("ADMIN_DB")
    return Path(raw).resolve() if raw else DATA_DIR / "admin.db"


def now_iso(dt: Optional[datetime] = None) -> str:
    dt = dt or datetime.now(timezone.utc)
    return dt.astimezone(timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")


def parse_iso(s: str) -> datetime:
    return datetime.fromisoformat(s.replace("Z", "+00:00"))


_schema_ready: set[str] = set()
_schema_lock = threading.Lock()


def connect() -> sqlite3.Connection:
    path = db_path()
    path.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(path, timeout=10)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    conn.execute("PRAGMA busy_timeout = 10000")
    key = str(path)
    if key not in _schema_ready:
        with _schema_lock:
            if key not in _schema_ready:
                conn.execute("PRAGMA journal_mode = WAL")
                conn.executescript(SCHEMA)
                _schema_ready.add(key)
    return conn


# --------------------------------------------------------------
# 操作来源（审计用）
# --------------------------------------------------------------
@dataclass(frozen=True)
class Actor:
    type: str           # admin | hello-ui | cli | system
    label: str
    id: Optional[str] = None


CLI_ACTOR = Actor("cli", "cli")
HELLO_UI_ACTOR = Actor("hello-ui", "hello-ui")
SYSTEM_ACTOR = Actor("system", "system")

current_actor: contextvars.ContextVar[Actor] = contextvars.ContextVar("hello_actor", default=CLI_ACTOR)

# 审计写入后的回调（管理控制台用它推送 audit.created 事件）。
audit_listeners: list[Callable[[dict], None]] = []


def _row_to_audit(row: sqlite3.Row) -> dict:
    return {
        "id": row["id"],
        "at": row["at"],
        "actorType": row["actor_type"],
        "actorId": row["actor_id"],
        "actorLabel": row["actor_label"],
        "action": row["action"],
        "targetType": row["target_type"],
        "targetId": row["target_id"],
        "targetLabel": row["target_label"],
        "params": json.loads(row["params_json"]) if row["params_json"] else None,
        "result": row["result"],
        "message": row["message"],
    }


def record_audit(action: str, *, target_type: str | None = None, target_id: str | None = None,
                 target_label: str | None = None, params: Any = None, ok: bool = True,
                 message: str | None = None, actor: Actor | None = None) -> None:
    """追加一条审计。失败只打印警告，绝不影响操作本身。"""
    actor = actor or current_actor.get()
    try:
        conn = connect()
        try:
            cur = conn.execute(
                """INSERT INTO audit_logs (at, actor_type, actor_id, actor_label, action, target_type,
                                           target_id, target_label, params_json, result, message)
                   VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                (now_iso(), actor.type, actor.id, actor.label, action, target_type, target_id,
                 target_label, json.dumps(params, ensure_ascii=False) if params is not None else None,
                 "ok" if ok else "error", message),
            )
            conn.commit()
            row = conn.execute("SELECT * FROM audit_logs WHERE id = ?", (cur.lastrowid,)).fetchone()
        finally:
            conn.close()
    except Exception as e:  # pragma: no cover - 只在磁盘异常时发生
        print(f"⚠ 审计写入失败：{e}", file=sys.stderr)
        return
    entry = _row_to_audit(row)
    for listener in list(audit_listeners):
        try:
            listener(entry)
        except Exception:
            pass


def query_audit(*, actor_type: str | None = None, action: str | None = None, target_type: str | None = None,
                target_id: str | None = None, since: str | None = None, until: str | None = None,
                page: int = 1, page_size: int = 20) -> tuple[list[dict], int]:
    where, args = [], []
    for col, val in (("actor_type", actor_type), ("target_type", target_type), ("target_id", target_id)):
        if val:
            where.append(f"{col} = ?")
            args.append(val)
    if action:
        if action.endswith(".*"):
            where.append("action LIKE ?")
            args.append(action[:-1] + "%")
        else:
            where.append("action = ?")
            args.append(action)
    if since:
        where.append("at >= ?")
        args.append(since)
    if until:
        where.append("at < ?")
        args.append(until)
    clause = ("WHERE " + " AND ".join(where)) if where else ""
    conn = connect()
    try:
        total = conn.execute(f"SELECT COUNT(*) FROM audit_logs {clause}", args).fetchone()[0]
        rows = conn.execute(
            f"SELECT * FROM audit_logs {clause} ORDER BY id DESC LIMIT ? OFFSET ?",
            [*args, page_size, (page - 1) * page_size],
        ).fetchall()
    finally:
        conn.close()
    return [_row_to_audit(r) for r in rows], total


# --------------------------------------------------------------
# 密码（scrypt，标准库）
# --------------------------------------------------------------
_N, _R, _P = 2 ** 14, 8, 1


def hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)
    digest = hashlib.scrypt(password.encode(), salt=salt, n=_N, r=_R, p=_P, dklen=32)
    b64 = lambda b: base64.b64encode(b).decode()  # noqa: E731
    return f"scrypt${_N}${_R}${_P}${b64(salt)}${b64(digest)}"


def verify_password(password: str, stored: str) -> bool:
    try:
        algo, n, r, p, salt, digest = stored.split("$")
        if algo != "scrypt":
            return False
        got = hashlib.scrypt(password.encode(), salt=base64.b64decode(salt), n=int(n), r=int(r), p=int(p),
                             dklen=len(base64.b64decode(digest)))
        return hmac.compare_digest(got, base64.b64decode(digest))
    except Exception:
        return False


# --------------------------------------------------------------
# 管理员账号
# --------------------------------------------------------------
class AdminError(ValueError):
    def __init__(self, code: str, message: str):
        super().__init__(message)
        self.code = code  # VALIDATION_ERROR | CONFLICT | NOT_FOUND


def normalize_email(email: str) -> str:
    email = (email or "").strip().lower()
    if "@" not in email or email.startswith("@") or email.endswith("@") or len(email) > 254:
        raise AdminError("VALIDATION_ERROR", "邮箱格式不正确")
    return email


def validate_password(password: str) -> None:
    if not isinstance(password, str) or not 8 <= len(password) <= 128:
        raise AdminError("VALIDATION_ERROR", "密码长度需为 8–128 个字符")


def _row_to_admin(row: sqlite3.Row) -> dict:
    return {
        "id": row["id"],
        "email": row["email"],
        "displayName": row["display_name"],
        "createdAt": row["created_at"],
        "lastLoginAt": row["last_login_at"],
        "disabled": row["disabled_at"] is not None,
        "disabledAt": row["disabled_at"],
    }


def create_admin(email: str, password: str, display_name: str | None = None) -> dict:
    email = normalize_email(email)
    validate_password(password)
    display_name = (display_name or "").strip() or email.split("@")[0]
    if len(display_name) > 40:
        raise AdminError("VALIDATION_ERROR", "显示名最多 40 个字符")
    conn = connect()
    try:
        if conn.execute("SELECT 1 FROM admins WHERE email = ?", (email,)).fetchone():
            raise AdminError("CONFLICT", f"管理员 {email} 已存在")
        admin_id = str(uuid.uuid4())
        conn.execute(
            "INSERT INTO admins (id, email, password_hash, display_name, created_at) VALUES (?, ?, ?, ?, ?)",
            (admin_id, email, hash_password(password), display_name, now_iso()),
        )
        conn.commit()
        return _row_to_admin(conn.execute("SELECT * FROM admins WHERE id = ?", (admin_id,)).fetchone())
    finally:
        conn.close()


def list_admins() -> list[dict]:
    conn = connect()
    try:
        return [_row_to_admin(r) for r in conn.execute("SELECT * FROM admins ORDER BY created_at")]
    finally:
        conn.close()


def get_admin(admin_id: str) -> Optional[dict]:
    conn = connect()
    try:
        row = conn.execute("SELECT * FROM admins WHERE id = ?", (admin_id,)).fetchone()
        return _row_to_admin(row) if row else None
    finally:
        conn.close()


def authenticate(email: str, password: str) -> Optional[dict]:
    """校验邮箱 + 密码；成功返回管理员（已停用的也返回，由调用方区分）。"""
    try:
        email = normalize_email(email)
    except AdminError:
        return None
    conn = connect()
    try:
        row = conn.execute("SELECT * FROM admins WHERE email = ?", (email,)).fetchone()
    finally:
        conn.close()
    if not row or not verify_password(password or "", row["password_hash"]):
        return None
    return _row_to_admin(row)


def check_password(admin_id: str, password: str) -> bool:
    conn = connect()
    try:
        row = conn.execute("SELECT password_hash FROM admins WHERE id = ?", (admin_id,)).fetchone()
    finally:
        conn.close()
    return bool(row) and verify_password(password or "", row["password_hash"])


def set_password(admin_id: str, password: str) -> None:
    validate_password(password)
    conn = connect()
    try:
        cur = conn.execute("UPDATE admins SET password_hash = ? WHERE id = ?", (hash_password(password), admin_id))
        if cur.rowcount == 0:
            raise AdminError("NOT_FOUND", "管理员不存在")
        conn.commit()
    finally:
        conn.close()


def find_admin_by_email(email: str) -> Optional[dict]:
    conn = connect()
    try:
        row = conn.execute("SELECT * FROM admins WHERE email = ?", (email.strip().lower(),)).fetchone()
        return _row_to_admin(row) if row else None
    finally:
        conn.close()


def update_admin(admin_id: str, *, display_name: str | None = None, disabled: bool | None = None) -> dict:
    conn = connect()
    try:
        row = conn.execute("SELECT * FROM admins WHERE id = ?", (admin_id,)).fetchone()
        if not row:
            raise AdminError("NOT_FOUND", "管理员不存在")
        if display_name is not None:
            display_name = display_name.strip()
            if not 1 <= len(display_name) <= 40:
                raise AdminError("VALIDATION_ERROR", "显示名需为 1–40 个字符")
            conn.execute("UPDATE admins SET display_name = ? WHERE id = ?", (display_name, admin_id))
        if disabled is True and row["disabled_at"] is None:
            conn.execute("UPDATE admins SET disabled_at = ? WHERE id = ?", (now_iso(), admin_id))
            conn.execute("DELETE FROM admin_sessions WHERE admin_id = ?", (admin_id,))
        elif disabled is False:
            conn.execute("UPDATE admins SET disabled_at = NULL WHERE id = ?", (admin_id,))
        conn.commit()
        return _row_to_admin(conn.execute("SELECT * FROM admins WHERE id = ?", (admin_id,)).fetchone())
    finally:
        conn.close()


# --------------------------------------------------------------
# 会话（不透明令牌，库里只存 SHA-256）
# --------------------------------------------------------------
def _token_hash(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


def create_session(admin_id: str, user_agent: str | None = None) -> tuple[str, str]:
    """返回 (token, expires_at)。"""
    token = secrets.token_urlsafe(32)
    now = datetime.now(timezone.utc)
    expires = now_iso(now + SESSION_TTL)
    conn = connect()
    try:
        conn.execute(
            """INSERT INTO admin_sessions (id, admin_id, token_hash, created_at, expires_at, last_seen_at, user_agent)
               VALUES (?, ?, ?, ?, ?, ?, ?)""",
            (str(uuid.uuid4()), admin_id, _token_hash(token), now_iso(now), expires, now_iso(now),
             (user_agent or "")[:200]),
        )
        conn.execute("UPDATE admins SET last_login_at = ? WHERE id = ?", (now_iso(now), admin_id))
        conn.commit()
    finally:
        conn.close()
    return token, expires


def resolve_session(token: str) -> Optional[dict]:
    """有效会话返回其管理员（并滑动续期）；过期、已停用或不存在返回 None。"""
    if not token:
        return None
    now = datetime.now(timezone.utc)
    conn = connect()
    try:
        row = conn.execute(
            """SELECT s.id AS sid, s.expires_at, s.last_seen_at, a.*
                 FROM admin_sessions s JOIN admins a ON a.id = s.admin_id
                WHERE s.token_hash = ?""",
            (_token_hash(token),),
        ).fetchone()
        if not row:
            return None
        if parse_iso(row["expires_at"]) <= now or row["disabled_at"] is not None:
            conn.execute("DELETE FROM admin_sessions WHERE id = ?", (row["sid"],))
            conn.commit()
            return None
        # 滑动续期：最多每分钟写一次库。
        if now - parse_iso(row["last_seen_at"]) > timedelta(minutes=1):
            conn.execute("UPDATE admin_sessions SET last_seen_at = ?, expires_at = ? WHERE id = ?",
                         (now_iso(now), now_iso(now + SESSION_TTL), row["sid"]))
            conn.commit()
        return _row_to_admin(row)
    finally:
        conn.close()


def delete_session(token: str) -> None:
    conn = connect()
    try:
        conn.execute("DELETE FROM admin_sessions WHERE token_hash = ?", (_token_hash(token),))
        conn.commit()
    finally:
        conn.close()
