import QtQuick
import ".."

/*!
  Metro input field: small label, value line and an accent underline.
  Text is edited by the on-screen MetroKeyboard through insert()/backspace().
*/
Item {
    id: field

    property string label: ""
    property string text: ""
    property bool password: false
    property bool active: false
    property int maximumLength: 24
    property bool caretOn: true

    signal activated()

    width: 300
    height: 62

    function insert(str) {
        if (text.length + str.length > maximumLength)
            return
        text = text + str
    }

    function backspace() {
        if (text.length > 0)
            text = text.substring(0, text.length - 1)
    }

    function clear() {
        text = ""
    }

    readonly property string shownText: password ? "•".repeat(text.length) : text

    onActiveChanged: {
        if (active)
            caretOn = true
    }

    Timer {
        id: blink
        running: field.active
        repeat: true
        interval: 520
        onTriggered: field.caretOn = !field.caretOn
    }

    Text {
        id: labelText
        anchors.left: parent.left
        anchors.top: parent.top
        text: field.label
        color: field.active ? App.accentColor : "#8A8A8A"
        font.family: Theme.fontFamily
        font.pixelSize: 13
    }

    Text {
        id: valueText
        anchors.left: parent.left
        anchors.top: labelText.bottom
        anchors.topMargin: 5
        width: parent.width
        text: field.shownText
        color: "#FFFFFF"
        font.family: Theme.fontFamily
        font.pixelSize: 21
        elide: Text.ElideRight
    }

    Rectangle {
        id: caret
        width: 2
        height: 24
        x: valueText.x + Math.min(valueText.contentWidth, valueText.width - 4) + 3
        y: valueText.y + 1
        color: App.accentColor
        visible: field.active && field.caretOn
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 2
        color: field.active ? App.accentColor : "#FFFFFF"
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.IBeamCursor
        onClicked: field.activated()
    }
}
