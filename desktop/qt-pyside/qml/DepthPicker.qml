pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Panel {
    id: root
    Layout.fillWidth: true
    implicitHeight: body.implicitHeight + 28
    readonly property double at: T.s.draft.at || Date.now()
    readonly property var anchorsSec: {
        let d = new Date(T.clock);
        function years(n) {
            let y = new Date(d);
            y.setUTCFullYear(y.getUTCFullYear() + n);
            if (y.getUTCMonth() !== d.getUTCMonth())
                y.setUTCDate(0);
            return (y - d) / 1000;
        }
        return [60, 3600, 86400, 604800, 2592000, 15724800, years(1), years(3), years(5), years(10)];
    }
    readonly property var labels: ["1 分钟", "1 小时", "1 天", "1 周", "1 个月", "半年", "1 年", "3 年", "5 年", "10 年"]
    readonly property real position: {
        let sec = Math.max(60, (at - T.clock) / 1000), a = anchorsSec;
        for (let i = 1; i < a.length; i++)
            if (sec <= a[i])
                return ((i - 1) + Math.log(sec / a[i - 1]) / Math.log(a[i] / a[i - 1])) / 9;
        return 1;
    }
    function setAt(t) {
        T.app.edit("at", Math.max(Date.now() + 61000, Math.min(Date.now() + anchorsSec[9] * 1000 - 1000, t)));
    }
    function pick(pos, snap) {
        let p = Math.max(0, Math.min(9, pos * 9));
        if (snap && Math.abs(p - Math.round(p)) < .16)
            p = Math.round(p);
        let i = Math.min(8, Math.floor(p)), a = anchorsSec;
        setAt(Date.now() + a[i] * Math.pow(a[i + 1] / a[i], p - i) * 1000);
    }
    ColumnLayout {
        id: body
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 14
        }
        spacing: 7
        Txt {
            text: "选一个开启的时刻"
            font.pixelSize: 18
            font.bold: true
        }
        Txt {
            text: "把种子往下埋——埋得越深，睡得越久"
            color: T.dim
            Layout.fillWidth: true
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Item {
                id: ruler
                Layout.preferredWidth: 100
                Layout.preferredHeight: 245
                activeFocusOnTab: true
                Accessible.role: Accessible.Slider
                Accessible.name: "开启时间 · 土层深度尺"
                Rectangle {
                    x: 4
                    y: 8
                    width: 28
                    height: parent.height - 16
                    radius: 14
                    gradient: Gradient {
                        GradientStop {
                            position: 0
                            color: "#c8ab8a"
                        }
                        GradientStop {
                            position: .5
                            color: "#9e7756"
                        }
                        GradientStop {
                            position: 1
                            color: "#59412e"
                        }
                    }
                    Image {
                        anchors.fill: parent
                        source: "icons/grain.svg"
                        fillMode: Image.Tile
                        opacity: .45
                    }
                }
                Repeater {
                    model: root.labels
                    Txt {
                        required property int index
                        required property string modelData
                        x: 36
                        y: 5 + index * (ruler.height - 22) / 9
                        text: "–  " + modelData
                        font.pixelSize: 11
                        color: Math.abs(root.position * 9 - index) < .15 ? T.soil : T.dim
                    }
                }
                Rectangle {
                    x: 9
                    y: 5 + root.position * (ruler.height - 22)
                    width: 18
                    height: 12
                    radius: 7
                    rotation: -22
                    color: "#edd1a9"
                    border.color: ruler.activeFocus ? T.accent : "#74583e"
                    border.width: 2
                }
                MouseArea {
                    anchors.fill: parent
                    onPressed: m => {
                        ruler.forceActiveFocus();
                        root.pick((m.y - 9) / (height - 22), true);
                    }
                    onPositionChanged: m => {
                        if (pressed)
                            root.pick((m.y - 9) / (height - 22), true);
                    }
                    onWheel: w => {
                        root.pick(root.position - Math.sign(w.angleDelta.y) / 90, false);
                        w.accepted = true;
                    }
                }
                Keys.onPressed: e => {
                    let p = root.position;
                    switch (e.key) {
                    case Qt.Key_Up:
                    case Qt.Key_Left:
                        p -= 1 / 90;
                        break;
                    case Qt.Key_Down:
                    case Qt.Key_Right:
                        p += 1 / 90;
                        break;
                    case Qt.Key_PageUp:
                        p = (Math.ceil(p * 9 - .01) - 1) / 9;
                        break;
                    case Qt.Key_PageDown:
                        p = (Math.floor(p * 9 + .01) + 1) / 9;
                        break;
                    case Qt.Key_Home:
                        p = 0;
                        break;
                    case Qt.Key_End:
                        p = 1;
                        break;
                    default:
                        return;
                    }
                    root.pick(p, false);
                    e.accepted = true;
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8
                Txt {
                    text: "沉睡 " + T.duration((root.at - T.clock) / 1000) + "\n后开启"
                    font.bold: true
                    font.pixelSize: 20
                    Layout.fillWidth: true
                }
                Txt {
                    text: T.time(root.at)
                    color: T.dim
                    font.pixelSize: 12
                }
                Pill {
                    text: "微调日期时间 ▾"
                    font.pixelSize: 12
                    onClicked: calendar.showDate()
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: [["1m", "1 分钟后"], ["tm", "明早 9 点"], ["1w", "一周后"], ["1mo", "一个月后"], ["1y", "一年后"], ["5y", "五年后"], ["10y", "十年后"]]
                        Pill {
                            required property var modelData
                            text: modelData[1]
                            font.pixelSize: 11
                            horizontalPadding: 8
                            implicitHeight: 26
                            onClicked: T.app.choose(modelData[0])
                        }
                    }
                }
            }
        }
        Txt {
            text: "最早 1 分钟后 · 最晚 10 年内"
            color: T.dim
            font.pixelSize: 11
        }
    }
    Popup {
        id: calendar
        parent: Overlay.overlay
        anchors.centerIn: parent
        padding: 14
        modal: true
        width: 310
        property date month: new Date()
        function showDate() {
            month = new Date(root.at);
            open();
        }
        function shift(n) {
            month = new Date(month.getFullYear(), month.getMonth() + n, 1);
        }
        background: Panel {}
        contentItem: ColumnLayout {
            RowLayout {
                Pill {
                    text: "‹"
                    onClicked: calendar.shift(-1)
                }
                Txt {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: Qt.formatDate(calendar.month, "yyyy 年 M 月")
                }
                Pill {
                    text: "›"
                    onClicked: calendar.shift(1)
                }
            }
            DayOfWeekRow {
                Layout.fillWidth: true
                locale: Qt.locale("zh_CN")
            }
            MonthGrid {
                Layout.fillWidth: true
                month: calendar.month.getMonth()
                year: calendar.month.getFullYear()
                locale: Qt.locale("zh_CN")
                onClicked: date => {
                    let t = new Date(root.at);
                    date.setHours(t.getHours(), t.getMinutes());
                    root.setAt(date.getTime());
                    calendar.month = new Date(root.at);
                }
            }
            RowLayout {
                Txt {
                    text: "时"
                }
                SpinBox {
                    from: 0
                    to: 23
                    value: new Date(root.at).getHours()
                    onValueModified: {
                        let d = new Date(root.at);
                        d.setHours(value);
                        root.setAt(+d);
                    }
                }
                Txt {
                    text: "分"
                }
                SpinBox {
                    from: 0
                    to: 59
                    value: new Date(root.at).getMinutes()
                    onValueModified: {
                        let d = new Date(root.at);
                        d.setMinutes(value);
                        root.setAt(+d);
                    }
                }
            }
            Pill {
                text: "就这一刻"
                Layout.alignment: Qt.AlignRight
                primary: true
                onClicked: calendar.close()
            }
        }
    }
}
