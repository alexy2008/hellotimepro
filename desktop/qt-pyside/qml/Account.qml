pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

PageBody {
    id: root
    limit: T.s.page === "settings" ? 620 : 850
    property bool settings: T.s.page === "settings"
    property bool mine: T.s.page === "mine"
    property var selected: ({})
    function removeSelected() {
        if (!selected.id)
            return;
        if (mine)
            T.app.dialog("delete");
        else
            T.act("remove", {
                id: selected.id
            });
    }
    Connections {
        target: T.app || null
        function onFeedback(name, data) {
            if (name === "delete")
                root.removeSelected();
        }
    }
    Panel {
        Layout.fillWidth: true
        implicitHeight: 128
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            RowLayout {
                Avatar {
                    avatar: T.s.auth.avatarId || "neo"
                    implicitWidth: 40
                    implicitHeight: 40
                }
                ColumnLayout {
                    Txt {
                        text: T.s.auth.nickname || ""
                        font.bold: true
                        font.pixelSize: 19
                    }
                    Txt {
                        text: T.s.auth.email || ""
                        color: T.dim
                        font.pixelSize: 12
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Repeater {
                    model: [["写下的胶囊", "created"], ["还在封存中", "unopened"], ["被收藏的次数", "favoritesReceived"]]
                    Txt {
                        required property var modelData
                        Layout.fillWidth: true
                        text: (T.s.account[modelData[1]] ?? "—") + "  " + modelData[0]
                        color: T.soil
                        font.bold: true
                    }
                }
            }
        }
    }
    StatePage {
        visible: !!T.s.error
        message: T.s.error || ""
        retry: true
        onRetried: T.go(T.s.page)
    }
    ColumnLayout {
        visible: root.settings
        Layout.fillWidth: true
        spacing: 9
        Txt {
            text: "个人资料"
            font.pixelSize: 18
            font.bold: true
        }
        Panel {
            Layout.fillWidth: true
            implicitHeight: profile.implicitHeight + 26
            ColumnLayout {
                id: profile
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 13
                }
                Txt {
                    text: "邮箱    " + (T.s.auth.email || "")
                    Layout.fillWidth: true
                }
                Txt {
                    text: "昵称"
                    font.bold: true
                }
                Field {
                    id: nick
                    Layout.fillWidth: true
                    text: T.s.auth.nickname || ""
                    placeholderText: "2–20 个字符，全站唯一。"
                }
                Txt {
                    text: "头像 · 十选一"
                    font.bold: true
                }
                AvatarGrid {
                    id: av
                    selected: T.s.auth.avatarId || "neo"
                    onPicked: avatarId => selected = avatarId
                }
                Txt {
                    visible: !!text
                    text: T.s.formError || ""
                    color: T.bad
                    Layout.fillWidth: true
                }
                RowLayout {
                    Pill {
                        text: "保存资料"
                        primary: true
                        onClicked: T.act("profile", {
                            nickname: nick.text.trim(),
                            avatarId: av.selected
                        })
                    }
                    Pill {
                        text: "重置"
                        onClicked: {
                            nick.text = T.s.auth.nickname;
                            av.selected = T.s.auth.avatarId;
                        }
                    }
                }
            }
        }
        Txt {
            text: "修改密码"
            font.bold: true
            font.pixelSize: 18
        }
        Panel {
            Layout.fillWidth: true
            implicitHeight: pwd.implicitHeight + 26
            ColumnLayout {
                id: pwd
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 13
                }
                Field {
                    id: old
                    Layout.fillWidth: true
                    placeholderText: "当前密码"
                    echoMode: showPwd.checked ? TextInput.Normal : TextInput.Password
                }
                Field {
                    id: next
                    Layout.fillWidth: true
                    placeholderText: "新密码"
                    echoMode: old.echoMode
                }
                Field {
                    id: confirm
                    Layout.fillWidth: true
                    placeholderText: "再次输入新密码"
                    echoMode: old.echoMode
                }
                RowLayout {
                    CheckBox {
                        id: showPwd
                        text: "显示密码"
                    }
                    Pill {
                        text: "更新密码"
                        onClicked: T.act("password", {
                            currentPassword: old.text,
                            newPassword: next.text,
                            confirm: confirm.text
                        })
                    }
                }
            }
        }
        Txt {
            text: "本机"
            font.bold: true
            font.pixelSize: 18
        }
        Panel {
            Layout.fillWidth: true
            implicitHeight: local.implicitHeight + 26
            ColumnLayout {
                id: local
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 13
                }
                Switch {
                    text: "在系统托盘显示图标"
                    checked: !!T.s.prefs.tray
                    enabled: !!T.s.trayHost
                    onToggled: T.app.preference("tray", checked)
                }
                Txt {
                    visible: !T.s.trayHost
                    text: "当前桌面没有托盘宿主"
                    color: T.dim
                }
                Txt {
                    text: "登录凭据　" + T.s.credential
                    color: T.dim
                }
                Txt {
                    text: "当前渲染　" + T.s.render
                    color: T.dim
                    Layout.fillWidth: true
                }
            }
        }
    }
    StatePage {
        visible: !root.settings && !T.s.busy && !T.s.error && !T.s.rows.length
        message: root.mine ? "还没有写过胶囊" : "还没有收藏"
    }
    ListView {
        id: list
        visible: !root.settings
        Layout.fillWidth: true
        Layout.preferredHeight: contentHeight
        interactive: false
        model: T.s.rows
        remove: Transition {
            NumberAnimation {
                property: "height"
                to: 0
                duration: T.s.reduced ? 0 : 220
            }
        }
        delegate: Panel {
            id: row
            required property var modelData
            width: list.width
            height: T.s.removing === modelData.id ? 0 : 71
            clip: true
            Behavior on height {
                NumberAnimation {
                    duration: T.s.reduced ? 0 : 175
                }
            }
            activeFocusOnTab: true
            onActiveFocusChanged: if (activeFocus)
                root.selected = modelData
            radius: 9
            color: root.selected.id === modelData.id ? T.letter : T.card
            RowLayout {
                anchors.fill: parent
                anchors.margins: 8
                SoilView {
                    implicitWidth: 50
                    implicitHeight: 48
                    opened: row.modelData.isOpened
                    progress: .65
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Txt {
                        text: row.modelData.title
                        Layout.fillWidth: true
                        maximumLineCount: 1
                        elide: Text.ElideRight
                        font.bold: true
                    }
                    Pill {
                        text: row.modelData.code
                        font.pixelSize: 11
                        implicitHeight: 20
                        flatLook: true
                        onClicked: T.app.copy(text)
                    }
                }
                Txt {
                    visible: list.width > 470
                    text: (root.mine ? (row.modelData.inPlaza ? "广场公开　" : "仅凭码可见　") : "") + (row.modelData.isOpened ? "已开启" : "封存中") + "  ·  ♥ " + row.modelData.favoriteCount
                    color: row.modelData.isOpened ? T.green : T.soil
                }
                Pill {
                    symbol: root.mine ? "trash" : "heart"
                    hint: root.mine ? "删除" : "取消收藏"
                    onClicked: {
                        root.selected = row.modelData;
                        root.removeSelected();
                    }
                }
            }
            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: {
                    root.selected = row.modelData;
                    rowMenu.popup();
                }
            }
            TapHandler {
                onTapped: {
                    root.selected = row.modelData;
                    T.app.detail(row.modelData.code);
                }
            }
            Keys.onReturnPressed: T.app.detail(row.modelData.code)
            Menu {
                id: rowMenu
                MenuItem {
                    text: "查看胶囊"
                    onTriggered: T.app.detail(row.modelData.code)
                }
                MenuItem {
                    text: "复制胶囊码"
                    onTriggered: T.app.copy(row.modelData.code)
                }
                MenuItem {
                    text: "导出胶囊"
                    onTriggered: T.app.export_dialog(row.modelData.code)
                }
                MenuItem {
                    text: root.mine ? "删除" : "取消收藏"
                    onTriggered: root.removeSelected()
                }
            }
        }
    }
    Pill {
        visible: !root.settings && T.s.rows.length < T.s.total
        Layout.alignment: Qt.AlignHCenter
        text: "加载更多"
        onClicked: T.act("more")
    }
    Txt {
        visible: root.mine
        text: "胶囊的内容与开启时间封存后不可修改；你可以随时删除自己写的胶囊。点胶囊码可以复制。"
        color: T.dim
        Layout.fillWidth: true
    }
}
