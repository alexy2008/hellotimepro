"""生成本机开发用 .app，Dock 与 Finder 从包内读取名称和图标。"""
import fcntl
import json
import plistlib
import subprocess
import sys
import sysconfig
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / ".build"
NAME = "HelloTime Pro"
APP = BUILD / (NAME + ".app")
ICON = ROOT.parents[1] / "spec/desktop/icon.png"
SOURCE = Path(__file__).with_name("launcher.c")


def python_library():
    prefix = Path(sys.base_prefix)
    if sysconfig.get_config_var("PYTHONFRAMEWORK"):
        return (prefix / sysconfig.get_config_var("PYTHONFRAMEWORK")).resolve(strict=True)
    return (Path(sysconfig.get_config_var("LIBDIR")) / sysconfig.get_config_var("LDLIBRARY")).resolve(strict=True)


def build():
    library = python_library()
    inputs = [Path(__file__), SOURCE, ICON, library]
    stamp = json.dumps([(str(p), p.stat().st_mtime_ns) for p in inputs])
    record = BUILD / "bundle-inputs.json"
    if APP.is_dir() and record.exists() and record.read_text() == stamp:
        return
    with tempfile.TemporaryDirectory(dir=BUILD) as tmp:
        staging = Path(tmp) / APP.name
        contents = staging / "Contents"
        resources = contents / "Resources"
        resources.mkdir(parents=True)
        binary = contents / "MacOS" / NAME
        binary.parent.mkdir()
        subprocess.run([
            "cc", str(SOURCE), "-I", sysconfig.get_path("include"),
            "-DPROJECT_ROOT=" + json.dumps(str(ROOT), ensure_ascii=False),
            str(library), "-Wl,-rpath," + str(library.parent), "-o", str(binary),
        ], check=True)
        (contents / "Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": "io.hellotime.Pro.qt-pyside",
            "CFBundleName": NAME, "CFBundleDisplayName": NAME,
            "CFBundleExecutable": NAME, "CFBundlePackageType": "APPL",
            "CFBundleIconFile": "AppIcon.icns", "CFBundleShortVersionString": "2.0.0",
            "CFBundleVersion": "2.0.0", "NSHighResolutionCapable": True,
        }))
        iconset = Path(tmp) / "AppIcon.iconset"
        iconset.mkdir()
        from PySide6.QtCore import Qt
        from PySide6.QtGui import QImage

        source = QImage(str(ICON))
        for size in (16, 32, 128, 256, 512):
            for scale, suffix in ((1, ""), (2, "@2x")):
                pixels = size * scale
                image = source.scaled(pixels, pixels, Qt.KeepAspectRatio, Qt.SmoothTransformation)
                if not image.save(str(iconset / f"icon_{size}x{size}{suffix}.png")):
                    raise RuntimeError("无法生成应用图标")
        subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(resources / "AppIcon.icns")], check=True)
        subprocess.run(["codesign", "--force", "--sign", "-", str(staging)], check=True)
        if APP.exists():
            APP.rename(Path(tmp) / "previous.app")
        staging.rename(APP)
        record.write_text(stamp)


if __name__ == "__main__":
    BUILD.mkdir(exist_ok=True)
    with (BUILD / "bundle.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        build()
