"""管理控制台契约测试主体（由 verify-admin-contract.sh 在沙箱里调用）。

只通过 HTTP 访问被测服务；为了构造会话数据，直接往业务库插几条 refresh_tokens（与 seed 同一库）。
"""

from __future__ import annotations

import csv
import http.client
import io
import json
import os
import socket
import sys
import threading
import time
import traceback
import urllib.error
import urllib.request
import uuid
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import yaml
from sqlalchemy import create_engine, text

TMP = Path(sys.argv[1])
REPO = Path(__file__).resolve().parents[2]
WEB_PORT = int(os.environ["WEB_PORT"])
API_PORT = int(os.environ["HELLO_PORT_FASTAPI"])
PROXY_PORT = int(os.environ["HELLO_PROXY_PORT"])
LLM_PORT = int(os.environ["LLM_PORT"])
DRIVER = os.environ["DB_DRIVER"]
DB_URL = os.environ["DB_URL"]
BASE = f"http://127.0.0.1:{WEB_PORT}"
API = "/admin/api/v1"

TOKEN = ""
passed = 0


# ------------------------------------------------------------------ HTTP
class Resp:
    def __init__(self, status, headers, body: bytes):
        self.status, self.headers, self.raw = status, headers, body

    @property
    def json(self):
        return json.loads(self.raw.decode("utf-8"))

    @property
    def data(self):
        return self.json["data"]


def call(method, path, body=None, token=None, raw_body=None):
    # 以 /admin/、/api/ 开头的按原样访问，其余视为控制台接口的相对路径
    url = BASE + (path if path.startswith(("/admin/", "/api/")) else API + path)
    headers = {}
    data = None
    if raw_body is not None:
        data, headers["Content-Type"] = raw_body, "application/json"
    elif body is not None:
        data, headers["Content-Type"] = json.dumps(body).encode(), "application/json"
    tok = TOKEN if token is None else token
    if tok:
        headers["Authorization"] = f"Bearer {tok}"
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return Resp(r.status, r.headers, r.read())
    except urllib.error.HTTPError as e:
        return Resp(e.code, e.headers, e.read())


def get(path, **kw):
    return call("GET", path, **kw)


def expect(resp: Resp, status: int, code: str | None = None):
    body = resp.raw[:400]
    assert resp.status == status, f"HTTP {resp.status}（期望 {status}）：{body!r}"
    if resp.headers.get("Content-Type", "").startswith("application/json"):
        j = resp.json
        if status < 400:
            assert j["success"] is True and j["errorCode"] is None, j
        else:
            assert j["success"] is False and j["data"] is None and j["errorCode"] == code, j
            assert isinstance(j["message"], str) and j["message"], j
    return resp


def ok_data(resp: Resp, status: int = 200):
    return expect(resp, status).data


def all_pages(path: str, page_size: int = 100) -> list:
    items, page = [], 1
    sep = "&" if "?" in path else "?"
    while True:
        d = ok_data(get(f"{path}{sep}page={page}&pageSize={page_size}"))
        items += d["items"]
        if page >= d["totalPages"]:
            return items
        page += 1


def wait_task(task_id: str, timeout: float = 120) -> dict:
    deadline = time.time() + timeout
    while time.time() < deadline:
        t = ok_data(get(f"/tasks/{task_id}"))
        if t["status"] != "running":
            return t
        time.sleep(0.2)
    raise AssertionError(f"任务 {task_id} 超时")


class SSE:
    """最小 SSE 客户端：后台线程读事件到列表。"""

    def __init__(self, path: str):
        self.events: list[tuple[str, dict]] = []
        self.conn = http.client.HTTPConnection("127.0.0.1", WEB_PORT, timeout=30)
        self.conn.request("GET", API + path, headers={"Authorization": f"Bearer {TOKEN}", "Accept": "text/event-stream"})
        self.resp = self.conn.getresponse()
        assert self.resp.status == 200, self.resp.status
        assert self.resp.getheader("Content-Type", "").startswith("text/event-stream")
        self.thread = threading.Thread(target=self._read, daemon=True)
        self.thread.start()

    def _read(self):
        event, data = None, []
        try:
            while True:
                line = self.resp.fp.readline()
                if not line:
                    return
                line = line.decode("utf-8").rstrip("\n")
                if line.startswith("event:"):
                    event = line[6:].strip()
                elif line.startswith("data:"):
                    data.append(line[5:].strip())
                elif line == "" and event:
                    self.events.append((event, json.loads("\n".join(data)) if data else {}))
                    event, data = None, []
        except Exception:
            return

    def wait_for(self, pred, timeout=10.0):
        deadline = time.time() + timeout
        while time.time() < deadline:
            for e in list(self.events):
                if pred(*e):
                    return e
            time.sleep(0.05)
        raise AssertionError(f"没等到期望的事件，已收到：{[e[0] for e in self.events]}")

    def close(self):
        try:
            self.conn.sock.shutdown(socket.SHUT_RDWR)
        except Exception:
            pass
        self.conn.close()


