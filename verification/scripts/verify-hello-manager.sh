#!/usr/bin/env bash
# hello 开发管理器回归测试：命令行 + hello-ui 老接口（:9090 的 `/`、`/spec/styles/*.css`、`/api/*`）。
#
# 用 HELLO_ROOT / HELLO_PORT_FASTAPI / HELLO_PROXY_PORT 把 hello 指向临时沙箱，
# 沙箱里只有一个假的 fastapi（标准库 HTTP 服务，只回 /api/v1/health），不碰真实的 data/ 与服务。
# 管理控制台（docs/06-admin-console.md）改造 `hello web` 的每一步都必须让本脚本通过。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
HELLO="${ROOT}/scripts/hello"
TMP="$(mktemp -d)"
WEB_PID=""

read -r API_PORT PROXY_PORT WEB_PORT < <(python3 - <<'PY'
import socket
socks = []
for _ in range(3):
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    socks.append(s)
print(*[s.getsockname()[1] for s in socks])
for s in socks:
    s.close()
PY
)

export HELLO_ROOT="${TMP}"
export HELLO_PORT_FASTAPI="${API_PORT}"
export HELLO_PROXY_PORT="${PROXY_PORT}"
export HELLO_START_WAIT_SECONDS=5
export NO_COLOR=1
export WEB_PORT

kill_port() {
  local pids
  pids="$(lsof -ti "TCP:$1" -sTCP:LISTEN 2>/dev/null || true)"
  [[ -n "${pids}" ]] && kill ${pids} >/dev/null 2>&1 || true
}

cleanup() {
  if [[ -n "${WEB_PID}" ]]; then
    kill "${WEB_PID}" >/dev/null 2>&1 || true
    wait "${WEB_PID}" >/dev/null 2>&1 || true
  fi
  "${HELLO}" stop fastapi >/dev/null 2>&1 || true
  kill_port "${API_PORT}"
  kill_port "${PROXY_PORT}"
  rm -rf "${TMP}"
}
trap cleanup EXIT

# ---------- 沙箱 ----------
mkdir -p "${TMP}/backends/fastapi" "${TMP}/data"
cat > "${TMP}/fake_backend.py" <<'PY'
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(os.environ["HELLO_PORT_FASTAPI"])

class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def do_GET(self):
        if self.path == "/api/v1/health":
            raw = json.dumps({"success": True, "data": {
                "status": "ok", "service": "hellotime-pro", "version": "test", "uptimeSeconds": 1,
                "stack": {"summary": "dummy", "items": [{"role": "framework", "name": "Dummy", "version": "1"}]},
            }}).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)
            return
        self.send_response(404)
        self.end_headers()

print("fake fastapi listening", PORT, flush=True)
ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
PY
cat > "${TMP}/backends/fastapi/run" <<SH
#!/usr/bin/env bash
exec python3 "${TMP}/fake_backend.py"
SH
chmod +x "${TMP}/backends/fastapi/run"

python3 - "${TMP}/data/.hello-state.json" <<'PY'
import json, sys
from pathlib import Path
Path(sys.argv[1]).write_text(json.dumps({
    "processes": {}, "proxy_target": None, "proxy_pid": None, "db_driver": "postgres",
    "db_config": {"pg_host": "127.0.0.1", "pg_port": 5432, "pg_db": "hellotime_pro",
                  "pg_user": "tester", "pg_pass": "secret", "sqlite_path": "data/sqlite/hellotime.db"},
    "llm_config": {"enabled": False, "provider": "openai", "base_url": "https://api.openai.com/v1",
                   "api_key": "sk-test", "model": "test-model", "timeout_ms": 30000},
}, indent=2))
PY

# ---------- 命令行 ----------
OUT="${TMP}/cli.out"
expect() {  # expect <期望退出码|*> <期望输出片段> -- <hello 参数...>
  local want_code="$1" want_text="$2"; shift 3
  local code=0
  "${HELLO}" "$@" >"${OUT}" 2>&1 || code=$?
  if { [[ "${want_code}" != "*" ]] && [[ "${code}" != "${want_code}" ]]; } || ! grep -qF -- "${want_text}" "${OUT}"; then
    echo "FAIL: hello $* → exit ${code}（期望 ${want_code}），输出应含「${want_text}」："
    cat "${OUT}"
    exit 1
  fi
  echo "  ✓ hello $*"
}

echo "== 命令行"
expect 0 "fastapi"          -- list
expect "*" "环境依赖检查"    -- doctor
expect 0 "已启动 fastapi"    -- start fastapi
expect 0 "已经在运行"        -- start fastapi
expect 2 "未知实现"          -- start no-such-stack
expect 0 "ready"            -- status
expect 0 "=== start at"     -- logs fastapi -n 50
expect 0 "→ fastapi"        -- switch fastapi
expect 2 "未知后端"          -- switch no-such-backend
expect 0 "已启动 fastapi"    -- restart-all
expect 0 "已停止 fastapi"    -- stop fastapi
expect 0 "不在运行中"        -- stop fastapi
expect 0 "没有正在运行的实现" -- restart-all

