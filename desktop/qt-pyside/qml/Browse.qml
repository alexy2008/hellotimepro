pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

PageBody {
    id: root
    property bool home: T.s.page === "home"
    readonly property var dataSet: (home ? T.s.home : T.s.plaza) || {}
    readonly property var stats: dataSet.stats || {}
    readonly property var counts: stats.counts || {}
    readonly property var featured: dataSet.featured || {}
    readonly property var items: dataSet.items || []
    readonly property int cols: availableWidth > 840 ? 3 : availableWidth > 540 ? 2 : 1
    function search(status, sort, page) {
        T.app.search(T.s.query, sort, status, page);
    }
    GridLayout {
        visible: root.home
        Layout.fillWidth: true
        columns: root.availableWidth > 655 ? 2 : 1
        columnSpacing: 20
        rowSpacing: 12
        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 330
            spacing: 12
            Txt {
                text: "HELLOTIME PRO · 时间胶囊"
                font.letterSpacing: 1.7
                font.pixelSize: 11
                color: T.soil
                font.bold: true
            }
            Txt {
                text: "把此刻，寄给未来。"
                font.pixelSize: root.availableWidth > 750 ? 36 : 29
                font.bold: true
            }
            Txt {
                Layout.fillWidth: true
                text: "写下一段话，选定一个未来的时刻，把它封进胶囊。\n在那之前，谁也读不到——包括你自己。"
                color: T.dim
                lineHeight: 1.3
            }
            Flow {
                Layout.fillWidth: true
                spacing: 6
                Pill {
                    text: "写一枚胶囊"
                    primary: true
                    onClicked: T.go("create")
                }
                Pill {
                    text: "逛逛胶囊广场"
                    onClicked: T.go("plaza")
                }
            }
            Txt {
                text: "已有胶囊码？在这里开启"
                font.pixelSize: 12
                color: T.dim
            }
            RowLayout {
                CodeCells {
                    id: quick
                    compact: true
                }
                Pill {
                    text: "开启"
                    onClicked: quick.submit()
                }
            }
            Txt {
                text: "●   此刻 · " + Qt.formatDateTime(new Date(T.clock), "yyyy.MM.dd hh:mm:ss")
                color: T.green
                font.pixelSize: 12
            }
        }
        Panel {
            Layout.fillWidth: true
            Layout.preferredWidth: 300
            Layout.preferredHeight: 240
            SoilView {
                anchors.fill: parent
                anchors.margins: 1
                anchors.bottomMargin: 68
                horizon: .42
                windy: true
                progress: .82
            }
            Rectangle {
                anchors {
                    bottom: parent.bottom
                    left: parent.left
                    right: parent.right
                }
                height: 68
                color: T.card
                Column {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 3
                    Txt {
                        text: "广场上最受期待的一枚"
                        font.pixelSize: 11
                        color: T.soil
                    }
                    Txt {
                        width: parent.width
                        text: root.featured.title || "暂无封存中的胶囊"
                        font.bold: true
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }
            }
            TapHandler {
                onTapped: if (root.featured.code)
                    T.app.detail(root.featured.code)
            }
        }
    }
    GridLayout {
        visible: root.home
        Layout.fillWidth: true
        columns: root.availableWidth < 500 ? 2 : 4
        Repeater {
            model: [["广场胶囊", root.counts.all], ["封存中", root.counts.unopened], ["已开启", root.counts.opened], ["最远开启年份", (root.stats.farthestOpenAt || "").slice(0, 4)]]
            Panel {
                id: statCard
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredHeight: 76
                Column {
                    anchors.centerIn: parent
                    spacing: 2
                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: String(statCard.modelData[1] ?? "—")
                        font.pixelSize: 22
                        font.bold: true
                        color: T.soil
                    }
                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: statCard.modelData[0]
                        color: T.dim
                        font.pixelSize: 12
                    }
                }
            }
        }
    }
    RowLayout {
        visible: root.home
        Layout.fillWidth: true
        ColumnLayout {
            Layout.fillWidth: true
            Txt {
                text: "广场上的新胶囊"
                font.pixelSize: 21
                font.bold: true
            }
            Txt {
                text: "最近封存、愿意被看见的几枚。"
                color: T.dim
            }
        }
        Pill {
            text: "去胶囊广场"
            onClicked: T.go("plaza")
        }
    }
    Txt {
        visible: !root.home
        Layout.fillWidth: true
        color: T.dim
        text: "这里陈列着愿意被看见的胶囊。封存中的只露出标题与倒计时；时间到了，才会交出里面的话。"
    }
    Flow {
        visible: !root.home
        Layout.fillWidth: true
        spacing: 5
        Repeater {
            model: [["all", "全部"], ["unopened", "封存中"], ["opened", "已开启"]]
            Pill {
                required property var modelData
                text: modelData[1] + " " + (root.counts[modelData[0]] ?? "")
                primary: T.s.status === modelData[0]
                onClicked: root.search(modelData[0], T.s.sort, 1)
            }
        }
        Pill {
            text: (T.s.sort === "new" ? "最新封存" : "最热收藏") + " ▾"
            onClicked: sortMenu.open()
            Menu {
                id: sortMenu
                MenuItem {
                    text: "最新封存"
                    onTriggered: root.search(T.s.status, "new", 1)
                }
                MenuItem {
                    text: "最热收藏"
                    onTriggered: root.search(T.s.status, "hot", 1)
                }
            }
        }
        Pill {
            text: "我也放一枚"
            onClicked: T.go("create")
        }
    }
    StatePage {
        visible: !!T.s.error || !root.items.length
        message: T.s.error || (T.s.busy ? "正在读取胶囊…" : "没有找到胶囊")
        retry: !!T.s.error
        onRetried: T.go(T.s.page)
    }
    GridView {
        id: grid
        visible: !T.s.error
        Layout.fillWidth: true
        Layout.preferredHeight: Math.ceil(count / root.cols) * cellHeight
        interactive: false
        model: root.items
        cellWidth: width / root.cols
        cellHeight: 259
        delegate: CapsuleCard {
            id: tile
            required property var modelData
            required property int index
            capsule: modelData
            width: grid.cellWidth - 8
            height: grid.cellHeight - 12
            rank: !root.home && T.s.sort === "hot" && !T.s.query && T.s.pageNumber === 1 && index < 3 ? index + 1 : 0
            Component.onCompleted: if (!T.s.reduced)
                enter.start()
            SequentialAnimation {
                id: enter
                PropertyAction {
                    target: tile
                    property: "opacity"
                    value: 0
                }
                PauseAnimation {
                    duration: tile.index * 35
                }
                NumberAnimation {
                    target: tile
                    property: "opacity"
                    to: 1
                    duration: 220
                }
            }
        }
    }
    RowLayout {
        visible: !root.home && !!root.dataSet.pagination
        Layout.alignment: Qt.AlignHCenter
        Pill {
            text: "上一页"
            enabled: T.s.pageNumber > 1
            onClicked: root.search(T.s.status, T.s.sort, T.s.pageNumber - 1)
        }
        Txt {
            text: T.s.pageNumber + " / " + Math.max(1, root.dataSet.pagination?.totalPages || 1)
        }
        Pill {
            text: "下一页"
            enabled: T.s.pageNumber < (root.dataSet.pagination?.totalPages || 1)
            onClicked: root.search(T.s.status, T.s.sort, T.s.pageNumber + 1)
        }
    }
}
