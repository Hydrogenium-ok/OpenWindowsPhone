import QtQuick
import ".."

/*!
  Colour tile of the theme picker (4 x 5 grid of classic WP colours).
*/
Rectangle {
    id: tile

    property color swatch: "#FFFFFF"
    property string label: ""
    property bool selected: false
    signal clicked()

    radius: 0
    color: swatch
    border.width: selected ? 4 : 0
    border.color: "#FFFFFF"

    MetroIcon {
        anchors.centerIn: parent
        visible: tile.selected
        name: "check"
        color: "#FFFFFF"
        size: 30
    }

    Rectangle {
        anchors.fill: parent
        color: "#30FFFFFF"
        visible: mouseArea.containsMouse && !tile.selected
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.clicked()
    }
}
