import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Controls.impl

Rectangle {
    id: badge
    property string avatar: "neo"
    implicitWidth: 32
    implicitHeight: 32
    radius: width / 2
    color: T.letter
    IconImage {
        anchors.centerIn: parent
        width: parent.width * .68
        height: width
        color: T.green
        source: badge.avatar ? Qt.resolvedUrl("../../../spec/avatars/v2/" + badge.avatar + ".svg") : ""
    }
}