# ------------------------------------------------------------------ 假 LLM
llm_seen: list[dict] = []
llm_mode = {"status": 200}


class FakeLLM(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_POST(self):
        n = int(self.headers.get("Content-Length", "0"))
        body = json.loads(self.rfile.read(n) or b"{}")
        llm_seen.append({"path": self.path, "headers": dict(self.headers), "body": body})
        if llm_mode["status"] != 200:
            raw = b'{"error":"bad key"}'
            self.send_response(llm_mode["status"])
        else:
            raw = json.dumps({"choices": [{"message": {"content": "pong"}}], "usage": {"total_tokens": 7}}).encode()
            self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)


threading.Thread(target=ThreadingHTTPServer(("127.0.0.1", LLM_PORT), FakeLLM).serve_forever, daemon=True).start()


# ------------------------------------------------------------------ 用例
CASES = []


def case(name):
    def deco(fn):
        CASES.append((name, fn))
        return fn
    return deco


def audit(**filters) -> list[dict]:
    q = "&".join(f"{k}={v}" for k, v in filters.items())
    return ok_data(get(f"/audit-logs?pageSize=100&{q}"))["items"]


ctx: dict = {}


@case("服务就绪、未登录 401、未知接口 404")
def _():
    for _ in range(150):
        try:
            if get("/api/snapshot").status == 200:
                break
        except Exception:
            pass
        time.sleep(0.1)
    else:
        raise AssertionError("hello web 未就绪")
    expect(get("/auth/me", token=""), 401, "UNAUTHORIZED")
    expect(get("/auth/me", token="not-a-token"), 401, "UNAUTHORIZED")
    expect(get("/users", token=""), 401, "UNAUTHORIZED")
    expect(get("/no-such-endpoint", token=""), 404, "NOT_FOUND")
    r = get("/admin/")
    assert r.status == 200 and b"<html" in r.raw.lower()


@case("登录：校验、错误密码、成功、限流")
def _():
    global TOKEN
    r = expect(call("POST", "/auth/login", {"email": "root@admin.test"}, token=""), 422, "VALIDATION_ERROR")
    assert any(d["field"] == "password" for d in r.json["details"]), r.json
    expect(call("POST", "/auth/login", raw_body=b"{bad json", token=""), 422, "VALIDATION_ERROR")
    expect(call("POST", "/auth/login", {"email": "root@admin.test", "password": "wrong"}, token=""), 401, "UNAUTHORIZED")
    d = ok_data(call("POST", "/auth/login", {"email": "ROOT@admin.test", "password": "contract-pass-1"}, token=""))
    assert d["token"] and d["expiresAt"] and d["admin"]["email"] == "root@admin.test"
    assert d["admin"]["displayName"] == "根管理员" and d["admin"]["lastLoginAt"]
    TOKEN = d["token"]
    me = ok_data(get("/auth/me"))
    assert me["email"] == "root@admin.test" and me["disabled"] is False
    for _ in range(5):
        expect(call("POST", "/auth/login", {"email": "nobody@admin.test", "password": "x"}, token=""), 401, "UNAUTHORIZED")
    expect(call("POST", "/auth/login", {"email": "nobody@admin.test", "password": "x"}, token=""), 429, "RATE_LIMITED")
    fails = audit(action="auth.login")
    assert any(a["result"] == "error" for a in fails) and any(a["result"] == "ok" for a in fails)


