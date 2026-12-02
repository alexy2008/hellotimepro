import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Panel {
    id: card
    required property var capsule
    property int rank: 0
    readonly property bool opened: !!capsule.isOpened
    implicitHeight: 245
    SoilView {
        id: scene
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            margins: 1
        }
        height: 94
        opened: card.opened
        windy: hover.hovered
        near: !opened && T.left(card.capsule) < 10800
        progress: 1 - (T.left(card.capsule) * 1000) / (Date.parse(card.capsule.openAt) - Date.parse(card.capsule.createdAt))
    }
    Rectangle {
        x: 10
        y: 10
        width: badge.implicitWidth + 16
        height: 22
        radius: 11
        color: T.card
        Txt {
            id: badge
            anchors.centerIn: parent
            text: card.opened ? "已开启" : "封存中"
            font.pixelSize: 11
            font.bold: true
            color: card.opened ? T.green : T.soil
        }
    }
    ColumnLayout {
        anchors {
            top: scene.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            margins: 12
        }
        spacing: 4
        Txt {
            text: (card.rank ? "No." + card.rank + " · " : "") + card.capsule.title
            font.bold: true
            font.pixelSize: 17
            maximumLineCount: 2
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        RowLayout {
            Avatar {
                implicitWidth: 22
                implicitHeight: 22
                avatar: card.capsule.creator.avatarId
            }
            Txt {
                text: card.capsule.creator.nickname + (T.s.auth.nickname === card.capsule.creator.nickname ? " · 我" : "")
                font.pixelSize: 12
                color: T.dim
            }
        }
        Txt {
            Layout.fillWidth: true
            Layout.fillHeight: true
            maximumLineCount: 2
            elide: Text.ElideRight
            text: card.opened ? (card.capsule.contentPreview || "") : "还有 " + T.shortCountdown(T.left(card.capsule)) + " 开启"
            color: card.opened ? T.dim : T.soil
        }
        Txt {
            Layout.fillWidth: true
            text: (card.opened ? "开启于 " : "封存于 ") + T.time(card.opened ? card.capsule.openAt : card.capsule.createdAt).slice(0, 10) + "    ♥ " + card.capsule.favoriteCount
            font.pixelSize: 11
            color: T.dim
        }
    }
    HoverHandler {
        id: hover
    }
    TapHandler {
        onTapped: T.app.detail(card.capsule.code)
    }
    Accessible.role: Accessible.Button
    Accessible.name: capsule.title
}
