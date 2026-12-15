pragma ComponentBehavior: Bound
import QtQuick
import "components"

Rectangle {
    anchors.fill: parent

    Column {
        id: aboutColumn
        anchors.fill: parent
        spacing: 16

        Text {
            text: "About"
            anchors.left: aboutColumn.left
            anchors.leftMargin: 16
            font.pixelSize: 38
            font.weight: Font.Bold
            color: "#FFFFFF"
        }

        MetroButton {
            id: restartOOBEButton
            text: "Restart OOBE"
            fontSize: 15
            width: aboutColumn.width - 32
            height: 40
            outline: true
            onClicked: {
                // Handle restart OOBE
            }
        }
    }
}
