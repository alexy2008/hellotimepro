pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Flow {
    id: root
    property string selected: "neo"
    signal picked(string avatarId)
    Layout.fillWidth: true
    spacing: 5
    Repeater {
        model: T.s.avatars || []
        Rectangle {
            id: choice
            required property var modelData
            width: 49
            height: 52
            radius: 9
            color: root.selected === modelData.id ? T.letter : T.bg
            border.color: root.selected === modelData.id ? T.green : T.line
            Avatar {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 3
                avatar: choice.modelData.id
                implicitWidth: 27
                implicitHeight: 27
            }
            Txt {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 30
                text: choice.modelData.name
                font.pixelSize: 11
            }
            TapHandler {
                onTapped: root.picked(choice.modelData.id)
            }
        }
    }
}
