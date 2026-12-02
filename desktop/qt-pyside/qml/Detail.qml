pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

PageBody {
    id: root
    readonly property var c: T.s.detail || {}
    property real phase: 1
    readonly property bool opened: !!c.isOpened
    function bloom() {
        opening.restart();
    }
    function grab(path) {
        const queued = exportCard.grabToImage(result => T.app.saved(path, result.saveToFile(path)), Qt.size(exportCard.width * 2, exportCard.height * 2));
        if (!queued) T.app.saved(path, false);
    }
    Connections {
        target: T.app || null
        function onFeedback(name, data) {
            if (name === "bloom")
                root.bloom();
            if (name === "petals") {
                petals.burst(16);
                bounce.restart();
            }
            if (name === "grab")
                root.grab(data.path);
        }
    }
    SequentialAnimation {
        id: opening
        PropertyAction {
            target: root
            property: "phase"
            value: 0
        }
        ScriptAction {
            script: stage.crumble()
        }
        NumberAnimation {
            target: root
            property: "phase"
            to: .65
            duration: T.s.reduced ? 70 : 1500
        }
        ScriptAction {
            script: stage.flower()
        }
        NumberAnimation {
            target: root
            property: "phase"
            to: 1
            duration: T.s.reduced ? 180 : 1300
        }
    }
    StatePage {
        visible: !root.c.code
        message: T.s.error || "正在读取胶囊…"
        retry: !!T.s.error && !T.s.missing
        onRetried: T.app.detail(T.s.detailCode)
    }
    Rectangle {
        id: exportCard
        visible: !!root.c.code
        Layout.fillWidth: true
        implicitHeight: card.implicitHeight
        color: T.bg
        GridLayout {
            id: card
            width: parent.width
            columns: root.availableWidth > 660 ? 2 : 1
            rowSpacing: 16
            columnSpacing: 18
            Panel {
                Layout.fillWidth: true
                Layout.preferredWidth: 390
                Layout.preferredHeight: root.opened ? Math.max(405, letter.implicitHeight + 175) : 405
                SoilView {
                    id: stage
                    anchors.fill: parent
                    anchors.margins: 1
                    horizon: root.opened ? .35 : .44
                    opened: root.opened
                    windy: true
                    near: !opened && T.left(root.c) < 3600
                    progress: near ? .99 : 1 - T.left(root.c) * 1000 / (Date.parse(root.c.openAt) - Date.parse(root.c.createdAt))
                    bloom: T.s.reduced ? 1 : root.phase
                }
                ColumnLayout {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 26
                    visible: !root.opened
                    Txt {
                        text: "距离开启还有"
                        color: T.dim
                        Layout.alignment: Qt.AlignHCenter
                    }
                    Row {
                        spacing: 7
                        Repeater {
                            model: ["天", "时", "分", "秒"]
                            Column {
                                id: digit
                                required property int index
                                required property string modelData
                                Txt {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    font.pixelSize: 29
                                    font.bold: true
                                    color: stage.near ? T.soil : T.ink
                                    text: Math.floor(T.left(root.c) / [86400, 3600, 60, 1][digit.index] % [100000, 24, 60, 60][digit.index]).toString().padStart(2, "0")
                                    onTextChanged: if (!T.s.reduced)
                                        roll.restart()
                                    NumberAnimation on opacity {
                                        id: roll
                                        from: .45
                                        to: 1
                                        duration: 200
                                        running: false
                                    }
                                    NumberAnimation on topPadding {
                                        from: 5
                                        to: 0
                                        duration: 200
                                        running: roll.running
                                    }
                                }
                                Txt {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: digit.modelData
                                    color: T.dim
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }
                    Txt {
                        text: "归零会自己打开"
                        Layout.alignment: Qt.AlignHCenter
                        color: T.dim
                        font.pixelSize: 12
                    }
                }
                Rectangle {
                    id: letter
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                        margins: 13
                    }
                    implicitHeight: letterBody.implicitHeight + 30
                    height: implicitHeight
                    radius: 12
                    color: T.letter
                    visible: root.opened
                    opacity: Math.max(0, (root.phase - .55) / .45)
                    ColumnLayout {
                        id: letterBody
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: 15
                        }
                        spacing: 7
                        Txt {
                            text: "胶囊已开启    " + (root.c.code || "")
                            font.pixelSize: 11
                            color: T.green
                        }
                        Txt {
                            text: root.c.title || ""
                            font.pixelSize: 20
                            font.bold: true
                            Layout.fillWidth: true
                        }
                        Txt {
                            text: "来自 " + (root.c.creator?.nickname || "") + " · 封存于 " + T.time(root.c.createdAt)
                            font.pixelSize: 12
                            color: T.dim
                        }
                        Repeater {
                            model: (root.c.content || "").split("\n")
                            Txt {
                                required property string modelData
                                required property int index
                                Layout.fillWidth: true
                                text: modelData
                                opacity: root.phase >= 1 ? 1 : Math.max(0, Math.min(1, (root.phase - .63 - index * .02) * 5))
                            }
                        }
                    }
                }
                TapHandler {
                    enabled: opening.running
                    onTapped: {
                        opening.stop();
                        root.phase = 1;
                    }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 320
                Layout.alignment: Qt.AlignTop
                spacing: 14
                Txt {
                    text: (root.opened ? "已开启" : "封存中") + "   ·   " + (root.c.inPlaza ? "广场公开" : "仅凭码可见")
                    color: root.opened ? T.green : T.soil
                    font.bold: true
                }
                Txt {
                    Layout.fillWidth: true
                    text: root.c.title || ""
                    font.bold: true
                    font.pixelSize: 26
                }
                RowLayout {
                    Avatar {
                        avatar: root.c.creator?.avatarId || "neo"
                    }
                    Txt {
                        text: root.c.creator?.nickname || ""
                    }
                }
                Panel {
                    Layout.fillWidth: true
                    implicitHeight: metadata.implicitHeight + 16
                    ColumnLayout {
                        id: metadata
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: 8
                        }
                        Repeater {
                            model: [["封存于", T.time(root.c.createdAt)], ["开启时间", T.time(root.c.openAt)], ["沉睡时长", root.c.code ? T.duration((Date.parse(root.c.openAt) - Date.parse(root.c.createdAt)) / 1000) : ""], ["胶囊码", root.c.code || ""]]
                            RowLayout {
                                id: pair
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 33
                                Txt {
                                    text: pair.modelData[0]
                                    color: T.dim
                                    Layout.fillWidth: true
                                }
                                Txt {
                                    text: pair.modelData[1]
                                    font.bold: true
                                }
                                TapHandler {
                                    enabled: pair.modelData[0] === "胶囊码"
                                    onTapped: T.app.copy(root.c.code)
                                }
                            }
                        }
                    }
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 7
                    Pill {
                        id: fav
                        text: (root.c.favoritedByMe ? "♥ 已收藏 " : "♡ 收藏 ") + (root.c.favoriteCount || 0)
                        onClicked: T.act("favorite")
                        Burst {
                            id: petals
                            anchors.fill: parent
                        }
                        SequentialAnimation {
                            id: bounce
                            NumberAnimation {
                                target: fav
                                property: "scale"
                                to: T.s.reduced ? 1 : .85
                                duration: 90
                            }
                            NumberAnimation {
                                target: fav
                                property: "scale"
                                to: 1
                                duration: 250
                                easing.type: Easing.OutBack
                            }
                        }
                    }
                    Pill {
                        text: "导出胶囊"
                        symbol: "save"
                        onClicked: T.app.export_dialog("")
                    }
                }
                Txt {
                    Layout.fillWidth: true
                    text: root.c.inPlaza ? "" : "这枚胶囊仅凭码可见。"
                    color: T.dim
                }
            }
        }
    }
}
