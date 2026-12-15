import QtQuick

/*!
  Circular profile avatar with an outlined person glyph.
*/
Item {
    id: icon

    property real size: 140
    property color circleColor: "#FFFFFF"
    property color glyphColor: "#000000"

    width: size
    height: size

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: icon.circleColor
    }

    Item {
        id: glyph
        width: icon.size * 0.52
        height: icon.size * 0.52
        anchors.centerIn: parent
        anchors.verticalCenterOffset: icon.size * 0.06
        clip: true

        // head
        Rectangle {
            id: head
            width: parent.width * 0.44
            height: width
            radius: width / 2
            color: "transparent"
            border.width: Math.max(3, icon.size * 0.035)
            border.color: icon.glyphColor
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: parent.height * 0.03
        }

        // shoulders (a stadium shape clipped by the glyph box)
        Rectangle {
            width: parent.width * 0.88
            height: parent.height * 1.15
            radius: width / 2
            color: "transparent"
            border.width: Math.max(3, icon.size * 0.035)
            border.color: icon.glyphColor
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: head.bottom
            anchors.topMargin: parent.height * 0.07
        }
    }
}
