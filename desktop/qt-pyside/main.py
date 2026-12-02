import argparse
import asyncio
import os
import signal
import sys
import traceback
from pathlib import Path

from PySide6.QtCore import QEventLoop as QtLoop
from PySide6.QtCore import QTimer, QUrl
from PySide6.QtGui import QIcon
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtQuickControls2 import QQuickStyle
from PySide6.QtWidgets import QApplication
from qasync import QEventLoop

from native.controller import Controller
from native.linux import ApplicationService

ROOT = Path(__file__).resolve().parent


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--action", choices=["show", "create", "open", "export"], default="show"
    )
    args = parser.parse_args()
    tour_dir = os.getenv("HT_SNAPSHOT_DIR") if __debug__ else None
    app = QApplication(sys.argv[:1])
    icon = QIcon(str(ROOT.parents[1] / "spec/desktop/icon.png"))
    app.setWindowIcon(icon)
    app.setApplicationName("HelloTime Pro")
    app.setDesktopFileName("io.hellotime.Pro")
    app.setQuitOnLastWindowClosed(False)
    QQuickStyle.setStyle("Basic")
    controller = Controller(tour_dir)
    service = ApplicationService(lambda action: controller.activate(action, relaunch=True))
    if (
        sys.platform.startswith("linux")
        and not tour_dir
        and not service.primary(args.action)
    ):
        asyncio.run(controller.api.close())
        return 0
    loop = QEventLoop(app)
    asyncio.set_event_loop(loop)
    engine = QQmlApplicationEngine()
    engine.setInitialProperties({"backend": controller})
    engine.load(QUrl.fromLocalFile(str(ROOT / "qml/Main.qml")))
    if not engine.rootObjects():
        loop.run_until_complete(controller.api.close())
        loop.close()
        return 1
    window = controller.window = engine.rootObjects()[0]
    controller.tray.setIcon(icon)
    exit_code = 0
    tour_finished = False
    finished = False
    closing_task = None

    async def shutdown():
        nonlocal finished
        await controller.close()
        finished = True

    def begin():
        nonlocal closing_task
        if not closing_task:
            closing_task = loop.create_task(shutdown())
            closing_task.add_done_callback(lambda _: loop.stop())

    def about_to_quit():
        # 系统直接发起退出时，在 Qt 停止派发事件前排空异步清理。
        nonlocal closing_task
        if finished:
            return
        drain = QtLoop()
        if closing_task is None:
            closing_task = loop.create_task(shutdown())
        closing_task.add_done_callback(lambda _: drain.quit())
        drain.exec()

    app.aboutToQuit.connect(about_to_quit)
    controller.quit.connect(begin)
    for sig in (signal.SIGINT, signal.SIGTERM):
        signal.signal(sig, lambda *_: QTimer.singleShot(0, begin))
    heartbeat = QTimer()
    heartbeat.setInterval(200)
    heartbeat.timeout.connect(lambda: None)
    heartbeat.start()

    async def start():
        nonlocal exit_code, tour_finished
        try:
            await controller.start()
            for _ in range(40):
                if window.isExposed() and window.rhi():
                    break
                await asyncio.sleep(0.05)
            rhi = window.rhi()
            renderer = (
                str(rhi.backendName(), "ascii")
                if rhi and isinstance(rhi.backendName(), bytes)
                else str(rhi.backendName())
                if rhi
                else "Qt Quick"
            )
            if rhi:
                driver = rhi.driverInfo()
                name = bytes(driver.deviceName).decode(errors="replace")
                renderer += " · " + name
            controller.update(render=renderer)
            controller.preference("tray", controller.s["prefs"]["tray"])
            controller.activate(args.action)
            if tour_dir:
                from native.tour import tour

                await tour(controller, Path(tour_dir))
                tour_finished = True
                print("巡检完成", flush=True)
                begin()
        except asyncio.CancelledError:
            raise
        except Exception:
            traceback.print_exc()
            exit_code = 1
            begin()

    loop.call_soon(lambda: controller.spawn(start(), "start"))
    try:
        loop.run_forever()
        if closing_task:
            closing_task.result()
    finally:
        controller.window = None
        loop.close()
        asyncio.set_event_loop(None)
    return 1 if tour_dir and not tour_finished else exit_code


if __name__ == "__main__":
    sys.exit(main())