@case("管理员：添加、重复、停用即失效、不能停用自己、改密")
def _():
    global TOKEN
    created = ok_data(call("POST", "/admins", {"email": "ops@admin.test", "password": "ops-pass-1"}), 201)
    assert created["displayName"] == "ops" and created["disabled"] is False
    expect(call("POST", "/admins", {"email": "ops@admin.test", "password": "ops-pass-1"}), 409, "CONFLICT")
    expect(call("POST", "/admins", {"email": "short@admin.test", "password": "123"}), 422, "VALIDATION_ERROR")
    expect(call("POST", "/admins", {"email": "bad-email", "password": "12345678"}), 422, "VALIDATION_ERROR")
    ops_token = ok_data(call("POST", "/auth/login", {"email": "ops@admin.test", "password": "ops-pass-1"}, token=""))["token"]
    assert len(ok_data(get("/admins", token=ops_token))) == 2
    me = ok_data(get("/auth/me"))
    expect(call("PATCH", f"/admins/{me['id']}", {"disabled": True}), 409, "CONFLICT")
    d = ok_data(call("PATCH", f"/admins/{created['id']}", {"disabled": True, "displayName": "运维"}))
    assert d["disabled"] is True and d["displayName"] == "运维"
    expect(get("/auth/me", token=ops_token), 401, "UNAUTHORIZED")
    expect(call("POST", "/auth/login", {"email": "ops@admin.test", "password": "ops-pass-1"}, token=""), 403, "FORBIDDEN")
    ok_data(call("PATCH", f"/admins/{created['id']}", {"disabled": False}))
    ok_data(call("POST", "/auth/login", {"email": "ops@admin.test", "password": "ops-pass-1"}, token=""))
    expect(call("PATCH", f"/admins/{uuid.uuid4()}", {"disabled": True}), 404, "NOT_FOUND")
    # 改密：另一个会话被踢下线，当前会话保留
    other = ok_data(call("POST", "/auth/login", {"email": "root@admin.test", "password": "contract-pass-1"}, token=""))["token"]
    expect(call("POST", "/auth/password", {"currentPassword": "nope", "newPassword": "contract-pass-2"}), 422, "VALIDATION_ERROR")
    ok_data(call("POST", "/auth/password", {"currentPassword": "contract-pass-1", "newPassword": "contract-pass-2"}))
    expect(get("/auth/me", token=other), 401, "UNAUTHORIZED")
    ok_data(get("/auth/me"))
    expect(call("POST", "/auth/login", {"email": "root@admin.test", "password": "contract-pass-1"}, token=""), 401, "UNAUTHORIZED")
    actions = {a["action"] for a in audit(targetType="admin")}
    assert {"admin.create", "admin.disable", "admin.enable", "admin.password"} <= actions, actions
    assert any(a["actorType"] == "cli" and a["action"] == "admin.create" for a in audit(actorType="cli"))


@case("数据库：状态、重置确认、重置+播种任务、播种互斥、init 幂等、连接测试")
def _():
    st = ok_data(get("/database"))
    assert st["driver"] == DRIVER and st["source"] == "env" and st["reachable"] is True, st
    expect(call("POST", "/database/reset", {"confirm": "wrong-name"}), 422, "VALIDATION_ERROR")
    expect(call("POST", "/database/reset", {}), 422, "VALIDATION_ERROR")
    task = ok_data(call("POST", "/database/reset", {"confirm": st["name"], "seed": True}), 202)
    assert task["status"] == "running" and task["kind"] == "database.reset"
    done = wait_task(task["id"])
    assert done["status"] == "succeeded", done
    assert any("重置" in line for line in done["log"]), done["log"]
    rows = {t["name"]: t["rows"] for t in done["result"]["tables"]}
    assert rows["users"] > 0 and rows["capsules"] > 0 and rows["favorites"] > 0, rows
    st = ok_data(get("/database"))
    assert st["schemaPresent"] is True and {t["name"] for t in st["tables"]} >= {"users", "capsules", "favorites"}
    t1 = ok_data(call("POST", "/database/seed", {"force": True}), 202)
    r2 = call("POST", "/database/seed", {})
    if r2.status == 409:
        expect(r2, 409, "CONFLICT")
    else:
        assert ok_data(get(f"/tasks/{t1['id']}"))["status"] != "running"
        wait_task(r2.data["id"])
    assert wait_task(t1["id"])["status"] == "succeeded"
    init = wait_task(ok_data(call("POST", "/database/init"), 202)["id"])
    assert init["status"] == "succeeded" and any("已存在" in l for l in init["log"]), init
    assert any(t["id"] == task["id"] for t in ok_data(get("/tasks")))
    expect(get(f"/tasks/{uuid.uuid4()}"), 404, "NOT_FOUND")
    bad = ok_data(call("POST", "/database/test-connection", {"driver": "sqlite", "sqlitePath": "/nonexistent/x.db"}))
    assert bad["ok"] is False and bad["error"], bad
    expect(call("POST", "/database/test-connection", {"pgPort": 0}), 422, "VALIDATION_ERROR")
    acts = [a["action"] for a in audit(targetType="task")]
    assert "database.reset" in acts and "database.seed" in acts and "database.init" in acts, acts


