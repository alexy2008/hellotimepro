# HelloTime Pro 管理控制台（Admin）

管理业务数据（用户、胶囊）和运行环境（服务、代理、配置、数据库、日志）的控制台。设计见 [`docs/06-admin-console.md`](../docs/06-admin-console.md)，接口契约见 [`spec/admin/openapi.yaml`](../spec/admin/openapi.yaml)。

| 目录 | 内容 | 状态 |
|---|---|---|
| [`server/`](server) | 唯一的后端（FastAPI），与 hello-ui 同在 `:9090` | ✅ P1 完成（2026-11-28） |
| `web/` | React 参考实现 | P2：先定稿看板式界面 |
| `swiftui/` `winui3/` `qt-pyside/` `flutter/` | 4 个原生客户端 | P3（`winui3/` 目前只有迁来的远程构建脚本） |

## 快速开始

```bash
./scripts/hello admin create you@example.com   # 首个管理员（交互输入密码）
./scripts/hello web                            # :9090 —— / 是 hello-ui，/admin/ 是控制台
```

- 接口：`http://127.0.0.1:9090/admin/api/v1`，交互文档 `http://127.0.0.1:9090/admin/api/v1/docs`。
- 管理员、会话、审计存在 `data/admin.db`（与业务库分开，契约测试重置业务库不影响它）。
- 业务库：`DB_URL` / `DB_DRIVER` 环境变量优先；否则按 `.hello-state.json`，SQLite 时取 `:9080` 当前指向的后端那份文件。

## 验证

```bash
./verification/scripts/verify-hello-manager.sh                    # hello 命令行 + hello-ui 老接口回归
./verification/scripts/verify-admin-contract.sh                   # 控制台契约（PG 专用库 hellotime_admin_contract）
DB_DRIVER=sqlite ./verification/scripts/verify-admin-contract.sh  # 控制台契约（临时 SQLite）
```
