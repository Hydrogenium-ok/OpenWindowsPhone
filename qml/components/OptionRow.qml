import QtQuick
import ".."

/*!
  Selectable list row used by the language picker.
*/
Rectangle {
    id: row

    property string label: ""
    property bool selected: false
    signal clicked()

    radius: 0
    height: 46
    color: selected ? App.accentColor
                    : (mouseArea.containsMouse ? "#1E1E1E" : "#000000")
    border.width: selected ? 0 : 1
    border.color: "#2E2E2E"

    Text {
        anchors.centerIn: parent
        text: row.label
        color: "#FFFFFF"
        font.family: Theme.fontFamily
        font.pixelSize: 17
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.clicked()
    }
}