@case("总览与统计：口径自洽")
def _():
    ov = ok_data(get("/overview"))
    b = ov["business"]
    assert b and ov["businessError"] is None, ov
    users = ok_data(get("/users?pageSize=1"))["total"]
    caps = ok_data(get("/capsules?pageSize=1"))["total"]
    sealed = ok_data(get("/capsules?status=sealed&pageSize=1"))["total"]
    assert b["users"] == users and b["capsules"] == caps and b["sealed"] == sealed
    assert b["sealed"] + b["opened"] == b["capsules"]
    assert b["inPlaza"] == ok_data(get("/capsules?inPlaza=true&pageSize=1"))["total"]
    assert ov["system"]["services"]["total"] >= 20 and ov["system"]["database"]["reachable"] is True
    assert set(ov["llm24h"]) >= {"calls", "ok", "errors", "successRate", "p50Ms", "p95Ms", "tokens"}
    assert ov["timezone"][0] in "+-"
    tr = ok_data(get("/stats/trends?days=7"))["days"]
    assert len(tr) == 7
    dates = [datetime.strptime(p["date"], "%Y-%m-%d") for p in tr]
    assert all((b2 - a2).days == 1 for a2, b2 in zip(dates, dates[1:]))
    year = ok_data(get("/stats/trends?days=365"))["days"]
    assert sum(p["capsules"] for p in year) <= caps and sum(p["users"] for p in year) <= users
    expect(get("/stats/trends?days=0"), 422, "VALIDATION_ERROR")
    up = ok_data(get("/stats/upcoming-openings?days=30"))
    assert len(up["days"]) == 30
    tz = timezone(timedelta(hours=int(up["timezone"][:3]), minutes=int(up["timezone"][0] + up["timezone"][4:])))
    midnight = datetime.now(tz).replace(hour=0, minute=0, second=0, microsecond=0)
    horizon = midnight + timedelta(days=30)
    sealed_items = all_pages("/capsules?status=sealed")
    want = sum(1 for c in sealed_items if datetime.fromisoformat(c["openAt"].replace("Z", "+00:00")) < horizon)
    assert sum(d["count"] for d in up["days"]) == want, (up["days"], want)
    top = ok_data(get("/stats/top-capsules?limit=3"))
    assert len(top) == min(3, caps)
    assert all(a["favoriteCount"] >= b2["favoriteCount"] for a, b2 in zip(top, top[1:]))


@case("用户：列表、分页、搜索（字面量）、排序、详情、子资源、422/404")
def _():
    d = ok_data(get("/users?pageSize=2"))
    assert len(d["items"]) == 2 and d["page"] == 1 and d["pageSize"] == 2
    assert d["totalPages"] == (d["total"] + 1) // 2
    users = all_pages("/users")
    assert len(users) == d["total"]
    nick = users[0]["nickname"]
    found = ok_data(get(f"/users?q={urllib.request.quote(nick[1:])}"))["items"]
    assert any(u["id"] == users[0]["id"] for u in found)
    for lit in ("%", "_"):
        hits = ok_data(get(f"/users?q={urllib.request.quote(lit)}"))["items"]
        assert all(lit in u["email"] or lit in u["nickname"] for u in hits), hits
    by_caps = ok_data(get("/users?sort=capsuleCount&order=desc&pageSize=100"))["items"]
    assert all(a["capsuleCount"] >= b["capsuleCount"] for a, b in zip(by_caps, by_caps[1:]))
    expect(get("/users?sort=password"), 422, "VALIDATION_ERROR")
    expect(get("/users?pageSize=101"), 422, "VALIDATION_ERROR")
    rich = max(users, key=lambda u: (u["capsuleCount"], u["favoriteCount"]))
    det = ok_data(get(f"/users/{rich['id']}"))
    assert det["stats"]["capsules"] == rich["capsuleCount"]
    assert det["stats"]["sealed"] + det["stats"]["opened"] == det["stats"]["capsules"]
    assert det["stats"]["favoritesGiven"] == rich["favoriteCount"]
    assert ok_data(get(f"/users/{rich['id']}/capsules"))["total"] == rich["capsuleCount"]
    assert ok_data(get(f"/users/{rich['id']}/favorites"))["total"] == rich["favoriteCount"]
    assert ok_data(get(f"/users/{rich['id'].replace('-', '').upper()}"))["id"] == rich["id"]  # UUID 格式宽容
    expect(get("/users/not-a-uuid"), 422, "VALIDATION_ERROR")
    expect(get(f"/users/{uuid.uuid4()}"), 404, "NOT_FOUND")
    expect(get(f"/users/{uuid.uuid4()}/capsules"), 404, "NOT_FOUND")
    ctx["users"] = users


def _insert_tokens(user_id: str) -> None:
    url = DB_URL.replace("postgresql://", "postgresql+psycopg://", 1) if DB_URL.startswith("postgresql://") else DB_URL
    eng = create_engine(url)
    now = datetime.now(timezone.utc)
    pg = DRIVER != "sqlite"

    def idv(u: uuid.UUID):
        return str(u) if pg else u.hex

    def ts(dt):
        return dt if pg else dt.isoformat()

    raw_user = user_id if pg else uuid.UUID(user_id).hex
    with eng.begin() as conn:
        for expires in (now + timedelta(days=7), now - timedelta(days=1)):
            conn.execute(text("""INSERT INTO refresh_tokens (id, user_id, token_hash, family_id, expires_at, created_at)
                                 VALUES (:id, :uid, :h, :f, :e, :c)"""),
                         {"id": idv(uuid.uuid4()), "uid": raw_user, "h": uuid.uuid4().hex, "f": idv(uuid.uuid4()),
                          "e": ts(expires), "c": ts(now)})
    eng.dispose()


