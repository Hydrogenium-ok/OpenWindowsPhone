import QtQuick

/*!
  Minimal white system-bar icon button: no background, no radius, no
  coloured chrome — only the white vector glyph and a subtle press/hover
  opacity change.
*/
Item {
    id: button

    property url iconSource: ""
    property int iconSize: 26

    signal clicked()

    width: 56
    height: 56
    opacity: pointer.pressed ? 0.55
             : (pointer.containsMouse ? 0.85 : 1.0)

    Behavior on opacity { NumberAnimation { duration: 90 } }

    Image {
        anchors.centerIn: parent
        source: button.iconSource
        width: button.iconSize
        height: button.iconSize
        fillMode: Image.PreserveAspectFit
        sourceSize.width: 64
        sourceSize.height: 64
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }
}
