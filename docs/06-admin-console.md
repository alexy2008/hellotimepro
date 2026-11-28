# HelloTime Pro 管理控制台（Admin）设计

> 状态：**P0、P1 已完成（2026-11-28）**，进度与验证记录见 §11；P2（Web 版）开工前先打磨看板式界面。本文取代 `docs/03-roadmap.md` M6「桌面 Admin」一节的原预案（10 个后端各实现 `/api/v1/admin/*`、MVP 只管业务数据）。
> `admin/README.md` 是此前的另一版设计，**不作为依据**。

## 0. 定位

Admin 是 HelloTime Pro 的**管理控制台**，层级高于业务应用：

- **业务数据**：用户、胶囊、收藏关系。
- **运行环境**：服务（20 个 Web 实现 + `:9080` 代理）、配置、数据库。
- **日志**：管理审计、服务日志、LLM 调用统计。

它面向运维与监管，不面向普通用户。业务应用（10 后端 + 5 前端 + 5 全栈）里仍然**没有管理员角色**。

客户端共 5 个：Web 版（React，参考实现，也是功能对齐的基准）+ 4 个原生桌面端。

## 1. 原则与硬约束

| # | 约束 | 说明 |
|---|---|---|
| C1 | **不侵入业务实现** | 10 后端 + 5 全栈一行不改。Admin 有自己的一套后端，直连业务库。 |
| C2 | **`hello` 命令行与 hello-ui 向下兼容、持续可用** | 子命令、参数、输出，以及 `:9090` 上的 `/`、`/api/*` 保持不变。以 `verify-hello-manager.sh` 作为回归门槛（§5）。 |
| C3 | **管理员可查看胶囊全文**（包括未开启的） | 内容在库中是明文存储，监管要求管理员可见。查看未开启胶囊的全文要记一条审计（§4.4）。 |
| C4 | **只有一个 Admin 后端** | 它是基础设施，不是教学对比的对象。契约仍然写成 spec，供 5 个客户端对齐。 |
| C5 | **spec 为准** | `spec/admin/openapi.yaml` 是契约，后端与客户端都要符合。首版由 `admin/server` 导出后人工校订（中文摘要、Bearer 鉴权、统一错误响应）；此后改接口先改 spec，`verify-admin-contract.sh` 校验两边的路径与方法一致。FastAPI 的 `/docs` 只用来调试。 |
| C6 | **只监听本机** | 只绑定 `127.0.0.1`。WinUI 3 通过现有的 SSH 反向隧道访问。 |
| C7 | **单一管理员角色** | 目前只有一种角色，账号可以有多个。分级权限以后再说。 |

## 2. 架构

```
React Web  ─┐
SwiftUI    ─┤                       ┌─→ 业务库（PG / SQLite，按 .hello-state.json 或 DB_URL）
WinUI 3    ─┼─→ :9090  admin/server ┼─→ data/admin.db（管理员 / 会话 / 审计，SQLite）
Qt/PySide  ─┤   （FastAPI+uvicorn） ├─→ 进程 / 端口 / data/logs/*.log / .hello-state.json
Flutter    ─┘          │            └─→ 各服务 /api/v1/health（只读探测）
                       │
hello-ui ──────────────┤  /、/api/*（老接口，原样保留，不需要登录）
                       │
hello 命令行 ─────── scripts/hellocore（与 admin/server 共用的操作层，只用标准库）
```

### 2.1 进程与端口

| 端口 | 进程 | 内容 |
|---|---|---|
| `:9090` | `hello web` → `admin/server` | `/`：hello-ui；`/api/*`：老接口；`/admin/`：React 构建产物；`/admin/api/v1/*`：控制台接口 |
| `:9091` | React 开发服务器（Vite） | 只在开发时使用，`/admin/api` 代理到 `:9090` |

`hello web` 仍然是唯一的启动方式（控制台不能启停它自己的后端，所以必须保留命令行入口）。

### 2.2 为什么用 FastAPI

