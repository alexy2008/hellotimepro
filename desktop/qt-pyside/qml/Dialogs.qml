pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs as Native

Item {
    id: host
    property var selected: ({})
    property string kind: T.s.dialog || ""
    property bool registerMode: false
    property string format: "json"
    property bool waiting: false
    onKindChanged: {
        if (kind) {
            if (!popup.opened)
                popup.open();
            if (kind === "auth") {
                showSecret.checked = false;
                registerMode = false;
                email.text = "";
                secret.text = "";
                nick.text = "";
                avatars.selected = "neo";
            }
            if (kind === "export") {
                exportCode.text = T.s.exportCode || "";
                if (!waiting)
                    format = "json";
            }
            if (kind === "seal")
                sealAnim.restart();
            if (kind === "receipt")
                lockCode.restart();
        } else {
            popup.close();
            secret.text = "";
            email.text = "";
            nick.text = "";
        }
    }
    Connections {
        target: T.app || null
        function onFeedback(name, data) {
            if (name === "save") {
                host.waiting = false;
                file.currentFolder = Qt.resolvedUrl(data.url.slice(0, data.url.lastIndexOf("/") + 1));
                file.selectedFile = data.url;
                file.nameFilters = [data.format.toUpperCase() + " (*." + data.format + ")"];
                file.open();
            }
        }
    }
    Native.FileDialog {
        id: file
        fileMode: Native.FileDialog.SaveFile
        title: "导出胶囊"
        onAccepted: T.app.save_export(selectedFile)
    }
    Popup {
        id: popup
        popupType: Popup.Item
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(parent.width - 24, 480)
        height: Math.min(parent.height - 24, content.implicitHeight + 34)
        padding: 16
        modal: true
        focus: true
        closePolicy: host.kind === "seal" ? Popup.NoAutoClose : Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onClosed: if (host.kind)
            T.app.dialog("")
        background: Panel {
            color: T.card
            radius: 18
        }
        contentItem: ScrollView {
            clip: true
            contentWidth: availableWidth
            ColumnLayout {
                id: content
                width: parent.width
                spacing: 10
                Txt {
                    Layout.fillWidth: true
                    font.pixelSize: 22
                    font.bold: true
                    text: ({
                            need: T.s.needTitle || "",
                            auth: host.registerMode ? "注册" : "登录",
                            export: "导出胶囊",
                            receipt: "封存成功",
                            seal: "正在封存",
                            delete: "删除这枚胶囊？",
                            keys: "键盘快捷键"
                        })[host.kind] || ""
                }
                ColumnLayout {
                    visible: host.kind === "need"
                    Layout.fillWidth: true
                    Txt {
                        Layout.fillWidth: true
                        text: T.s.needTitle === "登录后才能收藏" ? "登录后就能在「我收藏的」里等它开启。" : "胶囊会存在你的账号下，之后在「我的」里随时能找到它。"
                        color: T.dim
                    }
                    Pill {
                        text: "去登录"
                        primary: true
                        onClicked: T.app.dialog("auth")
                    }
                }
                ColumnLayout {
                    visible: host.kind === "auth"
                    Layout.fillWidth: true
                    Txt {
                        Layout.fillWidth: true
                        text: host.registerMode ? "领一个身份" : "欢迎回来"
                        font.bold: true
                        font.pixelSize: 18
                    }
                    Txt {
                        Layout.fillWidth: true
                        text: host.registerMode ? "挑一颗星球当头像，然后写下你的第一枚胶囊。" : "你封存的胶囊，还在等你回来开启。"
                        color: T.dim
                    }
                    Field {
                        id: email
                        Layout.fillWidth: true
                        placeholderText: "邮箱"
                        inputMethodHints: Qt.ImhEmailCharactersOnly
                    }
                    Field {
                        id: nick
                        visible: host.registerMode
                        Layout.fillWidth: true
                        placeholderText: "昵称（2–20 个字符）"
                    }
                    Field {
                        id: secret
                        Layout.fillWidth: true
                        placeholderText: "密码"
                        echoMode: showSecret.checked ? TextInput.Normal : TextInput.Password
                        onAccepted: authButton.clicked()
                    }
                    CheckBox {
                        id: showSecret
                        text: "显示密码"
                    }
                    Txt {
                        visible: !host.registerMode
                        text: "忘记密码？当前版本暂不支持找回。"
                        font.pixelSize: 12
                        color: T.dim
                    }
                    AvatarGrid {
                        id: avatars
                        visible: host.registerMode
                        onPicked: avatarId => selected = avatarId
                    }
                    Txt {
                        text: T.s.formError || ""
                        visible: !!text
                        color: T.bad
                        Layout.fillWidth: true
                    }
                    RowLayout {
                        Pill {
                            id: authButton
                            text: host.registerMode ? "创建账号，开始写胶囊" : "登录"
                            primary: true
                            onClicked: T.act("auth", {
                                register: host.registerMode,
                                email: email.text.trim(),
                                password: secret.text,
                                nickname: nick.text.trim(),
                                avatarId: avatars.selected
                            })
                        }
                        Pill {
                            text: host.registerMode ? "已有账号，去登录" : "注册新账号"
                            onClicked: host.registerMode = !host.registerMode
                        }
                    }
                }
                ColumnLayout {
                    visible: host.kind === "export"
                    Layout.fillWidth: true
                    Txt {
                        Layout.fillWidth: true
                        text: "把一枚胶囊存成文件。未开启的胶囊只导出公开信息。"
                        color: T.dim
                    }
                    Field {
                        id: exportCode
                        Layout.fillWidth: true
                        placeholderText: "8 位胶囊码"
                        onTextEdited: text = text.toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, 8)
                    }
                    Txt {
                        text: T.s.exportSource || ""
                        visible: !!text
                        color: T.dim
                    }
                    Repeater {
                        model: [["json", "JSON", "接口返回的数据原样保存，附导出时间"], ["md", "Markdown", "标题、胶囊码、时间、状态与正文"], ["png", "卡片图 PNG", "把这枚胶囊画成一张卡片图"]]
                        RadioButton {
                            required property var modelData
                            Layout.fillWidth: true
                            text: modelData[1] + " · " + modelData[2]
                            checked: host.format === modelData[0]
                            onClicked: host.format = modelData[0]
                        }
                    }
                    Txt {
                        text: "导出会离开写信页，未封存的内容将丢失。"
                        visible: !!T.s.draftWarn
                        Layout.fillWidth: true
                        color: T.soil
                    }
                    Txt {
                        text: T.s.exportError || T.s.exportPath || ""
                        visible: !!text
                        Layout.fillWidth: true
                        color: T.s.exportError ? T.bad : T.green
                    }
                    Pill {
                        text: T.s.draftWarn ? "离开并导出" : "导出"
                        primary: true
                        enabled: exportCode.text.length === 8
                        onClicked: {
                            host.waiting = true;
                            T.act("export", {
                                code: exportCode.text,
                                format: host.format
                            });
                        }
                    }
                }
                ColumnLayout {
                    visible: host.kind === "seal" || host.kind === "receipt"
                    Layout.fillWidth: true
                    Item {
                        id: sealStage
                        Layout.fillWidth: true
                        implicitHeight: 188
                        property real phase: 1
                        SoilView {
                            id: burial
                            anchors.fill: parent
                            progress: 0
                            depth: T.s.reduced ? .8 : Math.max(0, (sealStage.phase - .25) / .75) * (.22 + .64 * host.burialDepth)
                            tag: sealStage.phase > .8 ? (T.s.receipt.code || "") : ""
                        }
                        Rectangle {
                            visible: host.kind === "seal" && !T.s.reduced
                            x: parent.width / 2 - width / 2
                            y: 12 + sealStage.phase * 40
                            width: Math.max(2, 110 * (1 - sealStage.phase * 2.7))
                            height: width * .65
                            rotation: sealStage.phase * 90
                            color: T.paper
                            border.color: T.soil
                            radius: 4
                        }
                    }
                    Txt {
                        visible: host.kind === "receipt"
                        text: host.fixedCode
                        font.pixelSize: 29
                        font.letterSpacing: 3
                        font.bold: true
                        color: T.soil
                    }
                    Txt {
                        visible: host.kind === "receipt"
                        Layout.fillWidth: true
                        text: (T.s.receipt.title || "") + "\n" + T.time(T.s.receipt.openAt) + " 开启 · " + (T.s.receipt.inPlaza ? "广场公开" : "仅凭码可见") + "\n沉睡 " + (T.s.receipt.openAt ? T.duration((Date.parse(T.s.receipt.openAt) - Date.parse(T.s.receipt.createdAt)) / 1000) : "")
                        color: T.dim
                    }
                    Flow {
                        visible: host.kind === "receipt"
                        Layout.fillWidth: true
                        spacing: 5
                        Pill {
                            text: "复制"
                            onClicked: T.app.copy(T.s.receipt.code)
                        }
                        Pill {
                            text: "查看胶囊"
                            primary: true
                            onClicked: T.app.detail(T.s.receipt.code)
                        }
                        Pill {
                            text: "再写一枚"
                            onClicked: T.go("create")
                        }
                    }
                }
                ColumnLayout {
                    visible: host.kind === "delete"
                    Layout.fillWidth: true
                    Txt {
                        Layout.fillWidth: true
                        text: "《" + (host.selected.title || "") + "》会被永久删除。持有胶囊码 " + (host.selected.code || "") + " 的人将无法再打开它，它也会从所有收藏过它的人的列表里消失。"
                    }
                    Pill {
                        text: "删除"
                        danger: true
                        onClicked: T.act("remove", {
                            id: host.selected.id
                        })
                    }
                }
                Txt {
                    visible: host.kind === "keys"
                    Layout.fillWidth: true
                    lineHeight: 1.65
                    text: "Ctrl+N　写一枚\nCtrl+O　开启胶囊\nCtrl+E　导出胶囊\nCtrl+F　搜索广场\nCtrl+,　账号设置\nCtrl+?　键盘快捷键\nCtrl+Q　关闭窗口\nF9　侧栏　　F10　主菜单\nAlt+←　返回　　Delete　删除所选胶囊\nEsc　关闭浮层"
                }
                Pill {
                    visible: host.kind !== "seal"
                    Layout.alignment: Qt.AlignRight
                    text: ["keys", "receipt"].includes(host.kind) ? "关闭" : "取消"
                    onClicked: T.app.dialog("")
                }
            }
        }
    }
    property string fixedCode: ""
    readonly property real burialDepth: Math.min(1, Math.max(0, Math.log(Math.max(60, (Date.parse(T.s.receipt.openAt) - Date.parse(T.s.receipt.createdAt)) / 1000) / 60) / Math.log(5259600))) || 0
    Timer {
        id: lockCode
        interval: T.s.reduced ? 1 : 65
        repeat: true
        property int count: 0
        onRunningChanged: if (running)
            count = 0
        onTriggered: {
            count++;
            let code = T.s.receipt.code || "";
            host.fixedCode = code.slice(0, count) + "·".repeat(Math.max(0, 8 - count));
            if (count >= 8)
                stop();
        }
    }
    SequentialAnimation {
        id: sealAnim
        PropertyAction {
            target: sealStage
            property: "phase"
            value: 0
        }
        NumberAnimation {
            target: sealStage
            property: "phase"
            to: .72
            duration: T.s.reduced ? 90 : 1550
            easing.type: Easing.InOutQuad
        }
        ScriptAction {
            script: burial.crumble()
        }
        NumberAnimation {
            target: sealStage
            property: "phase"
            to: 1
            duration: T.s.reduced ? 90 : 970
        }
        ScriptAction {
            script: if (host.kind === "seal")
                T.app.dialog("receipt")
        }
    }
}