# ---------- hello-ui 老接口 ----------
echo "== Web（hello web）"
"${HELLO}" start fastapi >/dev/null
"${HELLO}" web --port "${WEB_PORT}" --no-open >"${TMP}/web.log" 2>&1 &
WEB_PID="$!"

python3 - "${ROOT}" "${TMP}/fake_backend.py" <<'PY' || { echo "--- web.log"; cat "${TMP}/web.log"; exit 1; }
import json
import os
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request

repo, fake_backend = sys.argv[1], sys.argv[2]
base = f"http://127.0.0.1:{os.environ['WEB_PORT']}"
api_port = int(os.environ["HELLO_PORT_FASTAPI"])
proxy_port = int(os.environ["HELLO_PROXY_PORT"])
passed = 0

def raw(path, data=None, method=None):
    body = json.dumps(data).encode() if data is not None else None
    req = urllib.request.Request(base + path, data=body, method=method or ("POST" if data is not None else "GET"),
                                 headers={"Content-Type": "application/json"} if body else {})
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            return r.status, r.headers.get("Content-Type", ""), r.read()
    except urllib.error.HTTPError as e:
        return e.code, e.headers.get("Content-Type", ""), e.read()

def get(path):
    status, _, b = raw(path)
    assert status == 200, (path, status, b[:200])
    j = json.loads(b)
    assert j.get("ok") is True and "data" in j, (path, j)
    return j["data"]

def post(path, data=None):
    status, _, b = raw(path, data if data is not None else {}, method="POST")
    assert status == 200, (path, status, b[:200])
    j = json.loads(b)
    assert j.get("ok") is True and "result" in j, (path, j)
    return j["result"]

def ok(label):
    global passed
    passed += 1
    print(f"  ✓ {label}")

def port_open(port):
    try:
        with socket.create_connection(("127.0.0.1", port), timeout=0.3):
            return True
    except OSError:
        return False

def stack(snap, name="fastapi"):
    return next(s for s in snap["stacks"] if s["name"] == name)

for _ in range(100):
    try:
        snap = get("/api/snapshot")
        break
    except Exception:
        time.sleep(0.1)
else:
    raise SystemExit("hello web 未能启动")

# 页面与静态资源
status, ctype, b = raw("/")
assert status == 200 and ctype.startswith("text/html") and b"<html" in b.lower(), (status, ctype)
ok("GET / 返回 hello-ui 页面")
for css in ("tokens.css", "palette.css"):
    status, ctype, b = raw(f"/spec/styles/{css}")
    want = open(os.path.join(repo, "spec", "styles", css), "rb").read()
    assert status == 200 and ctype.startswith("text/css") and b == want, (css, status, ctype)
ok("GET /spec/styles/{tokens,palette}.css")
status, _, b = raw("/api/no-such-route")
assert status == 404 and json.loads(b) == {"ok": False, "msg": "not found"}, (status, b)
status, _, b = raw("/api/no-such-route", {}, method="POST")
assert status == 404 and json.loads(b) == {"ok": False, "msg": "not found"}, (status, b)
ok("未知路由 GET/POST → 404 {ok:false}")

# snapshot
snap = get("/api/snapshot")
assert set(snap) >= {"stacks", "proxy_target", "proxy_port", "proxy", "db_driver", "db_config", "llm_config", "now"}, set(snap)
fa = stack(snap)
assert set(fa) >= {"name", "kind", "port", "runtime", "dir", "implemented", "running", "ready", "external", "status",
                   "port_open", "pid", "started_at", "uptime_s", "cpu_percent", "memory_rss_kb", "process_count"}, set(fa)
assert fa["status"] == "ready" and fa["port"] == api_port and fa["implemented"] is True, fa
assert fa["memory_rss_kb"] is not None and fa["memory_rss_kb"] > 0, fa
assert set(snap["proxy"]) >= {"target", "target_port", "target_port_open", "port", "port_open", "pid", "pid_alive", "ok"}
assert snap["proxy"]["port"] == proxy_port and snap["proxy_port"] == proxy_port
assert snap["db_config"]["pg_pass_configured"] is True and "pg_pass" not in snap["db_config"]
assert snap["llm_config"]["api_key_configured"] is True and "api_key" not in snap["llm_config"]
ok("GET /api/snapshot 结构完整、不泄露密码与 API Key")