| 需求 | 标准库 `http.server` | FastAPI + uvicorn |
|---|---|---|
| 约 45 个端点，要参数校验、统一错误格式、登录校验 | 路由、校验、鉴权都要自己写 | 依赖注入（`Depends`）+ 数据校验（Pydantic） |
| 实时推送：日志滚动、服务状态、任务进度 | 每个长连接占一个线程 | SSE，用 `StreamingResponse` |
| 耗时操作（重置数据库、全部重启） | 自己管线程 | 后台任务 + SSE 推送进度 |
| 原生端调试接口 | 无 | 自带 `/docs` |
| 项目已有经验 | — | 业务参考栈就是 FastAPI，SQLite 的坑在 `docs/dev-notes.md` 有记录 |

依赖：`fastapi`、`uvicorn`、`sqlalchemy`（Core）、`psycopg[binary]`，与 `spec/db/pyproject.toml` 基本重合，由 uv 管理。

## 3. 目录结构

```
admin/
  README.md            ← 目录入口（GPT 旧稿已归档到 docs/archive/）
  server/              ← Admin 后端（uv 项目）
    pyproject.toml
    hellotime_admin/
      app.py           ← FastAPI 应用：挂载 legacy / admin 路由与静态文件
      legacy.py        ← hello-ui 老接口，1:1 迁移
      auth.py  bizdb.py  tasks.py  events.py  llm_stats.py  envelope.py  schemas.py
      routers/         ← auth / overview / business / services / database / config / logs
  web/                 ← React 参考实现
  swiftui/  winui3/  qt-pyside/  flutter/
scripts/
  hello                ← 命令行（只用标准库，行为不变）
  hellocore/           ← 从 hello 抽出：registry / state（文件锁）/ proc / ops / admindb（只用标准库）
  hello-ui.html        ← 不动
spec/admin/
  openapi.yaml         ← 控制台接口契约
  features.md          ← 功能清单（编号 A-xx），5 端对齐用
  testids.md           ← Web 版 UI 冒烟测试钩子
desktop/               ← 只保留桌面 APP 五壳
```

`admin/server` 通过把 `scripts/` 加进 `sys.path` 来导入 `hellocore`，不给 `scripts/` 加打包配置。

## 4. 后端设计

### 4.1 接口约定

- 前缀 `/admin/api/v1`。
- **沿用业务 spec 的 `Envelope` / `ErrorEnvelope`**（`success` / `data` / `message` / `errorCode` / `details`），`ErrorCode` 枚举也沿用，这样原生端可以照搬已有的 ApiClient 写法。hello-ui 的老接口 `{ok, data|result, msg}` 保持不变。
- JSON 字段用 camelCase；时间用 ISO 8601 UTC；分页参数 `page` / `pageSize`，返回 `page`、`pageSize`、`total`、`totalPages`，与业务端一致。
- 路径中 UUID 格式错误返回 422 `VALIDATION_ERROR`。

### 4.2 鉴权

- `POST /auth/login`（邮箱 + 密码）返回**不透明会话令牌**（32 字节随机），库里只存 SHA-256。请求时带 `Authorization: Bearer <token>`。
- 会话 12 小时滑动过期；`POST /auth/logout` 删除会话，立即失效。不用 JWT，正好与业务端的 JWT + refresh 轮换方案形成对比。
- 密码用 `hashlib.scrypt`（标准库），这样命令行也能创建账号。
- 登录失败限流：同一邮箱 1 分钟内失败 5 次，返回 `RATE_LIMITED`（内存计数即可）。
- SSE 也走 `Authorization` 头。所有客户端都用 fetch 流式读取，**不用**浏览器的 `EventSource`，避免把令牌放进 URL。
- 首个账号通过 `hello admin create <email>` 创建（交互输入密码）；之后可以在控制台里添加或停用账号。

### 4.3 Admin 自有库 `data/admin.db`

单独存放，原因是 `verify-contract.sh` 和 `./scripts/db reset` 都会清空业务库，管理员与审计数据不能跟着一起没了。固定用 SQLite，不受业务库驱动切换影响；路径可以用 `ADMIN_DB` 覆盖（测试用）。

```sql
admins         (id, email UNIQUE, password_hash, display_name, disabled_at, created_at, last_login_at)
admin_sessions (id, admin_id, token_hash UNIQUE, created_at, expires_at, last_seen_at, user_agent)
audit_logs     (id, at, actor_type, actor_id, actor_label,      -- actor_type: admin | hello-ui | cli | system
                action, target_type, target_id, target_label,  -- action 如 capsule.delete / service.restart / database.reset
                params_json, result, message)                  -- result: ok | error
```

