import QtQuick
import ".."

/*!
  Single key of the Metro keyboard.
  Either `label` (text) or `glyph` ("shift", "backspace", "space") is shown.
*/
Rectangle {
    id: key

    property string label: ""
    property string glyph: ""
    property int labelSize: 20
    property bool special: false
    property bool highlighted: false
    signal clicked()

    radius: 0
    width: 42
    height: 46
    color: key.highlighted ? App.accentColor
                           : (key.special ? "#161616" : "#2D2D2D")

    Text {
        visible: key.label !== ""
        anchors.centerIn: parent
        text: key.label
        color: "#FFFFFF"
        font.family: Theme.fontFamily
        font.pixelSize: key.labelSize
    }

    ShiftGlyph {
        visible: key.glyph === "shift"
        anchors.centerIn: parent
        color: "#FFFFFF"
    }

    BackspaceGlyph {
        visible: key.glyph === "backspace"
        anchors.centerIn: parent
        color: "#FFFFFF"
    }

    Rectangle {
        visible: key.glyph === "space"
        width: 60
        height: 2
        anchors.centerIn: parent
        color: "#8A8A8A"
    }

    Rectangle {
        anchors.fill: parent
        color: "#26FFFFFF"
        visible: mouseArea.pressed
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: key.clicked()
    }
}
