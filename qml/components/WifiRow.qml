import QtQuick
import ".."

/*!
  Wi-Fi network row: signal bars, SSID and an optional padlock.
*/
Rectangle {
    id: row

    property string ssid: ""
    property int strength: 4
    property bool secured: true
    property bool selected: false
    signal clicked()

    radius: 0
    height: 56
    color: selected ? App.accentColor
                    : (mouseArea.containsMouse ? "#1E1E1E" : "#000000")
    border.width: selected ? 0 : 1
    border.color: "#2E2E2E"

    SignalBars {
        id: signalIcon
        anchors.left: parent.left
        anchors.leftMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        strength: row.strength
    }

    Text {
        anchors.left: signalIcon.right
        anchors.leftMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        text: row.ssid
        color: "#FFFFFF"
        font.family: Theme.fontFamily
        font.pixelSize: 17
    }

    LockIcon {
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        visible: row.secured
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.clicked()
    }
}