- 审计记录里同时存目标的 id 和**当时的显示名**（`target_label`）：目标被删除之后，日志仍然看得懂。
- 审计写入放在 `hellocore`（标准库 `sqlite3`）。命令行、hello-ui 老接口、控制台的所有写操作都经过同一个操作层，各自带上操作来源，所以从任何入口做的操作都查得到。
- 审计只能追加，接口层不提供修改或删除。

### 4.4 业务库访问

用 SQLAlchemy Core，PG 与 SQLite 都支持。连接信息与 `hello start` 交给后端的一致：优先用 `DB_URL` / `DB_DRIVER`，否则读 `.hello-state.json`；**SQLite 时每个实现独占一个文件**（`hellotime-<实现名>.db`），控制台取 `:9080` 当前指向的后端那份，即前端此刻看到的数据。

业务规则由 Admin 后端自己维护，**不依赖数据库外键级联**（SQLite 的外键可能是关闭的）。所有写操作都在一个事务里完成：

| 操作 | 步骤 |
|---|---|
| 删除胶囊 | 删掉它的收藏记录 → 删胶囊 |
| 删除用户 | 他收藏过的胶囊各自 `favorite_count - 1`（不低于 0） → 删他的收藏 → 删他胶囊上的收藏 → 删他的胶囊 → 删他的 refresh token → 删用户 |
| 移出 / 恢复广场 | 更新 `in_plaza`，同时刷新 `updated_at` |
| 吊销会话 | 给该用户所有未吊销的 refresh token 设置 `revoked_at = now` |

跨库差异按已有经验处理：SQLite 里 UUID 是 32 位 hex、时间是 ISO TEXT，PG 里是原生 `uuid` / `timestamptz`（见 `docs/dev-notes.md`、`docs/05-upgrade-2.0.md` §1）。

审计范围：所有写操作，加上**查看未开启胶囊的全文**（`capsule.view_sealed`）。

### 4.5 实时推送与耗时任务

- `GET /events`（SSE）是统一事件流，事件类型有：`service.status`（服务状态变化，原生端据此弹崩溃通知）、`task.progress`、`task.done`、`audit.created`。
- `GET /services/{name}/logs/stream`（SSE）用于实时查看某个服务的日志，先补发最后 N 行，再持续推送。
- 耗时操作（数据库 init / reset / seed、全部重启）立即返回 `taskId`；进度通过 `/events` 推送，也可以用 `GET /tasks/{id}` 查询。任务只存在内存里，进程重启就丢失。同一类任务同时只能有一个在跑，否则返回 `CONFLICT`。
- 服务状态变化由后台每 2 秒对比一次快照得出，不另做进程监听。

### 4.6 LLM 调用统计

依据 CLAUDE.md 的「LLM 调用日志规范」，增量解析 `data/logs/<backend>.log` 里 `LLM request` / `LLM response` / `LLM error` 开头的行，取出 `model=`、`elapsed_ms=`、`tokens=`、`status=` / `error=` 这些字段。按文件记录已读到的位置，避免每次全量重读。对业务后端零侵入。

## 5. 兼容方案（C2）

1. **先建基线**：`verify-hello-manager.sh` 现在的做法是把单文件 `hello` 拷到临时目录，再用正则改端口；`hello` 拆分后这招就不灵了。所以先给 `hello` 加环境变量覆盖（`HELLO_ROOT`、`HELLO_PROXY_PORT`、单个服务的端口覆盖，默认值不变），把测试改成用环境变量，并补全 14 个老接口的用例。在**改造前的 hello 上跑通**，这就是基线。
2. **抽出 `hellocore`**：纯搬运，命令行行为不变；状态文件读写加 `fcntl` 文件锁（命令行和 Web 服务是两个进程，仍然会同时写）。基线必须通过。
3. **把老接口迁到 FastAPI**：`/`、`/spec/styles/{tokens,palette}.css`、`GET /api/{snapshot,health/*,logs/*}`、`POST /api/{start,stop,stop-external,restart,clear-log}/*`、`POST /api/{switch,db-driver,db-config,llm-config,restart-all,stop-all}`，路径与返回结构保持一致，调用的仍是 `hellocore` 的操作函数。
4. **切换 `hello web`**：内部改为 `uv run --project admin/server python -m hellotime_admin`，`--host`、`--port`、`--no-open` 与 Ctrl+C 行为不变。基线必须通过。
5. **`hello doctor`** 增加一项：检查 uv 是否可用、`admin/server` 的依赖能否安装。
6. **不保留标准库服务器作后备**：`scripts/db` 本来就要求 uv；如果两套服务器并存，hello-ui 加功能就得改两处。

