pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.impl
import "AboutCopy.js" as Copy

PageBody {
    id: page
    objectName: "aboutPage"
    readonly property bool compact: availableWidth < 720
    component Eyebrow: Txt {
        font.pixelSize: 11
        font.letterSpacing: 1.5
        color: T.dim
    }
    component Heading: Txt {
        font.pixelSize: 20
        font.bold: true
    }
    Panel {
        Layout.fillWidth: true
        implicitHeight: header.implicitHeight + 40
        RowLayout {
            id: header
            x: 20
            y: 20
            width: parent.width - 40
            spacing: page.compact ? 12 : 22
            SoilView {
                Layout.preferredWidth: page.compact ? 62 : 100
                Layout.preferredHeight: Layout.preferredWidth
                opened: true
                windy: true
                horizon: .58
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Eyebrow { text: "ABOUT" }
                RowLayout {
                    Txt { text: "HelloTime Pro"; font.bold: true; font.pixelSize: page.compact ? 21 : 28 }
                    Rectangle {
                        implicitWidth: 42
                        Layout.preferredHeight: 20
                        radius: 10
                        color: "transparent"
                        border.color: T.line
                        Txt { anchors.centerIn: parent; text: "v2.0"; font.pixelSize: 11; color: T.dim }
                    }
                }
                Txt { text: "有些话，要等一等再说。"; font.pixelSize: 18; color: T.green }
                Txt {
                    Layout.fillWidth: true
                    text: "一款时间胶囊应用：写下一段话，设定一个未来的时刻，封存之后谁也打不开，直到那一刻到来。你可以把它发布到广场，也可以只把胶囊码交给一个人。"
                    color: T.dim
                }
            }
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        Heading { text: "此刻运行的技术栈" }
        Txt {
            Layout.fillWidth: true
            text: "侧栏底部和这里展示的内容，都来自后端的健康检查接口——换一个后端，它们会跟着变。"
            color: T.dim
        }
        RowLayout {
            Rectangle { implicitWidth: 7; implicitHeight: 7; radius: 4; color: T.s.health.status ? T.green : T.bad }
            Txt { text: (T.s.health.status ? "后端在线" : "后端离线") + " · GET /api/v1/health"; color: T.dim; font.pixelSize: 12 }
        }
    }
    GridLayout {
        Layout.fillWidth: true
        columns: page.compact ? 1 : 2
        columnSpacing: 14
        rowSpacing: 14
        StackCard { frontend: true }
        StackCard { frontend: false }
    }
    ColumnLayout {
        Eyebrow { text: "FEATURES" }
        Heading { text: "它能做什么" }
    }
    GridLayout {
        Layout.fillWidth: true
        columns: page.availableWidth < 480 ? 1 : page.compact ? 2 : 3
        columnSpacing: 12
        rowSpacing: 12
        Repeater {
            model: Copy.FEAT
            Panel {
                id: feature
                required property var modelData
                required property int index
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                implicitHeight: Math.max(120, content.implicitHeight + 32)
                ColumnLayout {
                    id: content
                    x: 16
                    y: 16
                    width: parent.width - 32
                    IconImage {
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20
                        color: T.accent
                        source: "icons/" + ["user", "create", "hourglass", "globe", "heart", "theme"][feature.index] + ".svg"
                    }
                    Txt { text: feature.modelData[0]; font.bold: true }
                    Txt { Layout.fillWidth: true; text: feature.modelData[1]; color: T.dim }
                }
            }
        }
    }
    ColumnLayout {
        Eyebrow { text: "PRINCIPLES" }
        Heading { text: "四条原则" }
        Txt { text: "这个仓库为什么长成现在的样子。"; color: T.dim }
    }
    Panel {
        Layout.fillWidth: true
        implicitHeight: principles.implicitHeight + 36
        GridLayout {
            id: principles
            x: 18
            y: 18
            width: parent.width - 36
            columns: page.availableWidth < 480 ? 1 : page.compact ? 2 : 4
            columnSpacing: 16
            rowSpacing: 12
            Repeater {
                model: Copy.TEN
                ColumnLayout {
                    id: principle
                    required property var modelData
                    Layout.alignment: Qt.AlignTop
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Txt { text: principle.modelData[0]; font.bold: true }
                    Txt { Layout.fillWidth: true; text: principle.modelData[1]; color: T.dim }
                }
            }
        }
    }
    Txt {
        text: "源码：实现位于仓库的 desktop/qt-pyside 与 backends/ 目录。MIT License，本项目用于教学与研究，不面向生产环境。"
        Layout.fillWidth: true
        color: T.dim
        font.pixelSize: 12
    }
}
