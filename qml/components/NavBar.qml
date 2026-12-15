import QtQuick
import ".."

/*!
  Bottom navigation row: "<-" on the left, "->" (or any glyph) on the right.
*/
Item {
    id: bar

    property bool canBack: true
    property bool canForward: true
    property string forwardText: "->"
    property string forwardIcon: ""
    property int forwardSize: 16
    property bool forwardEnabled: true
    // Visually dims the forward button while keeping it clickable, so a
    // blocked attempt can still surface a validation hint.
    property bool forwardDimmed: false

    signal back()
    signal forward()

    height: 76

    MetroButton {
        visible: bar.canBack
        enabled: bar.canBack
        text: "<-"
        width: 104
        height: 56
        anchors.left: parent.left
        anchors.leftMargin: 16
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8
        onClicked: bar.back()
    }

    MetroButton {
        objectName: bar.forwardIcon.length > 0 ? "forwardButton" : ""
        visible: bar.canForward
        enabled: bar.forwardEnabled
        opacity: (bar.forwardEnabled && !bar.forwardDimmed) ? 1 : 0.45
        text: bar.forwardIcon.length > 0 ? "" : bar.forwardText
        fontSize: bar.forwardSize
        width: 104
        height: 56
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8
        onClicked: bar.forward()

        MetroIcon {
            anchors.centerIn: parent
            visible: bar.forwardIcon.length > 0
            name: bar.forwardIcon
            color: "#FFFFFF"
            size: bar.forwardSize
        }
    }
}