@case("用户：会话列表与吊销")
def _():
    u = ctx["users"][1]
    _insert_tokens(u["id"])
    s = ok_data(get(f"/users/{u['id']}/sessions"))
    assert s["total"] == 2 and sorted(x["active"] for x in s["items"]) == [False, True], s
    assert ok_data(get(f"/users/{u['id']}"))["activeSessionCount"] == 1
    r = expect(call("POST", f"/users/{u['id']}/revoke-sessions"), 200)
    assert r.data["revoked"] == 2 and "access token" in r.json["message"]
    s = ok_data(get(f"/users/{u['id']}/sessions"))
    assert all(x["revokedAt"] and not x["active"] for x in s["items"])
    assert ok_data(call("POST", f"/users/{u['id']}/revoke-sessions"))["revoked"] == 0
    assert audit(action="user.revoke_sessions")[0]["targetId"] == u["id"]


@case("胶囊：筛选、搜索、详情（未开启记审计）、收藏者")
def _():
    sealed = ok_data(get("/capsules?status=sealed&pageSize=100"))["items"]
    opened = ok_data(get("/capsules?status=opened&pageSize=100"))["items"]
    assert sealed and opened, "种子数据应同时有未开启与已开启的胶囊"
    assert all(not c["isOpened"] for c in sealed) and all(c["isOpened"] for c in opened)
    hidden = ok_data(get("/capsules?inPlaza=false&pageSize=100"))["items"]
    assert all(not c["inPlaza"] for c in hidden)
    c0 = sealed[0]
    by_code = ok_data(get(f"/capsules?q={c0['code'].lower()}"))["items"]
    assert [c["id"] for c in by_code] == [c0["id"]]
    assert ok_data(get("/capsules?q=%25%25%25"))["total"] == 0
    owner = c0["owner"]["id"]
    mine = all_pages(f"/capsules?ownerId={owner}")
    assert mine and all(c["owner"]["id"] == owner for c in mine)
    by_open = ok_data(get("/capsules?sort=openAt&order=asc&pageSize=100"))["items"]
    assert [c["openAt"] for c in by_open] == sorted(c["openAt"] for c in by_open)
    before = len(audit(action="capsule.view_sealed"))
    det = ok_data(get(f"/capsules/{c0['id']}"))
    assert det["content"] and len(det["content"]) == det["contentLength"] and det["isOpened"] is False
    after = audit(action="capsule.view_sealed")
    assert len(after) == before + 1 and after[0]["targetId"] == c0["id"] and after[0]["actorType"] == "admin"
    ok_data(get(f"/capsules/{opened[0]['id']}"))
    assert len(audit(action="capsule.view_sealed")) == before + 1, "查看已开启胶囊不应记 view_sealed"
    fav = max(sealed + opened, key=lambda c: c["favoriteCount"])
    favs = ok_data(get(f"/capsules/{fav['id']}/favorites?pageSize=100"))
    assert favs["total"] == fav["favoriteCount"] > 0
    expect(get("/capsules?status=open"), 422, "VALIDATION_ERROR")
    expect(get(f"/capsules/{uuid.uuid4()}"), 404, "NOT_FOUND")
    expect(get("/capsules/123"), 422, "VALIDATION_ERROR")
    ctx.update(sealed=sealed, opened=opened, fav=fav)


@case("胶囊：移出/恢复广场、批量、删除维护收藏计数")
def _():
    c1, c2 = ctx["opened"][0], ctx["sealed"][0]
    d = ok_data(call("PATCH", f"/capsules/{c1['id']}", {"inPlaza": False}))
    assert d["inPlaza"] is False
    assert c1["id"] in [c["id"] for c in all_pages("/capsules?inPlaza=false")]
    assert ok_data(call("PATCH", f"/capsules/{c1['id']}", {"inPlaza": True}))["inPlaza"] is True
    expect(call("PATCH", f"/capsules/{c1['id']}", {"inPlaza": True, "title": "x"}), 422, "VALIDATION_ERROR")
    expect(call("PATCH", f"/capsules/{c1['id']}", {"content": "改内容"}), 422, "VALIDATION_ERROR")
    ghost = str(uuid.uuid4())
    r = ok_data(call("POST", "/capsules/batch", {"ids": [c1["id"], c2["id"], ghost, "bad"], "action": "hide"}))
    assert r["affected"] == 2 and r["notFound"] == [ghost] and r["invalid"] == ["bad"], r
    assert ok_data(get(f"/capsules/{c2['id']}"))["inPlaza"] is False
    assert ok_data(call("POST", "/capsules/batch", {"ids": [c1["id"], c2["id"]], "action": "show"}))["affected"] == 2
    expect(call("POST", "/capsules/batch", {"ids": [], "action": "hide"}), 422, "VALIDATION_ERROR")
    expect(call("POST", "/capsules/batch", {"ids": [c1["id"]], "action": "edit"}), 422, "VALIDATION_ERROR")
    hides = audit(action="capsule.hide")
    assert sum(1 for a in hides if a["params"] and a["params"].get("batch")) >= 2
    fav = ctx["fav"]
    rows0 = {t["name"]: t["rows"] for t in ok_data(get("/database"))["tables"]}
    res = ok_data(call("DELETE", f"/capsules/{fav['id']}"))
    assert res["deletedFavorites"] == fav["favoriteCount"]
    expect(get(f"/capsules/{fav['id']}"), 404, "NOT_FOUND")
    expect(call("DELETE", f"/capsules/{fav['id']}"), 404, "NOT_FOUND")
    rows1 = {t["name"]: t["rows"] for t in ok_data(get("/database"))["tables"]}
    assert rows1["favorites"] == rows0["favorites"] - fav["favoriteCount"]
    assert rows1["capsules"] == rows0["capsules"] - 1
    assert audit(action="capsule.delete")[0]["targetId"] == fav["id"]


