"""hellocore：hello 命令行与管理控制台后端（admin/server）共用的操作层。

只依赖 Python 3.11+ 标准库，保证 `scripts/hello` 的命令行部分零 pip 依赖。

- registry：仓库路径、实现登记表、端口（含测试用的环境变量覆盖）
- state：data/.hello-state.json 的读写（文件锁 + 原子替换）
- proc：进程 / 端口探测与资源占用
- admindb：data/admin.db（管理员、会话、审计日志）
- ops：启停 / 代理 / 配置 / 日志 / 快照等操作，所有写操作都记审计
"""