## 6. 功能设计

功能编号写进 `spec/admin/features.md`，每个客户端的 README 逐项标明是否完成。

### 6.1 总览
- 系统卡片：运行中的服务数、`:9080` 当前指向、业务库驱动与连通性、`admin.db` 状态。
- 业务指标：用户数、胶囊数（封存中 / 已开启）、今日新增用户与胶囊、收藏总数。
- 图表：近 30 天新增趋势（用户 / 胶囊）、**未来 30 天每日到期胶囊数**（本产品独有）、收藏 Top 10。
- LLM 近 24 小时：调用次数、成功率、P50 / P95 耗时。

### 6.2 业务数据
- **用户**：列表（按邮箱 / 昵称搜索，按注册时间 / 胶囊数排序）、详情（基本信息、胶囊、收藏、会话），操作：吊销会话、删除用户。
- **胶囊**：列表（按标题 / code 搜索；按状态、是否在广场、作者筛选；多选）、详情（**全文**、作者、收藏者），操作：移出 / 恢复广场、删除、批量移出 / 恢复 / 删除。
- 导出 CSV：用户、胶囊，筛选条件与列表一致。
- 胶囊内容**不可编辑、不打码**，沿用业务端「创建后不可变」的规则（见 §9）。

### 6.3 服务
- 实例列表：名称、类型、端口、状态（ready / starting / external / stopped）、PID、运行时长、CPU、内存、健康状态与 `version`。
- 操作：启动、停止、重启、停止外部进程、全部重启、全部停止。
- `:9080` 代理：查看当前目标，切换到其他后端。
- 日志：查看最后 N 行、实时滚动、搜索、清空。
- 只管有端口的 Web 实现和代理；纯原生端（`port: None`）只显示，不提供操作。

### 6.4 数据库
- 状态：驱动、连接串（打码）、连通性、表结构是否存在、各表行数、库大小。
- 维护：init / reset --seed / seed --force，复用 `spec/db/db_maintenance.py`。reset 需要输入库名二次确认，并以任务方式执行。
- 不提供 SQL 控制台。

### 6.5 配置
- 业务库：驱动切换、PG 连接参数、SQLite 路径、连接测试（不保存）。
- LLM：开关、服务商、base_url、模型、超时、User-Agent；API Key 只显示是否已配置，可替换或清空；连通性测试会真实调用一次模型，需要手动点击触发。
- 修改后列出需要重启才生效的服务，提供一键重启。
- 读写的仍是 `.hello-state.json`，与 hello-ui 共享。

### 6.6 日志
- 审计日志：按时间、操作来源、操作类型、目标筛选。
- 服务日志：入口同 §6.3。
- LLM 调用：按后端、模型统计，可查看逐条记录。

### 6.7 管理员
- 我的账号：修改密码、退出登录。
- 账号列表：添加、停用（停用后立即吊销其会话）。不能停用自己。

## 7. 接口清单（概要）

前缀 `/admin/api/v1`。除 `POST /auth/login` 外都需要登录。

| 分组 | 端点 |
|---|---|
| 认证 | `POST /auth/login` · `POST /auth/logout` · `GET /auth/me` · `POST /auth/password` |
| 管理员 | `GET /admins` · `POST /admins` · `PATCH /admins/{id}` |
| 总览 | `GET /overview` · `GET /stats/trends?days=` · `GET /stats/upcoming-openings?days=` |
| 用户 | `GET /users` · `GET /users/{id}` · `GET /users/{id}/capsules` · `GET /users/{id}/favorites` · `GET /users/{id}/sessions` · `POST /users/{id}/revoke-sessions` · `DELETE /users/{id}` |
| 胶囊 | `GET /capsules` · `GET /capsules/{id}` · `GET /capsules/{id}/favorites` · `PATCH /capsules/{id}`（`inPlaza`） · `DELETE /capsules/{id}` · `POST /capsules/batch` |
| 导出 | `GET /exports/users.csv` · `GET /exports/capsules.csv` |
| 服务 | `GET /services` · `GET /services/{name}` · `POST /services/{name}/{start\|stop\|restart\|stop-external}` · `POST /services/restart-all` · `POST /services/stop-all` · `GET /services/{name}/logs` · `GET /services/{name}/logs/stream` · `DELETE /services/{name}/logs` |
| 代理 | `GET /proxy` · `PUT /proxy` |
| 数据库 | `GET /database` · `POST /database/test-connection` · `POST /database/{init\|reset\|seed}` |
| 配置 | `GET /config` · `PUT /config/database` · `PUT /config/llm` · `POST /config/llm/test` |
| 日志 | `GET /audit-logs` · `GET /llm/stats` · `GET /llm/calls` |
| 任务 / 事件 | `GET /tasks/{id}` · `GET /events` |