@case("用户：删除级联并维护他人胶囊的收藏计数")
def _():
    users = all_pages("/users")
    victim = max(users, key=lambda u: (u["favoriteCount"] > 0 and u["capsuleCount"] > 0, u["favoriteCount"]))
    assert victim["favoriteCount"] > 0, "需要一个收藏过胶囊的用户"
    favs = all_pages(f"/users/{victim['id']}/favorites")
    others = {c["id"]: c["favoriteCount"] for c in favs if c["owner"]["id"] != victim["id"]}
    own = [c["id"] for c in all_pages(f"/users/{victim['id']}/capsules")]
    rows0 = {t["name"]: t["rows"] for t in ok_data(get("/database"))["tables"]}
    res = ok_data(call("DELETE", f"/users/{victim['id']}"))
    assert res["deletedCapsules"] == len(own), res
    expect(get(f"/users/{victim['id']}"), 404, "NOT_FOUND")
    for cid in own:
        expect(get(f"/capsules/{cid}"), 404, "NOT_FOUND")
    for cid, n in others.items():
        assert ok_data(get(f"/capsules/{cid}"))["favoriteCount"] == n - 1, cid
    rows1 = {t["name"]: t["rows"] for t in ok_data(get("/database"))["tables"]}
    assert rows1["users"] == rows0["users"] - 1
    assert rows1["favorites"] == rows0["favorites"] - res["deletedFavorites"]
    a = audit(action="user.delete")[0]
    assert a["targetId"] == victim["id"] and a["targetLabel"] == victim["email"]


@case("导出 CSV：BOM、表头、行数与筛选一致")
def _():
    r = get("/exports/users.csv")
    assert r.status == 200 and r.headers["Content-Type"].startswith("text/csv")
    assert "attachment" in r.headers.get("Content-Disposition", "")
    text_ = r.raw.decode("utf-8")
    assert text_.startswith("﻿")
    rows = list(csv.reader(io.StringIO(text_[1:])))
    assert rows[0][:2] == ["id", "email"] and len(rows) - 1 == ok_data(get("/users?pageSize=1"))["total"]
    r = get("/exports/capsules.csv?status=sealed")
    rows = list(csv.reader(io.StringIO(r.raw.decode("utf-8")[1:])))
    assert len(rows) - 1 == ok_data(get("/capsules?status=sealed&pageSize=1"))["total"]
    assert all(row[rows[0].index("isOpened")] == "False" for row in rows[1:])
    expect(get("/exports/capsules.csv?status=bad"), 422, "VALIDATION_ERROR")
    assert {"export.users", "export.capsules"} <= {a["action"] for a in audit(targetType="export")}


