pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

PageBody {
    id: root
    Txt {
        Layout.fillWidth: true
        text: "写给未来的自己，或者某个还没出现的人。合上之后，在开启时间到来之前，没有任何人能读到它。"
        color: T.dim
    }
    GridLayout {
        Layout.fillWidth: true
        columns: root.availableWidth > 760 ? 2 : 1
        columnSpacing: 18
        rowSpacing: 18
        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 390
            Layout.alignment: Qt.AlignTop
            spacing: 12
            Panel {
                Layout.fillWidth: true
                implicitHeight: 320
                color: T.paper
                Image {
                    anchors.fill: parent
                    source: "icons/grain.svg"
                    fillMode: Image.Tile
                    opacity: .22
                }
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    Field {
                        Layout.fillWidth: true
                        text: T.s.draft.title || ""
                        font.pixelSize: 21
                        font.bold: true
                        placeholderText: "给这枚胶囊起个名字"
                        background: null
                        onTextEdited: {
                            let v = Array.from(text).slice(0, 60).join("");
                            if (v !== text)
                                text = v;
                            T.app.edit("title", v);
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: T.line
                    }
                    ScrollView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        TextArea {
                            id: body
                            wrapMode: TextEdit.Wrap
                            color: T.ink
                            placeholderTextColor: T.dim
                            selectByMouse: true
                            background: null
                            placeholderText: "在这里写下想交给未来的话。\n可以是此刻的天气、正在读的书、一个小小的约定，\n或者只是一句：嘿，你还好吗？"
                            text: T.s.draft.content || ""
                            onTextChanged: if (activeFocus && text !== T.s.draft.content) {
                                let v = Array.from(text).slice(0, 5000).join("");
                                T.app.edit("content", v);
                            }
                        }
                    }
                    Txt {
                        Layout.alignment: Qt.AlignRight
                        text: Array.from(T.s.draft.content || "").length + " / 5000"
                        font.pixelSize: 11
                        color: T.dim
                    }
                }
            }
            RowLayout {
                Pill {
                    text: T.s.writing ? "正在代笔…" : "✦ AI 代笔"
                    enabled: !T.s.writing
                    onClicked: T.act("ai")
                }
                Txt {
                    Layout.fillWidth: true
                    text: T.s.aiNote || "标题留空时，AI 会顺便起个标题"
                    color: T.dim
                    font.pixelSize: 12
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Txt {
                    text: "没有头绪？试试这些"
                    font.bold: true
                    Layout.fillWidth: true
                }
                Pill {
                    text: "换一批"
                    flatLook: true
                    onClicked: T.act("topics")
                }
            }
            Repeater {
                model: T.s.topics || []
                Pill {
                    required property var modelData
                    Layout.fillWidth: true
                    text: modelData.title + " · " + modelData.openInDays + " 天后"
                    hint: modelData.hint
                    onClicked: {
                        T.app.edit("title", modelData.title);
                        T.act("ai");
                    }
                }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 330
            Layout.alignment: Qt.AlignTop
            spacing: 12
            DepthPicker {}
            Panel {
                Layout.fillWidth: true
                implicitHeight: 64
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    ColumnLayout {
                        Layout.fillWidth: true
                        Txt {
                            text: "发布到胶囊广场"
                            font.bold: true
                        }
                        Txt {
                            Layout.fillWidth: true
                            text: T.s.draft.inPlaza ? "标题与昵称公开展示，内容到时间才可见" : "仅凭胶囊码可见"
                            color: T.dim
                            font.pixelSize: 11
                        }
                    }
                    Switch {
                        checked: !!T.s.draft.inPlaza
                        onToggled: T.app.edit("in_plaza", checked)
                    }
                }
            }
            Pill {
                Layout.fillWidth: true
                text: T.s.submitting ? "正在封存…" : "封存胶囊"
                primary: true
                enabled: !T.s.submitting
                onClicked: T.act("seal")
            }
            Txt {
                Layout.fillWidth: true
                color: T.bad
                text: T.s.formError || ""
                visible: !!text
            }
            Txt {
                Layout.fillWidth: true
                color: T.dim
                font.pixelSize: 12
                lineHeight: 1.45
                text: "• 封存后会得到一串 8 位胶囊码，它是开启胶囊的凭证，也能分享给别人。\n• 到开启时间之前，内容对所有人不可见——包括写下它的你。\n• 封存后，内容和开启时间都不能再修改；可以在「我创建的」里删除。"
            }
        }
    }
}