# health
h = get("/api/health/fastapi")
assert h["ok"] is True and h["health"]["version"] == "test" and "latency_ms" in h and "body" in h, h
h = get("/api/health/no-such-stack")
assert h == {"ok": False, "error": "未知实现"}, h
ok("GET /api/health/<name>")

# logs / clear-log
lg = get("/api/logs/fastapi?n=50")
assert lg["name"] == "fastapi" and lg["n"] == 50 and "=== start at" in lg["content"], lg
assert get("/api/logs/fastapi?n=1")["n"] == 10 and get("/api/logs/fastapi?n=99999")["n"] == 2000
assert get("/api/logs/fastapi?n=abc")["n"] == 200
ok("GET /api/logs/<name>（含 n 的钳制）")
r = post("/api/clear-log/fastapi")
assert r["ok"] is True, r
assert get("/api/logs/fastapi")["content"] == ""
ok("POST /api/clear-log/<name>")

# db-driver
assert post("/api/db-driver", {"driver": "sqlite"})["ok"] is True
assert get("/api/snapshot")["db_driver"] == "sqlite"
r = post("/api/db-driver", {"driver": "mysql"})
assert r["ok"] is False and r["code"] == 2, r
assert post("/api/db-driver", {"driver": "postgres"})["ok"] is True
ok("POST /api/db-driver")

# db-config
assert post("/api/db-config", {"pg_pass": "", "pg_host": "db.local", "pg_port": "6543"})["ok"] is True
cfg = get("/api/snapshot")["db_config"]
assert cfg["pg_pass_configured"] is True and cfg["pg_host"] == "db.local" and cfg["pg_port"] == 6543, cfg
r = post("/api/db-config", {"pg_port": "abc"})
assert r["ok"] is False and r["code"] == 2, r
assert post("/api/db-config", {"clear_pg_pass": True})["ok"] is True
assert get("/api/snapshot")["db_config"]["pg_pass_configured"] is False
ok("POST /api/db-config（留空保持、清空密码、端口校验）")

# llm-config
assert post("/api/llm-config", {"enabled": "true", "model": "m2", "api_key": "", "timeout_ms": 999999, "user_agent": ""})["ok"] is True
llm = get("/api/snapshot")["llm_config"]
assert llm["enabled"] is True and llm["model"] == "m2" and llm["api_key_configured"] is True, llm
assert llm["timeout_ms"] == 60000 and llm["user_agent"] == "hellotimepro", llm
r = post("/api/llm-config", {"timeout_ms": "x"})
assert r["ok"] is False and r["code"] == 2, r
ok("POST /api/llm-config")

# switch
r = post("/api/switch", {"backend": "fastapi"})
assert r["ok"] is True and r["target_port"] == api_port and r["target_ready"] is True, r
px = get("/api/snapshot")["proxy"]
assert px["ok"] is True and px["target"] == "fastapi" and px["pid_alive"] is True, px
r = post("/api/switch", {"backend": "no-such-backend"})
assert r["ok"] is False and r["code"] == 2, r
ok("POST /api/switch")

# start / stop / restart
old_pid = stack(get("/api/snapshot"))["pid"]
r = post("/api/restart/fastapi")
assert r["ok"] is True and r["pid"] != old_pid and r["ready"] is True, r
ok("POST /api/restart/<name>")
r = post("/api/stop/fastapi")
assert r["ok"] is True and "已停止" in r["msg"], r
assert stack(get("/api/snapshot"))["status"] == "stopped"
ok("POST /api/stop/<name>")
r = post("/api/start/fastapi")
assert r["ok"] is True and r["ready"] is True and r["port"] == api_port, r
r = post("/api/start/no-such-stack")
assert r["ok"] is False and r["code"] == 2, r
ok("POST /api/start/<name>")

# restart-all / stop-all
r = post("/api/restart-all")
assert r["ok"] is True and r["msg"] == "已重启 1 个" and len(r["results"]) == 2, r
assert stack(get("/api/snapshot"))["status"] == "ready"
ok("POST /api/restart-all")
r = post("/api/stop-all")
assert r["ok"] is True and r["msg"] == "已停止 1 个" and len(r["results"]) == 1, r
assert not port_open(api_port)
ok("POST /api/stop-all")

# stop-external：绕过 hello 直接起假后端
ext = subprocess.Popen([sys.executable, fake_backend], stdout=subprocess.DEVNULL, start_new_session=True)
for _ in range(50):
    if port_open(api_port):
        break
    time.sleep(0.1)
assert stack(get("/api/snapshot"))["status"] == "external"
r = post("/api/stop-external/fastapi")
assert r["ok"] is True and "已停止" in r["msg"], r
ext.wait(timeout=5)
assert not port_open(api_port)
ok("POST /api/stop-external/<name>")

print(f"  Web 老接口 {passed} 组全部通过")
PY

echo "verify-hello-manager: ok"