@case("服务：列表、启停、原生端 409、日志、日志流、代理、事件流")
def _():
    svcs = {s["name"]: s for s in ok_data(get("/services"))}
    assert svcs["fastapi"]["port"] == API_PORT and svcs["fastapi"]["manageable"] is True
    assert svcs["ios"]["manageable"] is False and svcs["ios"]["port"] is None
    events = SSE("/events")
    events.wait_for(lambda e, d: e == "ready")
    r = ok_data(call("POST", "/services/fastapi/start"))
    assert r["ready"] is True and r["port"] == API_PORT
    events.wait_for(lambda e, d: e == "service.status" and d["name"] == "fastapi" and d["to"] == "ready")
    events.wait_for(lambda e, d: e == "audit.created" and d["action"] == "service.start")
    assert ok_data(call("POST", "/services/fastapi/start"))["already"] is True
    det = ok_data(get("/services/fastapi"))
    assert det["status"] == "ready" and det["health"]["ok"] is True and det["health"]["version"] == "test"
    assert det["logFile"] == "data/logs/fastapi.log" and det["logSizeBytes"] > 0
    expect(call("POST", "/services/ios/start"), 409, "CONFLICT")
    expect(call("POST", "/services/no-such/start"), 404, "NOT_FOUND")
    expect(call("POST", "/services/fastapi/explode"), 422, "VALIDATION_ERROR")
    expect(get("/services/no-such"), 404, "NOT_FOUND")
    logs = ok_data(get("/services/fastapi/logs?lines=50"))
    assert "=== start at" in logs["content"] and logs["lines"] == 50
    expect(get("/services/fastapi/logs?lines=5"), 422, "VALIDATION_ERROR")
    stream = SSE("/services/fastapi/logs/stream?lines=20")
    stream.wait_for(lambda e, d: e == "snapshot" and "=== start at" in d["content"])
    with open(TMP / "data" / "logs" / "fastapi.log", "a") as f:
        f.write("contract-log-marker\n")
    stream.wait_for(lambda e, d: e == "append" and "contract-log-marker" in d["text"])
    ok_data(call("DELETE", "/services/fastapi/logs"))
    stream.wait_for(lambda e, d: e == "truncate")
    stream.close()
    assert ok_data(get("/services/fastapi/logs"))["content"] == ""
    pid = ok_data(get("/services/fastapi"))["pid"]
    assert ok_data(call("POST", "/services/fastapi/restart"))["pid"] != pid
    px = ok_data(call("PUT", "/proxy", {"target": "fastapi"}))
    assert px["target"] == "fastapi" and px["ok"] is True and px["port"] == PROXY_PORT
    events.wait_for(lambda e, d: e == "proxy.status" and d["target"] == "fastapi")
    assert ok_data(get("/proxy"))["ok"] is True
    expect(call("PUT", "/proxy", {"target": "react"}), 404, "NOT_FOUND")
    ok_data(call("POST", "/services/fastapi/stop"))
    events.wait_for(lambda e, d: e == "service.status" and d["name"] == "fastapi" and d["to"] == "stopped")
    task = ok_data(call("POST", "/services/restart-all"), 202)
    assert wait_task(task["id"])["status"] == "succeeded"
    events.wait_for(lambda e, d: e == "task.done" and d["id"] == task["id"])
    ok_data(call("POST", "/services/fastapi/start"))
    bulk = ok_data(call("POST", "/services/stop-all"))
    assert bulk["message"] == "已停止 1 个"
    events.close()
    acts = {a["action"] for a in audit(targetType="service")}
    assert {"service.start", "service.stop", "service.restart", "service.clear_log"} <= acts, acts
    assert audit(action="proxy.switch")[0]["actorType"] == "admin"


@case("hello-ui 老接口的操作也记审计（来源 hello-ui）")
def _():
    r = get("/api/snapshot")
    assert r.status == 200 and r.json["ok"] is True
    req = urllib.request.Request(BASE + "/api/stop/fastapi", data=b"{}", method="POST")
    with urllib.request.urlopen(req, timeout=30) as resp:
        assert json.loads(resp.read())["ok"] is True
    a = audit(actorType="hello-ui")
    assert a and a[0]["action"] == "service.stop" and a[0]["targetId"] == "fastapi"


@case("配置：读取不泄密、保存、校验、需重启提示、LLM 连通测试")
def _():
    cfg = ok_data(get("/config"))
    raw = json.dumps(cfg)
    assert "secret" not in raw and cfg["database"]["pgPassConfigured"] is True
    assert set(cfg["envOverrides"]) == {"DB_DRIVER", "DB_URL"}
    ok_data(call("POST", "/services/fastapi/start"))
    saved = ok_data(call("PUT", "/config/llm", {"enabled": True, "baseUrl": f"http://127.0.0.1:{LLM_PORT}/v1",
                                                "model": "fake-model", "apiKey": "sk-contract", "userAgent": "contract-ua"}))
    assert saved["config"]["llm"]["apiKeyConfigured"] is True and "sk-contract" not in json.dumps(saved)
    assert saved["restartRequired"] == ["fastapi"]
    expect(call("PUT", "/config/llm", {"timeoutMs": 10}), 422, "VALIDATION_ERROR")
    expect(call("PUT", "/config/llm", {"apiKeyX": "1"}), 422, "VALIDATION_ERROR")
    t = ok_data(call("POST", "/config/llm/test"))
    assert t["ok"] is True and t["tokens"] == 7 and t["reply"] == "pong" and t["status"] == 200, t
    seen = llm_seen[-1]
    assert seen["path"] == "/v1/chat/completions" and seen["body"]["model"] == "fake-model"
    h = {k.lower(): v for k, v in seen["headers"].items()}
    assert h["authorization"] == "Bearer sk-contract" and h["user-agent"] == "contract-ua" and h["x-opencode-session"]
    llm_mode["status"] = 401
    t = ok_data(call("POST", "/config/llm/test"))
    assert t["ok"] is False and t["status"] == 401 and "401" in t["error"]
    llm_mode["status"] = 200
    assert ok_data(call("PUT", "/config/llm", {"clearApiKey": True}))["config"]["llm"]["apiKeyConfigured"] is False
    d = ok_data(call("PUT", "/config/database", {"pgHost": "db.example", "pgPort": 6543}))
    assert d["config"]["database"]["pgHost"] == "db.example" and d["config"]["database"]["pgPort"] == 6543
    assert ok_data(call("PUT", "/config/database", {"clearPgPass": True}))["config"]["database"]["pgPassConfigured"] is False
    expect(call("PUT", "/config/database", {"driver": "mysql"}), 422, "VALIDATION_ERROR")
    expect(call("PUT", "/config/database", {"pgPort": 70000}), 422, "VALIDATION_ERROR")
    ok_data(call("POST", "/services/fastapi/stop"))
    keyed = [a for a in audit(action="config.llm") if "api_key" in (a["params"] or {})]
    assert keyed and all(a["params"]["api_key"] == "***" for a in keyed), keyed
    assert "sk-contract" not in json.dumps(audit(action="config.*"))
    assert {"config.llm", "config.database", "config.llm_test"} <= {x["action"] for x in audit(action="config.*")}


