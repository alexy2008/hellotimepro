import asyncio
import os
from datetime import timedelta

from hellotime_core.formatting import now


async def tour(app, dest):
    dest.mkdir(parents=True, exist_ok=True)

    async def wait(test, message, timeout=24):
        async with asyncio.timeout(timeout):
            while not test():
                await asyncio.sleep(0.06)
        if app.s["error"]:
            raise RuntimeError(message + " · " + app.s["error"])

    async def shot(name, settle=0.24):
        await asyncio.sleep(settle)
        image = app.window.grabWindow()
        if image.isNull() or not image.save(str(dest / (name + ".png"))):
            raise RuntimeError("截图失败 " + name)
        print("截图", name, flush=True)

    async def visit(page):
        app.navigate(page)
        await wait(lambda: not app.s["busy"] and app.s["page"] == page, page)

    if os.getenv("HT_SNAPSHOT_EMAIL") and os.getenv("HT_SNAPSHOT_PASSWORD"):
        await app.auth(
            {
                "email": os.environ["HT_SNAPSHOT_EMAIL"],
                "password": os.environ["HT_SNAPSHOT_PASSWORD"],
            }
        )
    await visit("home")
    print(
        "图形设备",
        app.s["render"],
        "凭据",
        app.s["credential"],
        "托盘宿主",
        app.s["trayHost"],
        flush=True,
    )
    await shot("01-home")
    await visit("plaza")
    await shot("02-plaza")
    for status in ("unopened", "opened"):
        app.search("", "new", status, 1)
        await wait(lambda: not app.s["busy"], status)
        items = app.s["plaza"]["items"]
        if items:
            app.detail(items[0]["code"])
            await wait(lambda: bool(app.s["detail"]), "详情")
            await shot("03-detail-" + status)
    for page in (
        "open",
        "about",
        *(("mine", "favs", "settings", "create") if app.session.user else ()),
    ):
        await visit(page)
        await shot("04-" + page)
        if page == "about":
            from PySide6.QtCore import QObject

            about = app.window.findChild(QObject, "aboutPage")
            scroll = about.property("contentItem")
            bottom = max(0, scroll.property("contentHeight") - scroll.height())
            scroll.setProperty("contentY", bottom / 2)
            await shot("04-about-stack")
            scroll.setProperty("contentY", bottom)
            await shot("04-about-features")
            scroll.setProperty("contentY", 0)
            previous_width = app.window.width()
            app.window.setWidth(510)
            await shot("04-about-narrow")
            app.window.setWidth(previous_width)
        if page == "open" and app.s["sealed"]:
            expected = app.s["sealed"][0]["code"]
            app.code_input(expected, True)
            await wait(
                lambda: (
                    app.s["page"] == "detail"
                    and app.s["detail"].get("code") == expected
                ),
                "凭码开启",
            )
            await shot("04-by-code")
    await visit("home")
    app.window.setWidth(510)
    await shot("05-narrow")
    app.window.setWidth(1180)
    app.export_dialog("")
    await shot("06-export")
    app.dialog("")
    if os.getenv("HT_SNAPSHOT_WRITE") != "1":
        return
    if not app.session.user:
        raise RuntimeError("写路径巡检需要通过环境变量提供演示账号")
    await visit("create")
    app.writer.edit(
        title="花期 · 写给一分钟后的我",
        content="封存时，窗外的风刚好停了。\n愿你打开这封信时，还记得此刻。",
        at=now() + timedelta(seconds=70),
        in_plaza=False,
    )
    await app.seal()
    c = app.s["receipt"]
    try:
        await shot("07-sealing", 1.3)
        await wait(lambda: app.s["dialog"] == "receipt", "回执")
        await shot("08-receipt", 0.65)
        app.export_dialog("")
        assert app.s["exportCode"] == c["code"]
        await shot("08-receipt-export")
        app.detail(c["code"])
        await wait(lambda: bool(app.s["detail"]), "倒计时")
        await asyncio.sleep(10)
        await shot("09-last-minute")
        await wait(lambda: app.s["detail"].get("isOpened"), "自动开启", 80)
        await shot("10-bloom", 0.85)
        await shot("11-letter", 2.3)
        await app.favorite()
        await app.favorite()
        from PySide6.QtCore import QUrl

        for fmt in ("json", "md", "png"):
            app.export_dialog("")
            await app.resolve_export({"code": c["code"], "format": fmt})
            await asyncio.sleep(0.15)
            path = dest / ("capsule-" + c["code"] + "." + fmt)
            app.save_export(QUrl.fromLocalFile(str(path)))
            await wait(path.exists, "导出 " + fmt)
    finally:
        await app.api.request("me/capsules/" + c["id"], "DELETE")
        print("已删除巡检胶囊", c["code"], flush=True)
