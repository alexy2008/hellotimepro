#!/usr/bin/env bash
# 管理控制台后端（admin/server）黑盒契约测试。
#
#   ./verification/scripts/verify-admin-contract.sh                 # PostgreSQL（专用库 hellotime_admin_contract）
#   DB_DRIVER=sqlite ./verification/scripts/verify-admin-contract.sh
#
# 全部在沙箱里跑：HELLO_ROOT 指向临时目录（假 fastapi 后端、临时 admin.db、临时状态文件），
# 业务库用临时 SQLite 文件或专用 PG 库（会被重置），不碰真实 data/ 与 hellotime_pro 库。
# PG 连接参数取自 data/.hello-state.json（库名换成 hellotime_admin_contract，不存在就创建）；
# 也可直接给 ADMIN_CONTRACT_PG_URL=postgresql://user:pass@host:port/db。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
HELLO="${ROOT}/scripts/hello"
DRIVER="${DB_DRIVER:-postgres}"
TMP="$(mktemp -d)"
WEB_PID=""

read -r API_PORT PROXY_PORT WEB_PORT LLM_PORT < <(python3 - <<'PY'
import socket
socks = []
for _ in range(4):
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    socks.append(s)
print(*[s.getsockname()[1] for s in socks])
for s in socks:
    s.close()
PY
)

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
  HELLO_ROOT="${TMP}" HELLO_PORT_FASTAPI="${API_PORT}" HELLO_PROXY_PORT="${PROXY_PORT}" \
    "${HELLO}" stop fastapi >/dev/null 2>&1 || true
  kill_port "${API_PORT}"
  kill_port "${PROXY_PORT}"
  kill_port "${WEB_PORT}"
  rm -rf "${TMP}"
}
trap cleanup EXIT

# ---------- 业务库 ----------
if [[ "${DRIVER}" == "sqlite" ]]; then
  BIZ_URL="sqlite:///${TMP}/data/sqlite/admin-contract.db"
  mkdir -p "${TMP}/data/sqlite"
  : > "${TMP}/data/sqlite/admin-contract.db"
else
  DRIVER=postgres
  BIZ_URL="${ADMIN_CONTRACT_PG_URL:-}"
  if [[ -z "${BIZ_URL}" ]]; then
    BIZ_URL="$(python3 - "${ROOT}/data/.hello-state.json" <<'PY'
import json, os, subprocess, sys
from urllib.parse import quote
cfg = json.load(open(sys.argv[1])).get("db_config", {})
host, port, user, pw = cfg.get("pg_host", "127.0.0.1"), cfg.get("pg_port", 5432), cfg.get("pg_user", ""), cfg.get("pg_pass", "")
env = {**os.environ, "PGPASSWORD": pw}
base = ["psql", "-h", str(host), "-p", str(port), "-U", user, "-d", cfg.get("pg_db", "postgres"), "-tAc"]
exists = subprocess.run(base + ["SELECT 1 FROM pg_database WHERE datname = 'hellotime_admin_contract'"],
                        capture_output=True, text=True, env=env)
if exists.returncode != 0:
    sys.exit("无法连接 PostgreSQL：" + exists.stderr.strip())
if exists.stdout.strip() != "1":
    r = subprocess.run(base + ["CREATE DATABASE hellotime_admin_contract"], capture_output=True, text=True, env=env)
    if r.returncode != 0:
        sys.exit("创建 hellotime_admin_contract 失败：" + r.stderr.strip())
print(f"postgresql://{quote(user, safe='')}:{quote(pw, safe='')}@{host}:{port}/hellotime_admin_contract")
PY
)"
  fi
fi

# ---------- 沙箱 ----------
mkdir -p "${TMP}/backends/fastapi" "${TMP}/data/logs"
cat > "${TMP}/fake_backend.py" <<'PY'
import json, os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
PORT = int(os.environ["HELLO_PORT_FASTAPI"])
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        if self.path == "/api/v1/health":
            raw = json.dumps({"success": True, "data": {"status": "ok", "version": "test", "stack": {}}}).encode()
            self.send_response(200); self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(raw))); self.end_headers(); self.wfile.write(raw); return
        self.send_response(404); self.end_headers()
print("fake fastapi listening", PORT, flush=True)
ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
PY
printf '#!/usr/bin/env bash\nexec python3 "%s/fake_backend.py"\n' "${TMP}" > "${TMP}/backends/fastapi/run"
chmod +x "${TMP}/backends/fastapi/run"
python3 - "${TMP}/data/.hello-state.json" <<'PY'
import json, sys
json.dump({"processes": {}, "proxy_target": None, "proxy_pid": None, "db_driver": "postgres",
           "db_config": {"pg_host": "127.0.0.1", "pg_port": 5432, "pg_db": "unused", "pg_user": "tester",
                         "pg_pass": "secret", "sqlite_path": "data/sqlite/hellotime.db"},
           "llm_config": {"enabled": False, "provider": "openai", "base_url": "http://127.0.0.1:1/v1",
                          "api_key": "", "model": "test-model", "timeout_ms": 5000}},
          open(sys.argv[1], "w"), indent=2)
PY

export HELLO_ROOT="${TMP}" HELLO_PORT_FASTAPI="${API_PORT}" HELLO_PROXY_PORT="${PROXY_PORT}"
export HELLO_START_WAIT_SECONDS=5 NO_COLOR=1 ADMIN_WATCH_INTERVAL=0.5
export DB_DRIVER="${DRIVER}" DB_URL="${BIZ_URL}"
export WEB_PORT LLM_PORT

# 命令行创建首个管理员（同时验证 hello admin）
printf 'contract-pass-1\n' | "${HELLO}" admin create root@admin.test --name 根管理员 --password-stdin >/dev/null
if printf 'contract-pass-1\n' | "${HELLO}" admin create root@admin.test --password-stdin >/dev/null 2>&1; then
  echo "FAIL: 重复创建管理员应失败"; exit 1
fi
"${HELLO}" admin list | grep -q "root@admin.test"

"${HELLO}" web --port "${WEB_PORT}" --no-open >"${TMP}/web.log" 2>&1 &
WEB_PID="$!"

echo "== verify-admin-contract（${DRIVER}）"
cd "${ROOT}"
if ! uv run --quiet --project admin/server python verification/scripts/verify_admin_contract.py "${TMP}"; then
  echo "--- web.log（末尾）"; tail -40 "${TMP}/web.log"; exit 1
fi
