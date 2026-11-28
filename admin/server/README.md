# HelloTime Pro Admin · server

管理控制台的后端（FastAPI + uvicorn，uv 管理依赖）。由 `./scripts/hello web` 启动，与 hello-ui 共用 `:9090` 一个进程：

| 路径 | 用途 | 登录 |
|---|---|---|
| `/`、`/spec/styles/{tokens,palette}.css`、`/api/*` | hello-ui 老接口，自标准库服务器 1:1 迁移 | 否 |
| `/admin/api/v1/*` | 控制台接口（51 个操作），契约 `spec/admin/openapi.yaml` | 是 |
| `/admin/api/v1/docs` | FastAPI 自动生成的交互文档（调试用，以 spec 为准） | — |
| `/admin/*` | `admin/web/dist` 构建产物（SPA 回退 `index.html`）；未构建时是提示页 | — |

## 目录

```
hellotime_admin/
  __init__.py      ← 把 scripts/（hellocore）与 spec/db（db_maintenance）加入 sys.path
  __main__.py      ← hello web 的入口：先试绑端口（被占用时提示并退出 7，与迁移前一致），再起 uvicorn
  app.py           ← 挂载路由、异常处理（/admin/api 走 Envelope，老接口走 {ok:false}）、/admin 静态文件
  legacy.py        ← hello-ui 老接口
  envelope.py      ← Envelope / ErrorEnvelope、ApiError
  schemas.py       ← 请求 / 响应模型（camelCase）
  auth.py          ← Bearer 会话校验（async 依赖：把审计来源设成当前管理员）、登录限流
  bizdb.py         ← 业务库：连接解析、PG/SQLite 方言辅助、用户 / 胶囊 / 统计查询与写操作
  tasks.py         ← 后台任务（按线程路由 stdout 收集日志）、同组互斥
  events.py        ← SSE 事件总线 + 服务状态监视线程
  llm_stats.py     ← 增量解析 data/logs/*.log 里的 LLM 规范日志行
  routers/         ← auth / overview / business / services / database / config / logs
```

共用的操作层在 [`scripts/hellocore`](../../scripts/hellocore)（只用标准库，命令行也用它）：服务清单、状态文件（`fcntl` 文件锁 + 原子替换）、启停 / 代理 / 配置操作（统一记审计）、`data/admin.db`。

## 要点

- **不侵入业务实现**：直连业务库，删除级联与 `favorite_count` 在 `bizdb.py` 里显式维护，不依赖外键。
- **跨库**：SQLite 里 UUID 可能是 32 位 hex 或带横线，统一按 `lower(replace(id,'-',''))` 比较，查到原值后再等值写；ISO 文本时间一律过 `julianday()` / `date()` 比较与分桶。日期分桶用本机时区的固定偏移（`ADMIN_TZ_OFFSET_MINUTES` 可覆盖）。
- **审计来源**：`hellocore.admindb.current_actor`（contextvar）。命令行默认 `cli`，老接口设 `hello-ui`，控制台接口在鉴权依赖里设为管理员；后台任务线程用 `copy_context()` 继承。
- **会话**：32 字节随机令牌，库里只存 SHA-256；12 小时滑动过期（最多每分钟写一次库）；改密后其他会话失效。
- **LLM 连通测试**按 CLAUDE.md 的日志规范写 `LLM request/response/error` 行，并带 `User-Agent` 与 `x-opencode-session`。

## 环境变量

| 变量 | 作用 |
|---|---|
| `DB_URL` / `DB_DRIVER` | 指定业务库（优先于 `.hello-state.json`） |
| `ADMIN_DB` | `admin.db` 路径（默认 `data/admin.db`） |
| `HELLO_ROOT` / `HELLO_PORT_<NAME>` / `HELLO_PROXY_PORT` | 运行时根目录与端口覆盖（测试沙箱用） |
| `ADMIN_WATCH_INTERVAL` | 服务状态监视间隔秒数，默认 2 |
| `ADMIN_TZ_OFFSET_MINUTES` | 统计分桶的时区偏移，默认取本机 |
| `ADMIN_LOG_LEVEL` | uvicorn 日志级别，默认 warning |

## 验证（2026-11-28）

- `verify-hello-manager.sh`：命令行 13 项 + 老接口 17 组通过（改造前后同一套用例）。
- `verify-admin-contract.sh`：PostgreSQL 17/17 组、SQLite 17/17 组通过（含 OpenAPI 与 spec 的路径 / 方法一致性检查）。
