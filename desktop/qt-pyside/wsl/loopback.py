"""WSL NAT 回环转接。子进程只读写隧道字节，Windows 端口仅监听回环。"""

import asyncio

WINDOWS_BRIDGE = """
import os, socket, sys, threading
s = socket.create_connection(("127.0.0.1", 19080))
def upload():
    try:
        while data := os.read(0, 65536):
            s.sendall(data)
    finally:
        s.shutdown(socket.SHUT_WR)
threading.Thread(target=upload, daemon=True).start()
while data := s.recv(65536):
    sys.stdout.buffer.write(data)
    sys.stdout.buffer.flush()
"""


async def relay(reader, writer):
    proc = await asyncio.create_subprocess_exec(
        "python.exe",
        "-u",
        "-c",
        WINDOWS_BRIDGE,
        stdin=asyncio.subprocess.PIPE,
        stdout=asyncio.subprocess.PIPE,
    )

    async def pump(src, dst):
        try:
            while chunk := await src.read(65536):
                dst.write(chunk)
                await dst.drain()
        except (BrokenPipeError, ConnectionResetError):
            pass
        finally:
            dst.close()

    try:
        await asyncio.gather(pump(reader, proc.stdin), pump(proc.stdout, writer))
    finally:
        await proc.wait()


async def main():
    async with await asyncio.start_server(relay, "127.0.0.1", 9080) as server:
        await server.serve_forever()


if __name__ == "__main__":
    asyncio.run(main())
