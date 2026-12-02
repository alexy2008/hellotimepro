import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

TextField {
    selectByMouse: true
    color: T.ink
    placeholderTextColor: T.dim
    font.pixelSize: 14
    implicitHeight: 40
    leftPadding: 12
    background: Rectangle {
        radius: 9
        color: T.bg
        border.width: parent.activeFocus ? 2 : 1
        border.color: parent.activeFocus ? T.accent : T.line
    }
}
