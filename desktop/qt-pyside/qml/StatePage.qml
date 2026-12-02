import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    property string message: ""
    property string description: ""
    property bool retry: false
    signal retried
    Layout.fillWidth: true
    spacing: 10
    Txt {
        Layout.alignment: Qt.AlignHCenter
        text: "✿"
        font.pixelSize: 38
        color: T.soil
    }
    Txt {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        text: parent.message
        font.pixelSize: 20
        font.bold: true
    }
    Txt {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        text: parent.description
        color: T.dim
        visible: !!text
    }
    Pill {
        Layout.alignment: Qt.AlignHCenter
        visible: parent.retry
        text: "重试"
        onClicked: parent.retried()
    }
}
