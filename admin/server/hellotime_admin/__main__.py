"""`hello web` 的实际入口：python -m hellotime_admin --host --port [--no-open]。"""

from __future__ import annotations

import argparse
import errno
import os
import socket
import sys


def main(argv=None) -> int:
    from hellocore.registry import WEBUI_PORT

    p = argparse.ArgumentParser(prog="hello web")
    p.add_argument("--host", default="127.0.0.1")
    p.add_argument("--port", type=int, default=WEBUI_PORT)
    p.add_argument("--no-open", action="store_true")
    args = p.parse_args(argv)

    color = not os.environ.get("NO_COLOR") and sys.stdout.isatty()
    paint = (lambda code, s: f"\033[{code}m{s}\033[0m") if color else (lambda code, s: s)

    # 先试绑定：端口被占用时与迁移前的提示、退出码（7）一致。
    probe = socket.socket()
    try:
        probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        probe.bind((args.host, args.port))
    except OSError as e:
        print(paint("31", f"启动失败: {e}"))
        if e.errno == errno.EADDRINUSE:
            print(paint("2", f"  端口 {args.port} 被占用，可用 --port 指定其他端口"))
        return 7
    finally:
        probe.close()

    import logging

    import uvicorn

    # 本服务自己的日志（含 LLM request/response/error 规范行）走 INFO；uvicorn 自身按 ADMIN_LOG_LEVEL。
    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(logging.Formatter("%(asctime)s %(levelname)s %(name)s %(message)s"))
    app_logger = logging.getLogger("hellotime_admin")
    app_logger.setLevel(logging.INFO)
    app_logger.addHandler(handler)
    app_logger.propagate = False

    print(paint("1", "\nHelloTime Pro · Web UI"))
    print(f"  监听: {paint('36', f'http://{args.host}:{args.port}')}")
    print(paint("2", f"  管理控制台: http://{args.host}:{args.port}/admin/"))
    print(paint("2", "  按 Ctrl+C 退出\n"), flush=True)
    if not args.no_open:
        try:
            import webbrowser
            webbrowser.open(f"http://{args.host}:{args.port}")
        except Exception:
            pass
    try:
        uvicorn.run("hellotime_admin.app:app", host=args.host, port=args.port,
                    log_level=os.environ.get("ADMIN_LOG_LEVEL", "warning"), access_log=False)
    except KeyboardInterrupt:
        pass
    print(paint("2", "\n已退出。"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
