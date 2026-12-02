"""交互桌面里的 WSL 进程与 SSH 前台之间的一次性通道。"""

import json
import os
import socket
import subprocess
import sys
import time
from pathlib import Path


def worker(path):
    Path(str(path) + ".ready").unlink(missing_ok=True)
    os.umask(0o077)
    with socket.socket(socket.AF_UNIX) as listener:
        listener.bind(str(path))
        try:
            listener.listen(1)
            listener.settimeout(120)
            conn, _ = listener.accept()
            with conn, conn.makefile("rb") as stream:
                env = json.loads(stream.readline())
                result = subprocess.run(
                    [sys.executable, "wsl/verify.py"],
                    input=json.dumps(env).encode(),
                    stdout=conn,
                    stderr=conn,
                )
                conn.sendall(f"\nHT_RESULT {result.returncode}\n".encode())
        finally:
            path.unlink(missing_ok=True)


def client(path):
    with socket.socket(socket.AF_UNIX) as conn:
        for _ in range(120):
            try:
                conn.connect(str(path))
                break
            except (FileNotFoundError, ConnectionRefusedError):
                time.sleep(0.5)
        else:
            raise RuntimeError("交互桌面没有启动巡检进程")
        conn.sendall(json.dumps(json.load(sys.stdin)).encode() + b"\n")
        result = 1
        for line in conn.makefile("rb"):
            if line.startswith(b"HT_RESULT "):
                result = int(line.split()[1])
            else:
                sys.stdout.buffer.write(line)
                sys.stdout.buffer.flush()
        return result


if __name__ == "__main__":
    mode, path = sys.argv[1:]
    sys.exit(worker(Path(path)) if mode == "worker" else client(Path(path)))
