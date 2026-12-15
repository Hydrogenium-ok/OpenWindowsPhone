import QtQuick
import ".."

/*!
  Metro page title. Centered, thin, wraps to two lines.
*/
Text {
    id: header

    property int titleSize: 30

    color: "#FFFFFF"
    font.family: Theme.fontFamilyLight
    font.pixelSize: titleSize
    font.weight: Font.Light
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignTop
    wrapMode: Text.WordWrap
    maximumLineCount: 2
    elide: Text.ElideRight
}