@case("日志：审计筛选与分页、LLM 统计解析各后端日志")
def _():
    page1 = ok_data(get("/audit-logs?pageSize=5"))
    assert len(page1["items"]) == 5 and page1["total"] > 5
    ids = [a["id"] for a in page1["items"]]
    assert ids == sorted(ids, reverse=True)
    page2 = ok_data(get("/audit-logs?pageSize=5&page=2"))
    assert page2["items"][0]["id"] < ids[-1]
    assert all(a["action"].startswith("capsule.") for a in audit(action="capsule.*"))
    future = (datetime.now(timezone.utc) + timedelta(days=1)).isoformat()
    assert ok_data(get(f"/audit-logs?since={urllib.request.quote(future)}"))["total"] == 0
    expect(get("/audit-logs?since=yesterday"), 422, "VALIDATION_ERROR")
    expect(get("/audit-logs?actorType=robot"), 422, "VALIDATION_ERROR")
    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z"
    with open(TMP / "data" / "logs" / "gin.log", "a") as f:
        f.write(f"{now} INFO LLM request  model=m-gin url=http://x/v1/chat/completions\n")
        f.write(f"{now} INFO LLM response model=m-gin elapsed_ms=120 tokens=30\n")
        f.write(f"{now} WARN LLM error    model=m-gin elapsed_ms=50 status=429 detail=too many\n")
        f.write("LLM error    model=m-gin elapsed_ms=80 error=timed out (will retry)\n")
    deadline = time.time() + 8
    while time.time() < deadline:
        s = ok_data(get("/llm/stats?service=gin"))
        if s["totals"]["calls"] >= 3:
            break
        time.sleep(0.3)
    t = s["totals"]
    assert t["calls"] == 3 and t["ok"] == 1 and t["errors"] == 2 and t["tokens"] == 30, s
    assert t["successRate"] == round(1 / 3, 4) and t["p50Ms"] == 80
    assert s["byModel"][0]["model"] == "m-gin"
    errs = ok_data(get("/llm/calls?service=gin&kind=error"))
    assert errs["total"] == 2
    assert {e["status"] for e in errs["items"]} == {429, None}
    assert any(e["error"] == "timed out" for e in errs["items"])
    assert ok_data(get("/overview"))["llm24h"]["calls"] >= 3


@case("OpenAPI 与 spec/admin/openapi.yaml 一致（路径 + 方法）")
def _():
    live = json.loads(urllib.request.urlopen(BASE + API + "/openapi.json", timeout=10).read())
    spec = yaml.safe_load((REPO / "spec" / "admin" / "openapi.yaml").read_text())
    def ops_of(doc, prefix=""):
        return {(m.upper(), prefix + p) for p, item in doc["paths"].items() for m in item
                if m in ("get", "post", "put", "patch", "delete")}
    servers = spec.get("servers", [{}])[0].get("url", "")
    live_ops = ops_of(live)
    spec_ops = ops_of(spec, servers if servers.startswith("/") else "")
    assert live_ops == spec_ops, {"实现多出": sorted(live_ops - spec_ops), "spec 多出": sorted(spec_ops - live_ops)}


@case("退出登录后令牌失效")
def _():
    ok_data(call("POST", "/auth/logout"))
    expect(get("/auth/me"), 401, "UNAUTHORIZED")


def main() -> int:
    global passed
    for name, fn in CASES:
        try:
            fn()
        except Exception:
            print(f"  ✗ {name}")
            traceback.print_exc()
            print(f"\nverify-admin-contract（{DRIVER}）：{passed}/{len(CASES)} 组通过，在上面这组失败")
            return 1
        passed += 1
        print(f"  ✓ {name}")
    print(f"verify-admin-contract（{DRIVER}）：{passed}/{len(CASES)} 组全部通过")
    return 0


if __name__ == "__main__":
    sys.exit(main())
