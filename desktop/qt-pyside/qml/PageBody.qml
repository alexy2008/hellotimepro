import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ScrollView {
    id: scroll
    default property alias contents: body.data
    property int limit: 1100
    contentWidth: availableWidth
    clip: true
    Item {
        width: scroll.availableWidth
        implicitHeight: body.implicitHeight + 48
        ColumnLayout {
            id: body
            width: Math.min(parent.width - 32, scroll.limit)
            x: (parent.width - width) / 2
            y: 20
            spacing: 16
        }
    }
}