细节以 `spec/admin/openapi.yaml` 为准（P1 编写）。

## 8. 客户端

### 8.0 界面方向

界面要**现代、精美，以各类看板组织**：总览、业务、服务、数据库、日志等都以卡片式看板呈现（指标卡、趋势图、状态墙、实时日志面板），列表与详情只作为看板的下钻。视觉细节在 P0、P1 完成后专门打磨，P2 开工前定稿。

### 8.1 Web 版（`admin/web`，参考实现）
- React + TypeScript + Vite + react-router + zustand，与 `frontends/react-ts` 保持一致；API 客户端照搬其写法（Envelope 解析、401 时跳回登录页；没有 refresh 流程）。
- 样式复用 `spec/styles` 的 `base.css` 和 paper 皮肤的语义层（明暗两态），控制台自有的组件样式放在 `admin/web` 里，不写死颜色。
- 图表库落地时再选，候选 Recharts。
- 所有功能完成后才能开始原生端，原生端以它的行为为准。

### 8.2 原生端
功能与 `features.md` 全部对齐，在此之上各自发挥平台长处：

| 实现 | 平台 | 平台长处落点 |
|---|---|---|
| `swiftui` | macOS | `Table`、Swift Charts、详情多窗口（`WindowGroup`）、`MenuBarExtra` 服务状态、`Commands` 菜单与快捷键、系统通知、`NSSavePanel` |
| `winui3` | Windows（SSH 远程构建） | `NavigationView`、DataGrid、Toast 通知、多窗口（`AppWindow`）、托盘 |
| `qt-pyside` | 跨平台 · QML + PySide6 | QML `TableView`、Qt Charts、`QSystemTrayIcon`、多窗口 |
| `flutter` | 跨平台自绘 | 分页表格、fl_chart、托盘（`tray_manager`）、桌面键鼠交互 |

通用：⌘/Ctrl+F 搜索、⌘/Ctrl+R 刷新、Delete 删除所选、⌘/Ctrl+E 导出；服务崩溃时弹系统通知（来源是 `/events` 的 `service.status`）。

原生端的验证方式沿用 M5：编译通过，并以服务端日志佐证接口调用成功。不擅自用 computer-use 截图。

## 9. 已定事项与已知限制

1. **胶囊内容不可编辑，也不提供打码**（2026-11-28 定）：沿用业务端「创建后不可变」的规则。处置手段只有移出广场和删除。
2. **不做封禁**（2026-11-28 定）：C1 不改业务端，业务端登录时不会检查任何封禁标记。Admin 只能吊销 refresh token 或删除用户；吊销后，已签发的 access token 在过期前仍然有效。
3. **hello-ui 的老接口仍然不需要登录**：靠只监听本机来兜底，这些操作照样记审计（来源 `hello-ui`）。
4. **备份与恢复**：放二期。初步思路是导出业务表为 JSON，与驱动无关。
5. **从控制台触发契约测试**：放二期（契约测试会重置业务库，要和数据库任务互斥）。

## 10. 实施阶段

