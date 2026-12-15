import QtQuick
import ".."

/*!
  Flat Metro tile button: no radius, accent background by default.
  Set `outline: true` for a hollow (border only) variant.
*/
Rectangle {
    id: control

    property string text: ""
    property color background: App.accentColor
    property color foreground: "#FFFFFF"
    property int fontSize: 16
    property bool outline: false
    signal clicked()

    radius: 0
    implicitWidth: 96
    implicitHeight: 52
    color: outline ? "#000000" : background
    border.width: outline ? 2 : 0
    border.color: App.accentColor
    opacity: enabled ? 1 : 0.45

    Text {
        anchors.centerIn: parent
        text: control.text
        color: control.outline ? App.accentColor : control.foreground
        font.family: Theme.fontFamily
        font.pixelSize: control.fontSize
    }

    // hover / pressed feedback (keeps the accent colour untouched)
    Rectangle {
        anchors.fill: parent
        color: "#26FFFFFF"
        visible: mouseArea.containsMouse && !mouseArea.pressed
    }
    Rectangle {
        anchors.fill: parent
        color: "#1A000000"
        visible: mouseArea.pressed
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: control.enabled
        enabled: control.enabled
        cursorShape: control.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: control.clicked()
    }
}
