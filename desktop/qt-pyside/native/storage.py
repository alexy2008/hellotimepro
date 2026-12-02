import asyncio
import json
import os
import sys
import tempfile
from pathlib import Path

import keyring


def directory(variable, fallback):
    return Path(os.environ.get(variable) or Path.home() / fallback) / "hellotime-pro"


def load(path):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return {}


def save(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(
        mode="w", encoding="utf-8", dir=path.parent, delete=False
    ) as f:
        json.dump(data, f, ensure_ascii=False)
    os.replace(f.name, path)


class Credentials:
    def __init__(self, tour_dir=None):
        self.file = directory("XDG_DATA_HOME", ".local/share") / "auth.json"
        self.service = "io.hellotime.Pro"
        if tour_dir:
            self.file = Path(tour_dir) / ".session" / "auth.json"
            self.service += ".Snapshot." + str(os.getpid())
        self.backend = None
        self.lock = asyncio.Lock()
        self.label = "正在检测密钥环"

    def read(self):
        try:
            if sys.platform.startswith("linux"):
                from keyring.backends.SecretService import Keyring

                backend = Keyring()
            else:
                backend = keyring.get_keyring()
            value = backend.get_password(self.service, "session")
            self.backend = backend
            self.label = "系统密钥环"
            if value:
                return json.loads(value)
        except Exception:
            self.backend = None
        if self.backend is None:
            self.label = "本地文件（0600）"
        return load(self.file)

    def write(self, data):
        if self.backend:
            try:
                if data:
                    self.backend.set_password(self.service, "session", json.dumps(data))
                elif self.backend.get_password(self.service, "session"):
                    self.backend.delete_password(self.service, "session")
                self.file.unlink(missing_ok=True)
                return
            except Exception:
                self.backend = None
                self.label = "本地文件（0600）"
        if data:
            save(self.file, data)
        else:
            self.file.unlink(missing_ok=True)

    async def persist(self, data):
        async with self.lock:
            await asyncio.get_running_loop().run_in_executor(None, self.write, data)
