"""HelloTime Pro 管理控制台后端。

与 hello-ui 同在 :9090 一个进程（`hello web` 启动），设计见 docs/06-admin-console.md：
- `/`、`/spec/styles/*.css`、`/api/*`：hello-ui 老接口，原样保留
- `/admin/api/v1/*`：控制台接口（Envelope 格式，需登录）
- `/admin/`：React Web 版构建产物
"""

import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
# hellocore（hello 命令行与本服务共用的操作层）与 spec/db（数据库维护）都不是安装包，按路径导入。
for _p in (REPO / "scripts", REPO / "spec" / "db"):
    if str(_p) not in sys.path:
        sys.path.insert(0, str(_p))

VERSION = "0.1.0"
