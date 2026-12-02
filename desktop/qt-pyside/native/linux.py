import configparser
import os
import sys
from pathlib import Path

from PySide6.QtDBus import (
    QDBus,
    QDBusArgument,
    QDBusConnection,
    QDBusInterface,
    QDBusMessage,
    QDBusVariant,
    QDBusVirtualObject,
)
from PySide6.QtGui import QColor

SERVICE = "io.hellotime.Pro"
PATH = "/io/hellotime/Pro"
INTERFACE = "org.freedesktop.Application"


def unwrap(value):
    while isinstance(value, QDBusVariant):
        value = value.variant()
    return value


def appearance():
    kde = "KDE" in os.getenv("XDG_CURRENT_DESKTOP", "").upper()
    accent, reduced, layout = "#3584e4", False, ":minimize,maximize,close"
    if sys.platform.startswith("linux"):
        portal = QDBusInterface(
            "org.freedesktop.portal.Desktop",
            "/org/freedesktop/portal/desktop",
            "org.freedesktop.portal.Settings",
            QDBusConnection.sessionBus(),
        )

        def read(group, setting):
            reply = portal.call("Read", group, setting)
            return (
                unwrap(reply.arguments()[0])
                if reply.type() == QDBusMessage.ReplyMessage
                else None
            )

        if portal.isValid():
            color = read("org.freedesktop.appearance", "accent-color")
            if isinstance(color, QDBusArgument):
                color.beginStructure()
                rgb = [color.asVariant() for _ in range(3)]
                color.endStructure()
                color = rgb
            if isinstance(color, (tuple, list)) and len(color) == 3:
                accent = QColor.fromRgbF(*color).name()
            animations = read("org.gnome.desktop.interface", "enable-animations")
            reduced = animations is False
            layout = read("org.gnome.desktop.wm.preferences", "button-layout") or layout
        if kde:
            config = configparser.ConfigParser(interpolation=None, strict=False)
            config.read(
                Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
                / "kdeglobals"
            )
            reduced = config.getfloat("KDE", "AnimationDurationFactor", fallback=1) == 0
    override = os.getenv("HT_MOTION", "system")
    return dict(
        accent=accent,
        reduced=reduced if override == "system" else override == "reduced",
        csd=sys.platform.startswith("linux") and not kde,
        buttons=layout,
    )


class ApplicationService(QDBusVirtualObject):
    def __init__(self, activate):
        super().__init__()
        self.activate = activate
        self.bus = QDBusConnection.sessionBus()

    def introspect(self, path):
        return (
            '<interface name="org.freedesktop.Application"><method name="Activate">'
            '<arg type="a{sv}" direction="in"/></method><method name="ActivateAction">'
            '<arg type="s" direction="in"/><arg type="av" direction="in"/>'
            '<arg type="a{sv}" direction="in"/></method><method name="Open">'
            '<arg type="as" direction="in"/><arg type="a{sv}" direction="in"/></method></interface>'
        )

    def handleMessage(self, msg, connection):
        if msg.interface() != INTERFACE or msg.member() not in (
            "Activate",
            "ActivateAction",
            "Open",
        ):
            return False
        action = msg.arguments()[0] if msg.member() == "ActivateAction" else "show"
        self.activate(action)
        connection.send(msg.createReply())
        return True

    def primary(self, action):
        if not self.bus.isConnected():
            return True
        if self.bus.registerService(SERVICE):
            if not self.bus.registerVirtualObject(PATH, self):
                raise RuntimeError("无法登记 D-Bus 应用对象")
            return True
        msg = QDBusMessage.createMethodCall(SERVICE, PATH, INTERFACE, "ActivateAction")
        msg.setArguments([action, [], {}])
        reply = self.bus.call(msg, QDBus.Block, 3000)
        if reply.type() == QDBusMessage.ErrorMessage:
            raise RuntimeError(reply.errorMessage())
        return False