| 阶段 | 内容 | 完成标准 |
|---|---|---|
| **P0 前置** | ① 按 §5.1 建立 `verify-hello-manager.sh` 基线 ② 把 Flutter 同源工程挪到 `mobile/flutter`（`flutter-mobile` 回归验证） ③ 清理 `desktop/` 下的废弃目录：swiftui / qt-pyside 删除，winui3 的远程构建脚本挪到 `admin/winui3` 复用 ④ 改写 `01-requirements.md` 中「没有管理员」的表述 ⑤ `admin/README.md` 旧稿归档 | ✅ 2026-11-28，见 §11 |
| **P1 后端** | 抽出 `hellocore` → 搭 `admin/server` 骨架并迁移老接口 → 切换 `hello web` → `admin.db` / 登录 / 审计 → 业务数据 → 服务 / 代理 / 配置 / 数据库 → 事件与任务 → LLM 统计；编写 `spec/admin/openapi.yaml` 与 `verify-admin-contract.sh` | ✅ 2026-11-28，见 §11 |
| **P2 Web 参考实现** | 先打磨看板式界面设计并定稿，再做 `admin/web` + `spec/admin/features.md` / `testids.md` + `verify-admin-ui-smoke.sh` | UI 冒烟通过；features 全部勾选 |
| **P3 原生端** | 4 个原生端可以并行开发（只写各自的目录） | 编译通过 + 服务端日志佐证；features 全部勾选 |
| **P4 二期** | 备份 / 恢复、从控制台触发契约测试，以及 §9 中确认要做的项 | — |

### 测试隔离
- `verify-admin-contract.sh` 使用临时的 `ADMIN_DB`、临时 SQLite 业务库（或单独的 PG 库，通过 `DB_URL` 指定），以及 `HELLO_ROOT` 下的模拟服务清单（做法同 `verify-hello-manager.sh`），不碰真实的 `data/`。
- 服务类接口用假的后端 `run` 脚本测试，不启动真实的实现。

## 11. 进度与验证记录

### P0（2026-11-28）
- **回归基线**：`hello` 增加环境变量覆盖（`HELLO_ROOT`、`HELLO_PORT_<NAME>`、`HELLO_PROXY_PORT`，默认值不变）；`verify-hello-manager.sh` 改用沙箱并补全为命令行 13 项 + 老接口 17 组，在改造前的 hello 上通过。
- **Flutter 解耦**：工程从 `desktop/flutter` 挪到 `mobile/flutter/app`（放子目录，`mobile/flutter/build` 脚本不再与 Flutter 的 `build/` 产物目录冲突，`build.sh` 例外随之取消）。`TARGET=android ./build` 通过（analyze 零问题、出 apk）。**iOS `./build` 失败**：Flutter 的 framework 架构检查误判当前 Xcode 的 `lipo` 输出（报「不含 arm64 x86_64」，而 lipo 列出的正是这两个），在 analyze 之后、编译之前就退出，与路径无关，是 Flutter SDK 与本机 Xcode 的兼容问题，需升级 Flutter 后复验。
- **清理 `desktop/`**：删除 swiftui、qt-pyside、winui3（代码见 git 历史）；winui3 的远程构建脚本迁到 `admin/winui3/`；随之删除只服务这些目录的 `scripts/gen-tokens-qt`、`scripts/gen-tokens-winui`；`gen-tokens-flutter`、`gen-app-icons` 改指向新路径。
- **文档**：`01-requirements.md` 改写管理员相关表述；GPT 版旧稿归档到 `docs/archive/admin-design-draft-gpt.md`。

### P1（2026-11-28）
- `scripts/hellocore`（只用标准库）：服务清单、状态文件（文件锁 + 原子替换）、启停 / 代理 / 配置操作（统一记审计）、`data/admin.db`。`scripts/hello` 变成其上的薄命令行，新增 `hello admin create|list|passwd`。
- `admin/server`：FastAPI，`hello web` 经 `uv run` 启动；老接口 1:1 迁移；控制台接口 51 个操作（§7 的分组，另加 `GET /stats/top-capsules`、`GET /tasks`）。
- 与设计稿的细化：服务操作失败（目录不存在、启动后退出等）返回 409 `CONFLICT`，未知服务 404；原生端（`port: None`）的启停一律 409；`restart-all` 以后台任务执行（202），`stop-all` 同步；LLM 统计行首没有时间戳的，按控制台读到该行的时间计。
- 验证：`verify-hello-manager.sh` 通过；`verify-admin-contract.sh` **PostgreSQL 17/17 组、SQLite 17/17 组**通过（PG 用专用库 `hellotime_admin_contract`，SQLite 用临时文件；都在 `HELLO_ROOT` 沙箱里，不碰真实 `data/`）。另在真实仓库上用 `hello web --port 9190` 冒烟：老接口与 `/admin/` 正常，未登录访问控制台接口返回 401。

