import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Button {
    id: control
    property bool primary: false
    property bool danger: false
    property bool flatLook: false
    property string symbol: ""
    property string hint: ""
    icon.source: symbol ? Qt.resolvedUrl("icons/" + symbol + ".svg") : ""
    icon.width: 18
    icon.height: 18
    icon.color: primary || danger ? "#ffffff" : T.ink
    palette.buttonText: icon.color
    font.pixelSize: 14
    font.weight: Font.DemiBold
    horizontalPadding: text ? 16 : 8
    implicitHeight: 36
    background: Rectangle {
        radius: height / 2
        color: control.danger ? "#bc2932" : control.primary ? T.accent : control.flatLook && !control.hovered ? "transparent" : T.button
        opacity: control.enabled ? (control.down ? .7 : 1) : .5
        border.color: control.activeFocus ? T.accent : "transparent"
        border.width: 2
    }
    ToolTip.visible: hovered && hint.length > 0
    ToolTip.text: hint
    Accessible.name: text || hint
}
