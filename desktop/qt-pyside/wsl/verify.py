"""从 SSH 标准输入接收巡检环境，只传给子进程环境，不落盘。"""

import json
import os
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

env = os.environ.copy()
env.update(json.load(sys.stdin))
env.update(
    QT_QPA_PLATFORM="wayland",
    LD_LIBRARY_PATH=str(
        Path.home() / "hellotime-qt-probe/libs/usr/lib/x86_64-linux-gnu"
    )
    + ":"
    + env.get("LD_LIBRARY_PATH", ""),
    LIBGL_ALWAYS_SOFTWARE="1",
    QSG_RHI_BACKEND="opengl",
    PATH=str(Path.home() / ".local/bin") + ":" + env["PATH"],
)
relay = subprocess.Popen([sys.executable, "wsl/loopback.py"], env=env)
try:
    for _ in range(30):
        try:
            if relay.poll() is not None:
                raise RuntimeError("WSL 回环端口 9080 已被占用")
            with urllib.request.urlopen(
                "http://127.0.0.1:9080/api/v1/health", timeout=5
            ) as reply:
                print("WSL → Windows 回环 → SSH → 本机 :9080", reply.status, flush=True)
                break
        except OSError:
            time.sleep(0.3)
    else:
        raise RuntimeError("反向隧道不可用")
    for script in ("./test", "./build", "./run"):
        subprocess.run([script], env=env, check=True, timeout=360)
    final = "11-letter.png" if env.get("HT_SNAPSHOT_WRITE") == "1" else "06-export.png"
    if not (Path(env["HT_SNAPSHOT_DIR"]) / final).is_file():
        raise RuntimeError("窗口提前退出，缺少巡检终态")
finally:
    relay.terminate()
    relay.wait()
