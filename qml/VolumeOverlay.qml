import QtQuick

/*!
  Adaptive Metro-style volume overlay.

  Portrait: a compact vertical strip pinned to the right edge.
  Landscape: a wide panel pinned to the top edge, mirroring the Windows
  volume flyout. Everything is flat (no radii, no blur) and the panel hides
  itself 2.5 s after the last change.
*/
Item {
    id: overlay
    z: 190

    property int volumeLevel: 50
    property bool muted: false
    property bool panelVisible: false
    readonly property bool isLandscape: width > height

    opacity: panelVisible ? 1 : 0
    visible: opacity > 0.001

    Behavior on opacity {
        NumberAnimation {
            duration: 160
            easing.type: Easing.OutQuad
        }
    }

    Timer {
        id: autoHide
        interval: 2500
        repeat: false
        running: overlay.panelVisible
        onTriggered: overlay.hidePanel()
    }

    function showPanel() {
        overlay.panelVisible = true
        autoHide.restart()
    }

    function hidePanel() {
        overlay.panelVisible = false
    }

    function pushVolume() {
        const level = Math.max(0, Math.min(100, Math.round(overlay.volumeLevel)))
        if (App.hasSystemLauncher()) {
            systemLauncher.setVolumeLevel(level)
            systemLauncher.setVolumeMuted(overlay.muted)
        }
        App.playerVolume = overlay.muted ? 0 : level / 100
    }

    function setLevel(value) {
        const level = Math.max(0, Math.min(100, Math.round(value)))
        if (level !== overlay.volumeLevel)
            overlay.volumeLevel = level
        if (level > 0 && overlay.muted)
            overlay.muted = false
        overlay.pushVolume()
        overlay.showPanel()
    }

    function adjustVolume(delta) {
        overlay.setLevel(overlay.volumeLevel + delta)
    }

    function toggleMute() {
        overlay.muted = !overlay.muted
        overlay.pushVolume()
        overlay.showPanel()
    }

    function levelFromRatio(ratio) {
        return Math.round(Math.max(0, Math.min(1, ratio)) * 100)
    }

    function paintSpeaker(ctx) {
        ctx.reset()
        ctx.fillStyle = "#FFFFFF"
        ctx.beginPath()
        ctx.moveTo(4, 10)
        ctx.lineTo(9, 10)
        ctx.lineTo(16, 4)
        ctx.lineTo(16, 24)
        ctx.lineTo(9, 18)
        ctx.lineTo(4, 18)
        ctx.closePath()
        ctx.fill()

        ctx.strokeStyle = "#FFFFFF"
        ctx.lineWidth = 2
        if (overlay.muted) {
            ctx.beginPath()
            ctx.moveTo(20, 10)
            ctx.lineTo(26, 20)
            ctx.moveTo(26, 10)
            ctx.lineTo(20, 20)
            ctx.stroke()
        } else {
            ctx.beginPath()
            ctx.arc(17, 14, 5, -0.9, 0.9)
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(17, 14, 9, -0.9, 0.9)
            ctx.stroke()
        }
    }

    Connections {
        target: typeof systemLauncher !== "undefined" ? systemLauncher : null

        function onVolumeLevelChanged() {
            if (systemLauncher.volumeLevel !== overlay.volumeLevel)
                overlay.volumeLevel = systemLauncher.volumeLevel
        }

        function onVolumeMutedChanged() {
            overlay.muted = systemLauncher.volumeMuted
        }
    }

    Component.onCompleted: {
        if (App.hasSystemLauncher()) {
            overlay.volumeLevel = systemLauncher.volumeLevel
            overlay.muted = systemLauncher.volumeMuted
            overlay.pushVolume()
        }
    }

    // ------------------------------------------------------ portrait panel
    Rectangle {
        id: portraitPanel
        visible: !overlay.isLandscape
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        width: 56
        height: 240
        radius: 0
        color: "#E61F1F1F"

        MouseArea {
            anchors.fill: parent
        }

        Text {
            id: portraitValue
            anchors.top: parent.top
            anchors.topMargin: 8
            anchors.horizontalCenter: parent.horizontalCenter
            text: overlay.muted ? "0" : String(overlay.volumeLevel)
            color: "#FFFFFF"
            font.family: Theme.fontFamilyLight
            font.pixelSize: 20
        }

        Item {
            id: portraitMuteButton
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 4
            anchors.horizontalCenter: parent.horizontalCenter
            width: 44
            height: 44

            Rectangle {
                anchors.fill: parent
                color: portraitMuteArea.pressed ? "#22FFFFFF" : "transparent"
            }

            Canvas {
                anchors.centerIn: parent
                width: 30
                height: 30
                property bool muted: overlay.muted
                onMutedChanged: requestPaint()
                Component.onCompleted: requestPaint()
                onPaint: overlay.paintSpeaker(getContext("2d"))
            }

            MouseArea {
                id: portraitMuteArea
                anchors.fill: parent
                onClicked: overlay.toggleMute()
            }
        }

        Item {
            id: portraitSliderArea
            anchors.top: portraitValue.bottom
            anchors.topMargin: 8
            anchors.bottom: portraitMuteButton.top
            anchors.bottomMargin: 8
            anchors.left: parent.left
            anchors.right: parent.right

            Rectangle {
                id: portraitTrack
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                width: 8
                height: Math.max(60, Math.min(portraitSliderArea.height - 8, 128))
                color: "#33FFFFFF"

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: parent.height * overlay.volumeLevel / 100
                    color: Theme.accentColor
                }

                Rectangle {
                    id: portraitHandle
                    x: (parent.width - width) / 2
                    y: Math.max(0, Math.min(parent.height - height,
                          parent.height * (1 - overlay.volumeLevel / 100) - height / 2))
                    width: 22
                    height: 10
                    color: overlay.muted ? "#88FFFFFF" : Theme.accentColor
                }

                MouseArea {
                    anchors.fill: parent
                    anchors.leftMargin: -12
                    anchors.rightMargin: -12
                    anchors.topMargin: -8
                    anchors.bottomMargin: -8

                    onPressed: function(mouse) {
                        overlay.setLevel(overlay.levelFromRatio(
                            1 - (mouse.y + anchors.topMargin) / portraitTrack.height))
                    }
                    onPositionChanged: function(mouse) {
                        if (pressed)
                            overlay.setLevel(overlay.levelFromRatio(
                                1 - (mouse.y + anchors.topMargin) / portraitTrack.height))
                    }
                }
            }
        }
    }

    // ----------------------------------------------------- landscape panel
    Rectangle {
        id: landscapePanel
        visible: overlay.isLandscape
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - 32, 360)
        height: 84
        radius: 0
        color: "#E61F1F1F"

        MouseArea {
            anchors.fill: parent
        }

        Text {
            id: landscapeDeviceLabel
            anchors.top: parent.top
            anchors.topMargin: 7
            anchors.horizontalCenter: parent.horizontalCenter
            text: App.languageCode === "ru" ? "Динамики" : "Speakers (OWP Audio)"
            color: "#B3FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 12
        }

        Item {
            id: landscapeRow
            anchors.top: landscapeDeviceLabel.bottom
            anchors.topMargin: 8
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.bottomMargin: 8

            Item {
                id: landscapeMuteButton
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                height: 40

                Rectangle {
                    anchors.fill: parent
                    color: landscapeMuteArea.pressed ? "#22FFFFFF" : "transparent"
                }

                Canvas {
                    anchors.centerIn: parent
                    width: 30
                    height: 30
                    property bool muted: overlay.muted
                    onMutedChanged: requestPaint()
                    Component.onCompleted: requestPaint()
                    onPaint: overlay.paintSpeaker(getContext("2d"))
                }

                MouseArea {
                    id: landscapeMuteArea
                    anchors.fill: parent
                    onClicked: overlay.toggleMute()
                }
            }

            Text {
                id: landscapeValue
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 58
                horizontalAlignment: Text.AlignRight
                text: overlay.muted ? "0" : String(overlay.volumeLevel)
                color: "#FFFFFF"
                font.family: Theme.fontFamilyLight
                font.pixelSize: 28
            }

            Item {
                id: landscapeSliderArea
                anchors.left: landscapeMuteButton.right
                anchors.leftMargin: 12
                anchors.right: landscapeValue.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                height: 28

                Rectangle {
                    id: landscapeTrack
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 6
                    color: "#33FFFFFF"

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: parent.width * overlay.volumeLevel / 100
                        color: Theme.accentColor
                    }

                    Rectangle {
                        id: landscapeHandle
                        y: (parent.height - height) / 2
                        x: Math.max(0, Math.min(parent.width - width,
                              parent.width * overlay.volumeLevel / 100 - width / 2))
                        width: 10
                        height: 22
                        color: overlay.muted ? "#88FFFFFF" : Theme.accentColor
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.topMargin: -11
                        anchors.bottomMargin: -11
                        anchors.leftMargin: -6
                        anchors.rightMargin: -6

                        onPressed: function(mouse) {
                            overlay.setLevel(overlay.levelFromRatio(
                                (mouse.x + anchors.leftMargin) / landscapeTrack.width))
                        }
                        onPositionChanged: function(mouse) {
                            if (pressed)
                                overlay.setLevel(overlay.levelFromRatio(
                                    (mouse.x + anchors.leftMargin) / landscapeTrack.width))
                        }
                    }
                }
            }
        }
    }
}
