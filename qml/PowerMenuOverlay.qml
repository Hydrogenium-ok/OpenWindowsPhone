pragma ComponentBehavior: Bound
import QtQuick

/*!
  Windows Phone 8.1 style power curtain.

  The shade slides down from the top of the screen. Drag it past 65% of the
  screen height to power the machine off, or use the explicit Reboot and
  Cancel buttons at the bottom.
*/
Item {
    id: overlay

    property bool open: false
    property bool shuttingDown: false
    property string statusMessage: ""

    z: 200
    anchors.fill: parent
    visible: open || panel.y > -panel.height + 1

    signal closeRequested()

    Connections {
        target: App.hasSystemLauncher() ? systemLauncher : null

        function onSystemMessage(message) {
            overlay.statusMessage = String(message)
            statusTimer.restart()
        }
    }

    Timer {
        id: statusTimer
        interval: 5000
        repeat: false
        onTriggered: overlay.statusMessage = ""
    }

    function requestPowerOff() {
        if (overlay.shuttingDown)
            return
        overlay.shuttingDown = true
        if (App.hasSystemLauncher())
            systemLauncher.powerOff()
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"

        MouseArea {
            anchors.fill: parent
        }
    }

    Rectangle {
        id: panel
        width: parent.width
        height: parent.height
        color: "#000000"
        y: (overlay.open ? 0 : -height) + dragOffset
        property real dragOffset: 0

        Behavior on y {
            enabled: !panelDrag.active
            NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
        }

        // Top accent edge, like the WP8.1 curtain handle.
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 28
            color: Theme.accentColor

            Rectangle {
                width: 46
                height: 3
                radius: 1.5
                color: "#FFFFFF"
                anchors.centerIn: parent
            }
        }

        Column {
            anchors.centerIn: parent
            width: Math.min(parent.width - 64, 420)
            spacing: 20

            // Downward chevron hint.
            Item {
                width: 54
                height: 46
                anchors.horizontalCenter: parent.horizontalCenter

                Rectangle {
                    width: 26
                    height: 26
                    color: "transparent"
                    border.width: 3
                    border.color: "#FFFFFF"
                    rotation: 45
                    anchors.centerIn: parent
                    y: parent.height / 2 - 18
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: overlay.shuttingDown
                      ? App.tr("goodbye", App.languageCode)
                      : App.tr("slideDownToPowerOff", App.languageCode)
                color: "#FFFFFF"
                font.family: Theme.fontFamilyLight
                font.pixelSize: 24
                font.weight: Font.Light
                wrapMode: Text.WordWrap
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                visible: !overlay.shuttingDown
                text: "\u23FB"
                color: "#66FFFFFF"
                font.pixelSize: 42
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                visible: overlay.statusMessage.length > 0
                text: overlay.statusMessage
                color: "#B3FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 14
                wrapMode: Text.WordWrap
            }
        }

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 56
            width: Math.min(parent.width - 48, 380)
            spacing: 12

            Rectangle {
                width: parent.width
                height: 58
                color: rebootArea.pressed
                       ? Qt.darker(Theme.accentColor, 1.2) : Theme.accentColor
                visible: !overlay.shuttingDown

                Text {
                    anchors.centerIn: parent
                    text: App.tr("reboot", App.languageCode)
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 17
                    font.weight: Font.Bold
                }

                MouseArea {
                    id: rebootArea
                    anchors.fill: parent
                    onClicked: {
                        if (App.hasSystemLauncher())
                            systemLauncher.rebootSystem()
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 58
                color: cancelArea.pressed ? "#33FFFFFF" : "#111111"
                border.width: 2
                border.color: "#FFFFFF"
                visible: !overlay.shuttingDown

                Text {
                    anchors.centerIn: parent
                    text: App.tr("cancel", App.languageCode)
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 17
                    font.weight: Font.Bold
                }

                MouseArea {
                    id: cancelArea
                    anchors.fill: parent
                    onClicked: {
                        panel.dragOffset = 0
                        overlay.closeRequested()
                    }
                }
            }
        }

        DragHandler {
            id: panelDrag
            yAxis.enabled: true
            xAxis.enabled: false

            onTranslationChanged: {
                if (active)
                    panel.dragOffset = Math.max(0, translation.y)
            }

            onActiveChanged: {
                if (active)
                    return
                if (panel.dragOffset > overlay.height * 0.65) {
                    overlay.requestPowerOff()
                } else {
                    panel.dragOffset = 0
                }
            }
        }
    }
}
