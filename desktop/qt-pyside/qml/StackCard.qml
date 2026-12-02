pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.impl
import "AboutCopy.js" as Copy

Panel {
    id: card
    required property bool frontend
    readonly property var stack: T.s.health.stack || ({})
    readonly property bool offline: !frontend && !T.s.health.status
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    Layout.alignment: Qt.AlignTop
    implicitHeight: body.implicitHeight + 36

    ColumnLayout {
        id: body
        x: 18
        y: 18
        width: parent.width - 36
        spacing: 7
        Txt {
            text: card.frontend ? "FRONTEND" : "BACKEND"
            color: T.dim
            font.pixelSize: 11
            font.letterSpacing: 1.5
        }
        RowLayout {
            Txt {
                text: card.frontend ? "前端" : card.offline ? "后端离线" : "后端 · " + T.s.backend
                font.bold: true
                font.pixelSize: 17
            }
            Txt {
                text: card.frontend ? "desktop/qt-pyside" : card.stack.kind || ""
                font.family: "monospace"
                font.pixelSize: 12
                color: T.dim
            }
        }
        Txt {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Layout.bottomMargin: 6
            lineHeight: 1.35
            text: card.frontend ? Copy.FE_SUMMARY : card.offline ? "没能连上后端，确认服务已启动后会自动恢复。" : card.stack.summary
        }
        Pill {
            visible: card.offline
            text: "重试"
            onClicked: T.app.retryHealth()
        }
        Repeater {
            model: card.frontend ? Copy.FE : card.stack.items || []
            ColumnLayout {
                id: row
                required property var modelData
                Layout.fillWidth: true
                spacing: 7
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: T.line
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Rectangle {
                        implicitWidth: 28
                        implicitHeight: 28
                        radius: 7
                        color: T.button
                        Image {
                            id: logo
                            anchors.centerIn: parent
                            width: 20
                            height: 20
                            sourceSize: Qt.size(40, 40)
                            fillMode: Image.PreserveAspectFit
                            source: row.modelData.iconUrl ? T.app.assetUrl(row.modelData.iconUrl) :
                                    row.modelData.icon && !row.modelData.icon.startsWith("icons/") ? Qt.resolvedUrl(row.modelData.icon) : ""
                        }
                        IconImage {
                            visible: logo.status !== Image.Ready
                            anchors.centerIn: parent
                            width: 17
                            height: 17
                            color: T.accent
                            source: row.modelData.icon?.startsWith("icons/") ? row.modelData.icon : "icons/layers.svg"
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        RowLayout {
                            Txt { text: row.modelData.name; font.bold: true }
                            Txt { text: row.modelData.version || ""; color: T.dim; font.pixelSize: 11 }
                        }
                        Txt {
                            Layout.fillWidth: true
                            text: Copy.NOTES[row.modelData.name] || ""
                            visible: !!text
                            color: T.dim
                            font.pixelSize: 12
                        }
                    }
                    Txt { text: Copy.ROLES[row.modelData.role] || row.modelData.role; color: T.dim; font.pixelSize: 12 }
                }
            }
        }
    }
}
