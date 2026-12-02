import asyncio
import os
import re
import sys
from datetime import UTC, datetime
from pathlib import Path

from PySide6.QtCore import Property, QObject, QStandardPaths, Qt, QUrl, Signal, Slot
from PySide6.QtGui import QGuiApplication
from PySide6.QtWidgets import QMenu, QSystemTrayIcon

from hellotime_core.client import ApiError, Client, Session
from hellotime_core.formatting import (
    clipboard,
    export_text,
    nickname_valid,
    normalize,
    now,
    parse,
    password_valid,
    preset,
    span,
)
from hellotime_core.stores import Catalog, Draft, MyList, Writer

from .linux import appearance
from .storage import Credentials, directory, load, save


class Controller(QObject):
    changed = Signal()
    feedback = Signal(str, "QVariantMap")
    quit = Signal()

    def __init__(self, tour_dir=None):
        super().__init__()
        self.tour_dir = tour_dir
        self.tasks, self.saves = set(), set()
        self.jobs = {}
        self.window = None
        self.closing = False
        self.session = Session()
        self.api = Client(self.session, os.environ.get("HELLO_API_BASE") or "http://127.0.0.1:9080")
        self.catalog = Catalog(self.api)
        self.vault = Credentials(tour_dir)
        self.writer = Writer(self.api, self.draft_changed)
        self.pref_path = directory("XDG_CONFIG_HOME", ".config") / "prefs.json"
        prefs = {} if tour_dir else load(self.pref_path)
        self.s = dict(
            page="home",
            previous="home",
            auth={},
            health={},
            home={},
            plaza={},
            detail={},
            prefs={"appearance": "system", "sidebar": True, "tray": True, **prefs},
            account={},
            rows=[],
            total=0,
            receipt={},
            topics=[],
            avatars=[],
            soon=[],
            sealed=[],
            query="",
            sort="new",
            status="all",
            pageNumber=1,
            error="",
            busy=False,
            formError="",
            codeError="",
            codeOK=False,
            writing=False,
            aiNote="",
            dialog="",
            initialized=False,
            exportCode="",
            exportSource="",
            exportError="",
            exportPath="",
            draftWarn=False,
            trayHost=QSystemTrayIcon.isSystemTrayAvailable(),
            credential=self.vault.label,
            backend="后端离线",
            render="",
            accent="#3584e4",
            reduced=False,
            csd=sys.platform.startswith("linux")
            and "KDE" not in os.getenv("XDG_CURRENT_DESKTOP", "").upper(),
            buttons=":minimize,maximize,close",
            needTitle="",
            removing="",
        )
        if tour_dir:
            self.s["prefs"]["appearance"] = os.environ.get(
                "HT_SNAPSHOT_APPEARANCE", "system"
            )
        self.tray = QSystemTrayIcon(self)
        self.menu = QMenu()
        self.menu.aboutToShow.connect(self.tray_menu)
        self.tray.setContextMenu(self.menu)
        self.tray.activated.connect(
            lambda why: (
                self.activate("show") if why == QSystemTrayIcon.Trigger else None
            )
        )
        self.history = []
        self.listing = None
        self.export_data = None
        self.login_target = ""
        self.draft_changed()
        self.session.changed = self.session_changed

    @Property("QVariantMap", notify=changed)
    def state(self):
        return self.s

    def update(self, **fields):
        self.s.update(fields)
        self.changed.emit()

    def draft_changed(self):
        d = self.writer.draft
        self.update(
            draft=dict(
                title=d.title,
                content=d.content,
                at=d.at.timestamp() * 1000,
                inPlaza=d.in_plaza,
            ),
            submitting=self.writer.submitting,
        )

    def spawn(self, coro, key="", error="error"):
        if self.closing:
            coro.close()
            return
        if key:
            self.cancel(key)

        async def run():
            try:
                return await coro
            except (ApiError, ValueError, OSError) as exc:
                self.update(**{error: str(exc)})
            finally:
                if key and self.jobs.get(key) is asyncio.current_task():
                    self.jobs.pop(key, None)

        task = asyncio.create_task(run())
        # 一个尚未开始执行的包装任务也可能立即被取消。
        task.add_done_callback(lambda t: (self.tasks.discard(t), coro.close()))
        self.tasks.add(task)
        if key:
            self.jobs[key] = task
        return task

    def cancel(self, key):
        task = self.jobs.pop(key, None)
        if task and task is not asyncio.current_task():
            task.cancel()

    def session_changed(self):
        user = self.session.user
        if self.s["auth"].get("id") != user.get("id"):
            for key in (
                "page",
                "ai",
                "topics",
                "soon",
                "code",
                "poll",
                "more",
                "favorite",
                "profile",
            ):
                self.cancel(key)
            self.writer = Writer(self.api, self.draft_changed)
            self.listing = None
            self.update(account={}, rows=[], soon=[], receipt={}, sealed=[], detail={})
            self.draft_changed()
            self.export_data = None
            self.history.clear()
            if not user and self.s["page"] in ("create", "mine", "favs", "settings"):
                self.navigate("home")
        self.update(auth=user)
        task = asyncio.create_task(self.vault.persist(self.session.remember()))
        self.saves.add(task)
        task.add_done_callback(self.saves.discard)

    async def start(self):
        await self.refresh_appearance()
        saved = await asyncio.to_thread(self.vault.read)
        if saved:
            self.session.refresh = saved.get("refreshToken", "")
            self.session.user = saved.get("user", {})
            self.update(auth=self.session.user)
            try:
                self.session.user = await self.api.request("me")
                self.session_changed()
            except ApiError:
                pass
        self.update(credential=self.vault.label, initialized=True)
        self.navigate("home")
        self.spawn(self.monitor(), "health")
        self.spawn(self.avatars(), "avatars")
        self.spawn(self.upcoming(), "soon")

    async def avatars(self):
        self.update(avatars=await self.api.request("avatars", auth=False))

    async def refresh_appearance(self):
        values = await asyncio.to_thread(appearance)
        if os.getenv("HT_MOTION", "system") == "system":
            style = QGuiApplication.styleHints()
            hints = style.accessibility()
            values["reduced"] |= (
                hints.motionPreference() == Qt.MotionPreference.ReducedMotion
            )
        self.update(**values)

    @Slot(str, result=str)
    def assetUrl(self, path):
        return str(self.api.http.base_url.join(path))

    @Slot()
    def retryHealth(self):
        self.spawn(self.check_health(), "health-check")

    async def check_health(self):
        try:
            h = await self.catalog.health()
            items = h["stack"]["items"]
            framework = next(
                (i["name"] for i in items if i["role"] in ("framework", "框架")), ""
            )
            self.update(
                health=h,
                backend=framework
                or (items[1]["name"] if len(items) > 1 else h["service"]),
            )
        except ApiError:
            self.update(health={}, backend="后端离线")

    async def monitor(self):
        while True:
            await self.check_health()
            await asyncio.sleep(30)
            await self.refresh_appearance()

    async def upcoming(self):
        if not self.session.user:
            return

        async def collect(path):
            page, result = 1, []
            while True:
                data = await self.api.request(
                    path, params={"page": page, "pageSize": 50}
                )
                result.extend(c for c in data["items"] if not c["isOpened"])
                if page >= data["pagination"]["totalPages"]:
                    return result
                page += 1

        mine, favs = await asyncio.gather(
            collect("me/capsules"), collect("me/favorites")
        )
        items = {c["id"]: c for c in mine + favs}
        self.update(soon=sorted(items.values(), key=lambda c: parse(c["openAt"]))[:3])

    @Slot(str)
    def activate(self, action, *, relaunch=False):
        if self.window is not None:
            window = self.window
            state = window.windowState()
            if (relaunch and os.getenv("WSL_DISTRO_NAME")
                    and QGuiApplication.platformName().startswith("wayland")):
                # WSLg 可能已丢失 Windows 端的窗口，但 Qt 仍标记为可见。
                # 重新映射现有 surface，让 WSLg 重建窗口，保留页面与草稿。
                window.hide()
            if state == Qt.WindowState.WindowMinimized:
                window.showNormal()
            elif state == Qt.WindowState.WindowMaximized:
                window.showMaximized()
            elif state == Qt.WindowState.WindowFullScreen:
                window.showFullScreen()
            else:
                window.show()
            self.window.raise_()
            self.window.requestActivate()
        if action == "export":
            self.export_dialog("")
        elif action in ("create", "open"):
            self.navigate(action)

    def tray_menu(self):
        self.menu.clear()
        self.menu.addAction("Qt Quick × " + self.s["backend"]).setEnabled(False)
        for c in self.s["soon"]:
            left = (parse(c["openAt"]) - now()).total_seconds()
            if left > 0:
                label = c["title"] + " · " + span(left)
                self.menu.addAction(
                    label,
                    lambda code=c["code"]: (self.activate("show"), self.detail(code)),
                )
        self.menu.addSeparator()
        for page, label in (
            ("create", "写一枚…"),
            ("open", "开启胶囊…"),
            ("export", "导出胶囊…"),
            ("show", "显示主窗口"),
        ):
            self.menu.addAction(label, lambda p=page: self.activate(p))
        self.menu.addAction("退出 HelloTime Pro", self.quit.emit)

    @Slot(str, "QVariant")
    def preference(self, key, value):
        self.s["prefs"][key] = value
        if not self.tour_dir:
            save(self.pref_path, self.s["prefs"])
        self.tray.setVisible(
            bool(self.s["trayHost"] and self.s["prefs"]["tray"] and not self.tour_dir)
        )
        self.changed.emit()

    @Slot(str)
    def navigate(self, page):
        if page in ("create", "mine", "favs", "settings") and not self.session.user:
            self.login_target = page
            self.update(
                dialog="need" if page == "create" else "auth",
                needTitle="登录后才能写胶囊",
                formError="",
            )
            return
        prior = self.s["page"]
        if page != prior:
            self.history.append((prior, self.s["detail"].get("code", "")))
        for key in ("page", "ai", "topics", "poll", "code", "more", "due"):
            self.cancel(key)
        self.writer.revision += 1
        self.update(
            page=page,
            previous=prior,
            dialog="",
            error="",
            formError="",
            codeError="",
            writing=False,
            codeOK=False,
            busy=True,
            rows=[],
            total=0,
        )
        self.spawn(self.load_page(page), "page")

    async def load_page(self, page):
        try:
            if page == "home":
                data = await self.catalog.home()
                self.update(home=data)
                self.refresh_on_due(page, data["items"] + [data["featured"]])
            elif page == "plaza":
                data = await self.catalog.plaza(
                    self.s["query"],
                    self.s["sort"],
                    self.s["status"],
                    self.s["pageNumber"],
                )
                self.update(plaza=data, pageNumber=data["pagination"]["page"])
                self.refresh_on_due(page, data["items"])
            elif page == "open" and self.session.user:
                data = await self.api.request("me/capsules", params={"pageSize": 3})
                self.update(sealed=data["items"])
            elif page == "create":
                self.spawn(self.topics(), "topics")
            elif page in ("mine", "favs", "settings"):
                self.update(account=await self.api.request("me/stats"))
                if page != "settings":
                    self.listing = MyList(
                        self.api,
                        "me/" + ("capsules" if page == "mine" else "favorites"),
                    )
                    await self.more()
        finally:
            if self.s["page"] == page:
                self.update(busy=False)

    def refresh_on_due(self, page, items):
        dates = [parse(c["openAt"]) for c in items if c and not c["isOpened"]]
        if not dates:
            return

        async def due():
            until = min(dates)
            while (seconds := (until - now()).total_seconds()) > 0:
                await asyncio.sleep(min(60, seconds))
            await asyncio.sleep(1)
            if self.s["page"] == page:
                self.spawn(self.load_page(page), "page")

        self.spawn(due(), "due")

    @Slot()
    def back(self):
        if self.history:
            page, code = self.history.pop()
            before = len(self.history)
            if page == "detail" and code:
                self.detail(code)
            else:
                self.navigate(page)
            del self.history[before:]

    @Slot(str, str, str, int)
    def search(self, q, sort, status, page):
        self.update(query=q[:50], sort=sort, status=status, pageNumber=page, plaza={})
        self.navigate("plaza")

    async def more(self):
        current = self.listing
        if current:
            await current.more()
            if self.listing is current:
                self.update(rows=current.items, total=current.total)

    @Slot(str)
    def detail(self, code):
        self.navigate("detail")
        self.update(detail={}, detailCode=code, busy=True)
        self.spawn(self.load_detail(code), "page")

    async def load_detail(self, code):
        try:
            c = await self.catalog.capsule(code)
            self.show_capsule(c)
        except ApiError as exc:
            self.update(
                error="查无此胶囊" if exc.status == 404 else str(exc),
                missing=exc.status == 404,
            )
        finally:
            self.update(busy=False)

    def show_capsule(self, c):
        self.update(detail=c, detailCode=c["code"], missing=False, error="", busy=False)
        if not c["isOpened"]:
            self.spawn(self.poll(c), "poll")

    async def poll(self, c):
        while (remaining := (parse(c["openAt"]) - now()).total_seconds()) > 0:
            await asyncio.sleep(min(remaining, 60))
        try:
            opened = await self.catalog.await_open(c["code"])
            self.update(detail=opened)
            self.feedback.emit("bloom", {})
        except ApiError:
            self.update(detail={}, missing=True, error="查无此胶囊")

    @Slot(str, bool)
    def code_input(self, text, submit):
        self.cancel("code")
        code = normalize(text)
        self.update(codeError="", codeOK=False)
        if len(code) == 8:

            async def check():
                try:
                    c = await self.catalog.by_input(code)
                except (ApiError, ValueError) as e:
                    self.update(codeError=str(e))
                    return
                self.update(codeOK=True)
                await asyncio.sleep(0.28)
                self.navigate("detail")
                self.cancel("page")
                self.show_capsule(c)
                if c["isOpened"]:
                    self.feedback.emit("bloom", {})

            self.spawn(check(), "code")
        elif submit:
            self.update(codeError="胶囊码是 8 位大写字母与数字")

    async def favorite(self):
        if not self.session.user:
            self.login_target = "favorite"
            self.update(dialog="need", needTitle="登录后才能收藏")
            return
        c = self.s["detail"].copy()
        if c["favoritedByMe"]:
            await self.api.request("me/favorites/" + c["id"], "DELETE")
            c["favoriteCount"] = max(0, c["favoriteCount"] - 1)
        else:
            result = await self.api.request(
                "me/favorites", "POST", json={"capsuleId": c["id"]}
            )
            c["favoriteCount"] = result["favoriteCount"]
        c["favoritedByMe"] = not c["favoritedByMe"]
        if self.s["detail"].get("id") == c["id"]:
            self.update(detail=c)
            self.feedback.emit("petals", {})
        self.spawn(self.upcoming(), "soon")

    @Slot(str, "QVariant")
    def edit(self, key, value):
        if key == "at":
            value = datetime.fromtimestamp(value / 1000, UTC)
        self.cancel("ai")
        self.update(writing=False, aiNote="")
        self.writer.edit(**{key: value})

    @Slot(str)
    def choose(self, key):
        self.edit("at", preset(key, now()).timestamp() * 1000)

    @Slot(float, result=str)
    def duration(self, seconds):
        return span(seconds)

    async def topics(self):
        try:
            data = await self.api.request(
                "capsule-recommendations", params={"count": 4}, auth=False
            )
            if data["items"]:
                self.update(topics=data["items"])
        except ApiError:
            pass

    async def ai(self):
        self.update(writing=True, aiNote="", formError="")
        try:
            result = await self.writer.suggest(self.s["reduced"])
            if result:
                self.update(
                    aiNote=f"已为你代笔，建议 {result['openInDays']} 天后开启 · 来源 {result['generatedBy']}"
                )
        finally:
            self.update(writing=False)

    async def seal(self):
        writer = self.writer
        self.cancel("ai")
        self.update(writing=False, formError="")
        result = await writer.submit()
        if result and writer is self.writer:
            self.update(receipt=result)
            if self.s["page"] == "create":
                self.update(dialog="seal")
            self.spawn(self.upcoming(), "soon")

    async def auth(self, fields):
        register = fields.pop("register", False)
        if not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", fields.get("email", "")):
            raise ValueError("请输入有效的邮箱地址")
        if register:
            if not nickname_valid(fields["nickname"]):
                raise ValueError("昵称须为 2–20 位字母、数字、下划线或连字符")
            if not password_valid(fields["password"]):
                raise ValueError("密码至少 8 位，且同时包含字母和数字")
        else:
            fields = {k: fields[k] for k in ("email", "password")}
        tokens = await self.api.request(
            "auth/" + ("register" if register else "login"),
            "POST",
            auth=False,
            json=fields,
        )
        code = self.s.get("detailCode")
        self.session.replace(tokens)
        target, self.login_target = self.login_target, ""
        if target == "favorite" or (not target and self.s["page"] == "detail"):
            self.detail(code)
        else:
            self.navigate(target or self.s["page"])
        self.spawn(self.upcoming(), "soon")

    async def logout(self):
        token = self.session.refresh
        self.session.replace()
        self.navigate("home")
        if token:
            await self.api.request(
                "auth/logout", "POST", auth=False, json={"refreshToken": token}
            )

    async def profile(self, fields):
        if not nickname_valid(fields["nickname"]):
            raise ValueError("昵称须为 2–20 位字母、数字、下划线或连字符")
        user = await self.api.request("me", "PATCH", json=fields)
        self.session.user = user
        self.session_changed()
        self.feedback.emit("toast", {"text": "资料已更新"})

    async def password(self, fields):
        if not password_valid(fields["newPassword"]):
            raise ValueError("新密码至少 8 位，且同时包含字母和数字")
        if fields.pop("confirm") != fields["newPassword"]:
            raise ValueError("两次输入的新密码不一致")
        await self.api.request("me/password", "POST", json=fields)
        self.update(formError="密码已更新。3 秒后将自动登出，请用新密码重新登录。")
        await asyncio.sleep(3)
        self.session.replace()
        self.navigate("home")
        self.dialog("auth")

    async def remove(self, capsule_id):
        current = self.listing
        if not current:
            return
        await current.remove(capsule_id)
        if current is self.listing:
            self.update(removing=capsule_id, dialog="")
            await asyncio.sleep(0.18)
        if current is self.listing:
            self.update(rows=current.items, total=current.total, removing="")
            self.update(account=await self.api.request("me/stats"))
        self.spawn(self.upcoming(), "soon")

    @Slot(str)
    def dialog(self, name):
        if name == "auth" and not self.s["avatars"]:
            self.spawn(self.avatars(), "avatars", "formError")
        if name == "" and self.s["dialog"] in ("auth", "need"):
            self.login_target = ""
        self.update(dialog=name, formError="")

    @Slot(str)
    def copy(self, text):
        QGuiApplication.clipboard().setText(text)
        self.feedback.emit("toast", {"text": "已复制胶囊码"})

    @Slot(str)
    def export_dialog(self, selected):
        c, source = selected, "已从所选胶囊带入"
        if not c and self.s["page"] == "detail":
            c, source = self.s["detail"].get("code", ""), "已从当前胶囊页带入"
        if not c and self.s["dialog"] in ("receipt", "seal"):
            c, source = self.s["receipt"].get("code", ""), "已从刚封存的回执带入"
        if not c:
            c, source = clipboard(QGuiApplication.clipboard().text()), "已从剪贴板带入"
        draft = self.writer.draft
        self.update(
            dialog="export",
            exportCode=c,
            exportSource=source if c else "",
            draftWarn=self.s["page"] == "create"
            and self.s["dialog"] not in ("receipt", "seal")
            and bool(draft.title.strip() or draft.content.strip()),
            exportError="",
            exportPath="",
        )

    async def resolve_export(self, fields):
        code, fmt = fields["code"], fields["format"]
        if not re.fullmatch("[A-Z0-9]{8}", code):
            raise ValueError("胶囊码是 8 位大写字母与数字")
        try:
            async with asyncio.timeout(20):
                c = await self.catalog.capsule(code)
        except TimeoutError:
            raise ValueError("导出超时，请重试")
        except ApiError as exc:
            raise ValueError("查无此胶囊" if exc.status == 404 else str(exc))
        if self.s["draftWarn"]:
            self.writer.draft = Draft()
            self.draft_changed()
        if self.s["page"] != "detail" or self.s["detail"].get("code") != code:
            self.navigate("detail")
            self.cancel("page")
        self.show_capsule(c)
        self.export_data = c, fmt
        dest = (
            Path(QStandardPaths.writableLocation(QStandardPaths.DownloadLocation))
            / f"capsule-{code}.{fmt}"
        )
        self.update(dialog="export", exportCode=code, draftWarn=False)
        return dest

    async def prepare_export(self, fields):
        dest = await self.resolve_export(fields)
        self.feedback.emit(
            "save",
            {
                "url": QUrl.fromLocalFile(str(dest)).toString(),
                "format": fields["format"],
            },
        )

    @Slot(QUrl)
    def save_export(self, url):
        path = Path(url.toLocalFile())
        c, fmt = self.export_data
        if fmt == "png":
            self.window.update()
            self.feedback.emit("grab", {"path": str(path)})
            self.window.grabWindow()  # 促使被保存浮层遮挡的窗口也提交这一帧。
        else:
            try:
                path.write_text(export_text(c, fmt, now()), encoding="utf-8")
                self.saved(str(path), True)
            except OSError as exc:
                self.update(exportError=str(exc))

    @Slot(str, bool)
    def saved(self, path, ok):
        self.update(exportPath=path if ok else "", exportError="" if ok else "保存失败")

    @Slot(str, "QVariantMap")
    def action(self, key, fields):
        if key in self.jobs and key not in ("topics",):
            return
        self.update(formError="", exportError="")
        actions = {
            "ai": self.ai,
            "seal": self.seal,
            "favorite": self.favorite,
            "topics": self.topics,
            "more": self.more,
            "auth": lambda: self.auth(fields),
            "logout": self.logout,
            "profile": lambda: self.profile(fields),
            "password": lambda: self.password(fields),
            "remove": lambda: self.remove(fields["id"]),
            "export": lambda: self.prepare_export(fields),
        }
        self.spawn(
            actions[key](), key, "exportError" if key == "export" else "formError"
        )

    async def close(self):
        self.closing = True
        for task in list(self.tasks):
            task.cancel()
        await asyncio.gather(*self.tasks, return_exceptions=True)
        await self.api.close()
        await asyncio.gather(*self.saves, return_exceptions=True)
        if self.tour_dir:
            await self.vault.persist({})
        self.tray.hide()
