import QtQuick
import ".."

/*!
  Windows Phone 8.1 style settings row with a square switch on the right.
  The owner binds `checked` to shared state and handles `toggled()`.
*/
Item {
    id: row

    property string label: ""
    property string subtitle: ""
    property bool checked: false
    signal toggled()

    width: parent ? parent.width : 300
    implicitHeight: Math.max(52, textColumn.implicitHeight + 16)

    Column {
        id: textColumn
        anchors.left: parent.left
        anchors.right: switchTrack.left
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3

        Text {
            width: parent.width
            text: row.label
            color: "#FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 17
            wrapMode: Text.WordWrap
        }

        Text {
            width: parent.width
            visible: text.length > 0
            text: row.subtitle
            color: "#8E8E8E"
            font.family: Theme.fontFamily
            font.pixelSize: 12
            wrapMode: Text.WordWrap
        }
    }

    Rectangle {
        id: switchTrack
        width: 44
        height: 22
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        color: row.checked ? App.accentColor : "#000000"
        border.width: 2
        border.color: row.checked ? App.accentColor : "#8E8E8E"

        Behavior on color { ColorAnimation { duration: 100 } }

        Rectangle {
            width: 12
            height: 12
            anchors.verticalCenter: parent.verticalCenter
            x: row.checked ? parent.width - width - 5 : 5
            color: row.checked ? "#FFFFFF" : "#8E8E8E"

            Behavior on x { NumberAnimation { duration: 100 } }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.toggled()
    }
}
