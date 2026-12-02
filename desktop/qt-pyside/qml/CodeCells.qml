pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: box
    property bool compact: false
    signal submit
    spacing: 6
    RowLayout {
        id: line
        spacing: T.s.codeOK ? 0 : 4
        Behavior on spacing {
            NumberAnimation {
                duration: T.s.reduced ? 0 : 220
            }
        }
        Repeater {
            model: 8
            Rectangle {
                required property int index
                implicitWidth: box.compact ? 25 : 36
                implicitHeight: box.compact ? 34 : 46
                radius: 7
                color: T.card
                border.color: T.s.codeOK ? T.green : input.activeFocus && index === Math.min(7, input.cursorPosition) ? T.accent : T.line
                Txt {
                    anchors.centerIn: parent
                    text: input.text[parent.index] || ""
                    font.bold: true
                    font.pixelSize: 18
                }
                TapHandler {
                    onTapped: {
                        input.forceActiveFocus();
                        input.cursorPosition = Math.min(parent.index, input.length);
                    }
                }
            }
        }
    }
    TextInput {
        id: input
        Layout.preferredHeight: 0
        Layout.preferredWidth: 0
        opacity: 0
        activeFocusOnTab: true
        Accessible.name: "8 位胶囊码"
        selectByMouse: true
        onTextEdited: {
            let clean = text.toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, 8);
            text = clean;
            T.app.code_input(clean, false);
        }
        Keys.onPressed: event => {
            if (event.matches(StandardKey.Paste)) {
                selectAll();
                paste();
                event.accepted = true;
            }
        }
        onAccepted: T.app.code_input(text, true)
    }
    onSubmit: T.app.code_input(input.text, true)
    Txt {
        text: T.s.codeError || ""
        color: T.bad
        visible: !!text
        Layout.fillWidth: true
        onTextChanged: if (text && !T.s.reduced)
            shake.restart()
    }
    SequentialAnimation {
        id: shake
        NumberAnimation {
            target: line
            property: "Layout.leftMargin"
            to: 5
            duration: 65
        }
        NumberAnimation {
            target: line
            property: "Layout.leftMargin"
            to: 0
            duration: 80
        }
    }
}
