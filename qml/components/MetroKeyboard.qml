pragma ComponentBehavior: Bound
import QtQuick
import ".."

/*!
  On-screen Metro keyboard: really types into `target` (a MetroField).

  - Shift: latches uppercase for the next character
  - Backspace: removes the last character
  - Layout key: switches between EN / RU (initial layout follows the
    language chosen on the first wizard step)
*/
Item {
    id: kb

    property MetroField target: null
    property string layout: App.languageCode === "ru" ? "ru" : "en"
    property bool shift: false

    height: 226

    readonly property var letterRows: layout === "ru"
        ? ["йцукенгшщзхъ", "фывапролджэ", "ячсмитьбю"]
        : ["qwertyuiop", "asdfghjkl", "zxcvbnm"]

    readonly property int n1: letterRows[0].length
    readonly property int n2: letterRows[1].length
    readonly property int n3: letterRows[2].length

    readonly property real availableWidth: width - 8
    readonly property real keyWidth1: (availableWidth - 4 * (n1 - 1)) / n1
    readonly property real keyWidth2: (availableWidth - 4 * (n2 - 1)) / n2
    readonly property real keyWidth3: (availableWidth - 108 - 4 * (n3 + 1)) / n3

    function press(letter) {
        if (!target)
            return
        target.insert(shift ? letter.toUpperCase() : letter)
        if (shift)
            shift = false
    }

    function backspace() {
        if (target)
            target.backspace()
    }

    Rectangle {
        anchors.fill: parent
        color: "#0D0D0D"
    }

    Column {
        id: rows
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        anchors.topMargin: 10
        anchors.bottomMargin: 10
        spacing: 6

        // ---------------------------------------------------- row 1
        Row {
            id: row1
            width: parent.width
            height: 46
            spacing: 4

            Repeater {
                model: kb.n1

                delegate: KeyboardKey {
                    required property int index

                    width: kb.keyWidth1
                    height: 46
                    label: kb.letterRows[0][index]
                    labelSize: 20
                    onClicked: kb.press(kb.letterRows[0][index])
                }
            }
        }

        // ---------------------------------------------------- row 2 (centred)
        Item {
            width: parent.width
            height: 46

            Row {
                id: row2
                height: 46
                spacing: 4
                anchors.centerIn: parent

                Repeater {
                    model: kb.n2

                    delegate: KeyboardKey {
                        required property int index

                        width: kb.keyWidth2
                        height: 46
                        label: kb.letterRows[1][index]
                        labelSize: 20
                        onClicked: kb.press(kb.letterRows[1][index])
                    }
                }
            }
        }

        // ---------------------------------------------------- row 3
        Row {
            id: row3
            width: parent.width
            height: 46
            spacing: 4

            KeyboardKey {
                width: 54
                height: 46
                special: true
                glyph: "shift"
                highlighted: kb.shift
                onClicked: kb.shift = !kb.shift
            }

            Repeater {
                model: kb.n3

                delegate: KeyboardKey {
                    required property int index

                    width: kb.keyWidth3
                    height: 46
                    label: kb.letterRows[2][index]
                    labelSize: 18
                    onClicked: kb.press(kb.letterRows[2][index])
                }
            }

            KeyboardKey {
                width: 54
                height: 46
                special: true
                glyph: "backspace"
                onClicked: kb.backspace()
            }
        }

        // ---------------------------------------------------- row 4
        Row {
            id: row4
            width: parent.width
            height: 46
            spacing: 4

            KeyboardKey {
                width: 62
                height: 46
                special: true
                labelSize: 15
                label: kb.layout === "ru" ? "RU" : "EN"
                onClicked: kb.layout = (kb.layout === "ru" ? "en" : "ru")
            }

            KeyboardKey {
                width: row4.width - 62 - 44 - 44 - 12
                height: 46
                glyph: "space"
                onClicked: kb.press(" ")
            }

            KeyboardKey {
                width: 44
                height: 46
                labelSize: 18
                label: ","
                onClicked: kb.press(",")
            }

            KeyboardKey {
                width: 44
                height: 46
                labelSize: 18
                label: "."
                onClicked: kb.press(".")
            }
        }
    }
}
