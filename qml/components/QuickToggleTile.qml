import QtQuick
import ".."

/*!
  Small square quick-toggle tile used in the start-screen right column.
  Inherits the Metro tile look (radius 0, accent colour, tilt on press).
*/
MetroTile {
    id: qtt

    property string icon: ""

    width: 88
    height: 88

    Column {
        anchors.centerIn: parent
        spacing: 4

        Text {
            text: qtt.icon
            font.pixelSize: 24
            color: "#FFFFFF"
        }

        Text {
            text: qtt.label
            color: "#FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 11
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            width: 80
        }
    }
}
