pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

PageBody {
    limit: 590
    Txt {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        text: "⚿"
        font.pixelSize: 50
        color: T.soil
    }
    Txt {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        text: "开启胶囊"
        font.bold: true
        font.pixelSize: 28
    }
    Txt {
        Layout.fillWidth: true
        text: "输入 8 位胶囊码。到了开启时间，就能读到里面的话；还没到，就陪它一起倒数。"
        color: T.dim
    }
    CodeCells {
        id: cells
        Layout.alignment: Qt.AlignHCenter
    }
    Pill {
        Layout.alignment: Qt.AlignHCenter
        text: "开启"
        primary: true
        onClicked: cells.submit()
    }
    Txt {
        visible: !!T.s.auth.id
        text: "我封存过的胶囊"
        font.bold: true
    }
    Repeater {
        model: T.s.auth.id ? T.s.sealed : []
        Pill {
            required property var modelData
            Layout.fillWidth: true
            text: modelData.title + "    " + modelData.code
            onClicked: T.app.detail(modelData.code)
        }
    }
}
