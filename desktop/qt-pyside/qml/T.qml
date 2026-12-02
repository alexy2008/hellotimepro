pragma Singleton
import QtQuick

QtObject {
    id: theme
    property var app: null
    readonly property var s: app ? app.state : ({
            prefs: {},
            draft: {},
            auth: {},
            health: {},
            detail: {},
            home: {},
            plaza: {},
            account: {},
            receipt: {}
        })
    property bool systemDark: Application.styleHints.colorScheme === Qt.Dark
    readonly property bool dark: s.prefs.appearance === "dark" || (s.prefs.appearance === "system" && systemDark)
    readonly property color bg: dark ? "#222226" : "#fafafb"
    readonly property color side: dark ? "#2e2e32" : "#ebebed"
    readonly property color card: dark ? "#343437" : "#ffffff"
    readonly property color line: dark ? "#515153" : "#dedee0"
    readonly property color button: dark ? "#46464a" : "#e8e8eb"
    readonly property color ink: dark ? "#f3f3f0" : "#303033"
    readonly property color dim: dark ? "#bab9b6" : "#67666a"
    readonly property color accent: s.accent || "#3584e4"
    readonly property color soil: dark ? "#d9b896" : "#865e3c"
    readonly property color green: dark ? "#8ff0a4" : "#1b8553"
    readonly property color paper: dark ? "#38312d" : "#f4ece2"
    readonly property color letter: dark ? "#273a31" : "#e1f1e5"
    readonly property color bad: dark ? "#ff927e" : "#b41d30"
    readonly property var nav: [["home", "首页", "home"], ["plaza", "胶囊广场", "plaza"], ["create", "写一枚", "create"], ["open", "开启胶囊", "open"], ["mine", "我创建的", "mine"], ["favs", "我收藏的", "heart"], ["settings", "账号设置", "user"], ["about", "关于", "info"]]
    property double clock: Date.now()
    property Timer timer: Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: theme.clock = Date.now()
    }
    function time(raw) {
        return raw ? Qt.formatDateTime(new Date(raw), "yyyy.MM.dd hh:mm") : "—";
    }
    function left(c) {
        return Math.max(0, (Date.parse(c.openAt) - clock) / 1000);
    }
    function shortCountdown(seconds) {
        const s = Math.max(0, Math.floor(seconds)), days = Math.floor(s / 86400);
        if (days > 0)
            return days + " 天 " + Math.floor(s % 86400 / 3600) + " 小时";
        return [Math.floor(s / 3600), Math.floor(s / 60) % 60, s % 60].map(x => String(x).padStart(2, "0")).join(":");
    }
    function duration(sec) {
        return app ? app.duration(sec) : "";
    }
    function act(key, fields) {
        if (app)
            app.action(key, fields || {});
    }
    function go(page) {
        if (app)
            app.navigate(page);
    }
    function title(page) {
        return (nav.find(n => n[0] === page) || ["", "胶囊详情"])[1];
    }
}
