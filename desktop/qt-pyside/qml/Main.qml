pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window

ApplicationWindow {
    id: win
    required property var backend
    width: 1180
    height: 790
    minimumWidth: 370
    minimumHeight: 440
    visible: !!T.s.initialized
    title: T.title(T.s.page) + " — HelloTime Pro"
    color: T.bg
    flags: T.s.csd ? Qt.Window | Qt.FramelessWindowHint : Qt.Window
    palette.window: T.bg
    palette.windowText: T.ink
    palette.text: T.ink
    palette.buttonText: T.ink
    palette.button: T.button
    palette.base: T.card
    palette.highlight: T.accent
    readonly property bool narrow: width < 600
    property bool overlaySide: false
    property bool searching: false
    property string queryInput: ""
    readonly property var pages: ({
            home: "Browse",
            plaza: "Browse",
            create: "Create",
            detail: "Detail",
            open: "OpenPage",
            mine: "Account",
            favs: "Account",
            settings: "Account",
            about: "About"
        })
    property bool ready: false
    property var pageItem: loader.item
    Component.onCompleted: {
        T.app = backend;
        ready = true;
    }
    onClosing: close => {
        close.accepted = false;
        if (T.s.trayHost && T.s.prefs.tray)
            hide();
        else
            win.backend.quit();
    }
    function side() {
        if (narrow)
            overlaySide = !overlaySide;
        else
            win.backend.preference("sidebar", !T.s.prefs.sidebar);
    }
    function find() {
        if (T.s.page !== "plaza")
            T.go("plaza");
        searching = true;
        search.forceActiveFocus();
    }
    function nav(p) {
        overlaySide = false;
        T.go(p);
    }
    function shortcuts(key) {
        switch (key) {
        case "F9":
            side();
            break;
        case "F10":
            mainMenu.popup();
            break;
        case "Ctrl+F":
            find();
            break;
        case "Ctrl+E":
            win.backend.export_dialog("");
            break;
        case "Ctrl+N":
            nav("create");
            break;
        case "Ctrl+O":
            nav("open");
            break;
        case "Ctrl+,":
            nav("settings");
            break;
        case "Ctrl+?":
            win.backend.dialog("keys");
            break;
        case "Ctrl+Q":
            close();
            break;
        case "Alt+Left":
            win.backend.back();
            break;
        case "Delete":
            if (["mine", "favs"].includes(T.s.page))
                win.backend.feedback("delete", {});
            break;
        case "Escape":
            if (T.s.dialog)
                win.backend.dialog("");
            else if (overlaySide)
                overlaySide = false;
            else if (searching)
                searching = false;
            else if (T.s.page === "detail")
                win.backend.back();
            break;
        }
    }
    Repeater {
        model: ["F9", "F10", "Ctrl+F", "Ctrl+E", "Ctrl+N", "Ctrl+O", "Ctrl+,", "Ctrl+?", "Ctrl+Q", "Alt+Left", "Delete", "Escape"]
        Item {
            id: binding
            required property string modelData
            Shortcut {
                sequence: binding.modelData
                onActivated: win.shortcuts(binding.modelData)
            }
        }
    }
    Item {
        id: frame
        anchors.fill: parent
        Rectangle {
            id: sidebar
            z: win.narrow ? 4 : 1
            width: win.narrow ? (win.overlaySide ? 226 : 0) : (T.s.prefs.sidebar ? 216 : 0)
            height: parent.height
            clip: true
            color: T.side
            Behavior on width {
                NumberAnimation {
                    duration: T.s.reduced ? 0 : 170
                }
            }
            ColumnLayout {
                width: 216
                anchors {
                    top: parent.top
                    bottom: parent.bottom
                }
                spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: 9
                    Image {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        source: "icons/app-256.png"
                        sourceSize: Qt.size(60, 60)
                    }
                    Txt {
                        text: "HelloTime Pro"
                        font.bold: true
                        Layout.fillWidth: true
                    }
                    Pill {
                        id: menuButton
                        symbol: "menu"
                        hint: "主菜单（F10）"
                        flatLook: true
                        onClicked: mainMenu.popup()
                    }
                }
                Repeater {
                    model: T.nav
                    Rectangle {
                        id: navRow
                        required property var modelData
                        visible: !["mine", "favs", "settings"].includes(modelData[0]) || !!T.s.auth.id
                        Layout.fillWidth: true
                        Layout.leftMargin: 8
                        Layout.rightMargin: 8
                        implicitHeight: 40
                        radius: 9
                        color: T.s.page === modelData[0] ? T.button : navHover.hovered ? T.card : "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 10
                            Pill {
                                symbol: navRow.modelData[2]
                                hint: navRow.modelData[1]
                                flatLook: true
                                implicitWidth: 28
                                onClicked: win.nav(navRow.modelData[0])
                            }
                            Txt {
                                text: navRow.modelData[1]
                                font.weight: Font.DemiBold
                                Layout.fillWidth: true
                            }
                            Txt {
                                text: ({
                                        "create": "Ctrl+N",
                                        "open": "Ctrl+O",
                                        "settings": "Ctrl+,"
                                    })[navRow.modelData[0]] || ""
                                font.pixelSize: 10
                                color: T.dim
                            }
                        }
                        HoverHandler {
                            id: navHover
                        }
                        TapHandler {
                            onTapped: win.nav(navRow.modelData[0])
                        }
                    }
                }
                Item {
                    Layout.fillHeight: true
                }
                Pill {
                    visible: !T.s.auth.id
                    Layout.fillWidth: true
                    Layout.margins: 8
                    text: "登录 / 注册"
                    primary: true
                    onClicked: win.backend.dialog("auth")
                }
                RowLayout {
                    visible: !!T.s.auth.id
                    Layout.fillWidth: true
                    Layout.margins: 8
                    Avatar {
                        avatar: T.s.auth.avatarId || "neo"
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Txt {
                            text: T.s.auth.nickname || ""
                            font.bold: true
                        }
                        Txt {
                            text: T.s.auth.email || ""
                            Layout.fillWidth: true
                            maximumLineCount: 1
                            elide: Text.ElideMiddle
                            font.pixelSize: 10
                            color: T.dim
                        }
                    }
                    Pill {
                        text: "⌄"
                        onClicked: userMenu.popup()
                        Menu {
                            id: userMenu
                            MenuItem {
                                text: "账号设置"
                                onTriggered: win.nav("settings")
                            }
                            MenuItem {
                                text: "退出登录"
                                onTriggered: T.act("logout")
                            }
                        }
                    }
                }
                Pill {
                    text: "●   Qt Quick × " + (T.s.backend || "")
                    hint: "后端连接"
                    flatLook: true
                    palette.buttonText: T.s.health.status ? T.green : T.bad
                    onClicked: win.nav("about")
                }
            }
        }
        Rectangle {
            anchors.fill: parent
            visible: win.narrow && win.overlaySide
            color: "#66000000"
            z: 3
            TapHandler {
                onTapped: win.overlaySide = false
            }
        }
        ColumnLayout {
            anchors {
                left: win.narrow ? parent.left : sidebar.right
                right: parent.right
                top: parent.top
                bottom: parent.bottom
            }
            spacing: 0
            Rectangle {
                Layout.fillWidth: true
                height: 50
                color: T.bg
                DragHandler {
                    target: null
                    enabled: !!T.s.csd
                    onActiveChanged: if (active)
                        win.startSystemMove()
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    WindowButtons {
                        layoutPart: (T.s.buttons || ":").split(":")[0]
                    }
                    Pill {
                        symbol: "side"
                        hint: "显示 / 隐藏侧栏（F9）"
                        flatLook: true
                        onClicked: win.side()
                    }
                    Pill {
                        visible: T.s.page === "detail"
                        symbol: "back"
                        hint: "返回"
                        flatLook: true
                        onClicked: win.backend.back()
                    }
                    Txt {
                        Layout.fillWidth: true
                        text: T.title(T.s.page)
                        font.bold: true
                    }
                    Pill {
                        visible: T.s.page === "plaza"
                        symbol: "search"
                        hint: "搜索标题或昵称"
                        flatLook: true
                        onClicked: win.searching ? win.searching = false : win.find()
                    }
                    Pill {
                        visible: T.s.page === "detail" && !!T.s.detail.code
                        symbol: "copy"
                        hint: "复制胶囊码"
                        onClicked: win.backend.copy(T.s.detail.code)
                    }
                    Pill {
                        visible: T.s.page === "detail" && !!T.s.detail.code
                        symbol: "save"
                        hint: "导出胶囊"
                        onClicked: win.backend.export_dialog("")
                    }
                    Pill {
                        visible: !sidebar.width
                        symbol: "menu"
                        hint: "主菜单"
                        flatLook: true
                        onClicked: mainMenu.popup()
                    }
                    WindowButtons {
                        layoutPart: (T.s.buttons || ":").split(":")[1] || ""
                    }
                }
            }
            Field {
                id: search
                visible: win.searching && T.s.page === "plaza"
                Layout.fillWidth: true
                Layout.margins: 6
                placeholderText: "搜索标题或昵称…"
                text: T.s.query || ""
                onTextEdited: {
                    win.queryInput = text;
                    debounce.restart();
                }
                Timer {
                    id: debounce
                    interval: 300
                    onTriggered: if (T.s.page === "plaza")
                        win.backend.search(win.queryInput, T.s.sort, T.s.status, 1)
                }
            }
            StackView {
                id: stack
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                initialItem: Loader {
                    id: loader
                    active: win.ready
                    source: win.pages[T.s.page] ? win.pages[T.s.page] + ".qml" : ""
                }
            }
            RowLayout {
                visible: win.narrow
                Layout.fillWidth: true
                Repeater {
                    model: T.nav.slice(0, 4)
                    Pill {
                        required property var modelData
                        Layout.fillWidth: true
                        text: modelData[1]
                        font.pixelSize: 12
                        horizontalPadding: 3
                        primary: T.s.page === modelData[0]
                        onClicked: win.nav(modelData[0])
                    }
                }
            }
        }
    }
    component WindowButtons: RowLayout {
        property string layoutPart: ""
        visible: !!T.s.csd
        spacing: 3
        Repeater {
            model: parent.layoutPart.split(",").filter(x => ["minimize", "maximize", "close"].includes(x))
            Pill {
                required property string modelData
                text: ({
                        "minimize": "−",
                        "maximize": "□",
                        "close": "×"
                    })[modelData]
                horizontalPadding: 7
                implicitHeight: 26
                onClicked: {
                    if (modelData === "close")
                        win.close();
                    else if (modelData === "minimize")
                        win.showMinimized();
                    else if (win.visibility === Window.Maximized)
                        win.showNormal();
                    else
                        win.showMaximized();
                }
            }
        }
    }
    Repeater {
        model: T.s.csd ? [Qt.LeftEdge, Qt.RightEdge, Qt.TopEdge, Qt.BottomEdge, Qt.TopEdge | Qt.LeftEdge, Qt.TopEdge | Qt.RightEdge, Qt.BottomEdge | Qt.LeftEdge, Qt.BottomEdge | Qt.RightEdge] : []
        MouseArea {
            required property int modelData
            z: 10
            x: modelData & Qt.RightEdge ? win.width - width : 0
            y: modelData & Qt.BottomEdge ? win.height - height : 0
            width: modelData & (Qt.RightEdge | Qt.LeftEdge) ? 5 : win.width
            height: modelData & (Qt.TopEdge | Qt.BottomEdge) ? 5 : win.height
            onPressed: win.startSystemResize(modelData)
        }
    }
    Menu {
        id: mainMenu
        title: "主菜单"
        Menu {
            title: "外观"
            Repeater {
                model: [["system", "跟随系统"], ["light", "浅色"], ["dark", "深色"]]
                MenuItem {
                    required property var modelData
                    text: modelData[1]
                    checkable: true
                    checked: T.s.prefs.appearance === modelData[0]
                    onTriggered: win.backend.preference("appearance", modelData[0])
                }
            }
        }
        MenuItem {
            text: "写一枚　Ctrl+N"
            onTriggered: win.nav("create")
        }
        MenuItem {
            text: "开启胶囊　Ctrl+O"
            onTriggered: win.nav("open")
        }
        MenuItem {
            text: "导出胶囊　Ctrl+E"
            onTriggered: win.backend.export_dialog("")
        }
        MenuSeparator {}
        MenuItem {
            text: "账号设置"
            onTriggered: win.nav("settings")
        }
        MenuItem {
            text: "键盘快捷键"
            onTriggered: win.backend.dialog("keys")
        }
        MenuItem {
            text: "关于 HelloTime Pro"
            onTriggered: win.nav("about")
        }
        MenuItem {
            text: "退出"
            onTriggered: win.close()
        }
    }
    Dialogs {
        selected: win.pageItem?.selected || {}
    }
    Rectangle {
        id: toast
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 32
        visible: false
        width: toastText.implicitWidth + 28
        height: 35
        color: T.ink
        radius: 18
        z: 12
        Txt {
            id: toastText
            anchors.centerIn: parent
            color: T.bg
        }
        Timer {
            id: hideToast
            interval: 2100
            onTriggered: toast.visible = false
        }
    }
    Connections {
        target: win.backend
        function onFeedback(name, data) {
            if (name === "toast") {
                toastText.text = data.text;
                toast.visible = true;
                hideToast.restart();
            }
        }
    }
}
