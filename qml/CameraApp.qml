pragma ComponentBehavior: Bound
import QtQuick
import QtMultimedia

/*!
  Lumia / Windows Phone 8.1 style camera.

  When a physical video input is available the Camera + CaptureSession stack
  shows a live VideoOutput and writes real JPEG files through ImageCapture.
  On desktops or virtual machines without a camera the same UI switches to an
  interactive viewfinder simulator that saves a grabbed frame instead.
*/
Rectangle {
    id: root
    color: "#000000"

    //! Tells DesktopPlaceholder.qml to switch over to the Photos hub.
    signal openPhotos()

    //! Native V4L2 probe (/dev/video0..3 via VIDIOC_QUERYCAP).
    readonly property bool hardwareCamera: App.hasSystemLauncher()
                                           ? systemLauncher.hasHardwareCamera
                                           : mediaDevices.videoInputs.length > 0
    //! A real V4L2 capture device switches the whole stack to the live stream.
    property bool hasCamera: hardwareCamera
    property string lastPhotoUrl: ""
    property string notice: ""
    property string simClock: Qt.formatTime(new Date(), "hh:mm:ss")

    readonly property bool cameraReady: hasCamera

    function toUrl(path) {
        var text = String(path || "")
        if (text.length === 0)
            return ""
        if (text.indexOf("file:") === 0)
            return text
        return "file://" + text
    }

    function newPhotoPath() {
        if (!App.hasSystemLauncher())
            return ""
        return String(systemLauncher.getNewPhotoPath() || "")
    }

    function takePhoto() {
        flashAnimation.restart()

        if (hasCamera) {
            if (imageCapture.readyForCapture)
                imageCapture.captureToFile(newPhotoPath())
            return
        }

        var path = newPhotoPath()
        if (path.length === 0) {
            root.notice = App.tr("cameraError")
            noticeTimer.restart()
            return
        }

        // The simulator saves exactly what the viewfinder is showing, so the
        // demo Camera Roll receives a real JPEG without any camera hardware.
        simView.grabToImage(function(result) {
            if (result.saveToFile(path)) {
                root.lastPhotoUrl = root.toUrl(path)
                root.notice = App.tr("cameraSaved")
            } else {
                root.notice = App.tr("cameraError")
            }
            noticeTimer.restart()
        })
    }

    function focusAt(px, py) {
        focusBox.x = Math.max(0, Math.min(simView.width - focusBox.width,
                                         px - focusBox.width / 2))
        focusBox.y = Math.max(0, Math.min(simView.height - focusBox.height,
                                         py - focusBox.height / 2))
        focusBox.opacity = 1
        focusPulse.restart()
        focusTimer.restart()
    }

    MediaDevices {
        id: mediaDevices
    }

    CaptureSession {
        id: captureSession
        videoOutput: liveView

        camera: Camera {
            id: camera
            active: root.hasCamera && root.visible
            cameraDevice: mediaDevices.defaultVideoInput
        }

        imageCapture: ImageCapture {
            id: imageCapture

            onImageSaved: function(requestId, path) {
                root.lastPhotoUrl = root.toUrl(path)
                root.notice = App.tr("cameraSaved")
                noticeTimer.restart()
            }

            onErrorOccurred: function(requestId, error, errorString) {
                root.notice = App.tr("cameraError") + ": " + errorString
                noticeTimer.restart()
            }
        }
    }

    // ------------------------------------------------------- live viewfinder
    VideoOutput {
        id: liveView
        anchors.fill: parent
        visible: root.hasCamera
        fillMode: VideoOutput.PreserveAspectCrop
    }

    // ------------------------------------------------ simulated viewfinder
    Item {
        id: simView
        anchors.fill: parent
        visible: !root.hasCamera

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#07131F" }
                GradientStop { position: 0.45; color: "#0D2740" }
                GradientStop { position: 0.72; color: "#123B52" }
                GradientStop { position: 1.0; color: "#05080D" }
            }
        }

        // Soft bokeh circles give the simulated scene some depth.
        Rectangle {
            x: -simView.width * 0.18
            y: simView.height * 0.12
            width: simView.width * 0.62
            height: width
            radius: width / 2
            color: "#1E39D5C8"
        }

        Rectangle {
            x: simView.width * 0.52
            y: simView.height * 0.46
            width: simView.width * 0.55
            height: width
            radius: width / 2
            color: "#1A5B8CFF"
        }

        Rectangle {
            x: simView.width * 0.22
            y: simView.height * 0.64
            width: simView.width * 0.26
            height: width
            radius: width / 2
            color: "#24FF9E3D"
        }

        // Rule-of-thirds grid.
        Repeater {
            model: 2

            delegate: Rectangle {
                required property int index
                x: simView.width * (index + 1) / 3
                y: 0
                width: 1
                height: simView.height
                color: "#30FFFFFF"
            }
        }

        Repeater {
            model: 2

            delegate: Rectangle {
                required property int index
                x: 0
                y: simView.height * (index + 1) / 3
                width: simView.width
                height: 1
                color: "#30FFFFFF"
            }
        }

        // Viewfinder corner brackets.
        Repeater {
            model: 4

            delegate: Item {
                required property int index
                width: 34
                height: 34
                x: index % 2 === 0 ? 22 : simView.width - width - 22
                y: index < 2 ? 22 : simView.height - height - 22

                Rectangle {
                    width: 34
                    height: 2
                    color: "#88FFFFFF"
                    anchors.top: parent.top
                }
                Rectangle {
                    width: 2
                    height: 34
                    color: "#88FFFFFF"
                    anchors.left: parent.left
                }
            }
        }

        Text {
            anchors.top: parent.top
            anchors.topMargin: 26
            anchors.horizontalCenter: parent.horizontalCenter
            text: App.tr("cameraSimulated")
            color: "#AAFFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: Font.Bold
            font.letterSpacing: 1.6
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 152
            text: App.tr("cameraSimulatedHint")
            color: "#77FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 12
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: 24
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 152
            text: root.simClock
            color: "#77FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 12
        }

        // Tap-to-focus frame.
        Rectangle {
            id: focusBox
            width: 86
            height: 86
            color: "transparent"
            border.width: 2
            border.color: Theme.accentColor
            opacity: 0
            scale: 1

            Behavior on opacity { NumberAnimation { duration: 150 } }

            Rectangle {
                anchors.centerIn: parent
                width: 6
                height: 6
                radius: 3
                color: Theme.accentColor
            }

            SequentialAnimation {
                id: focusPulse
                NumberAnimation {
                    target: focusBox
                    property: "scale"
                    from: 0.78
                    to: 1.0
                    duration: 180
                    easing.type: Easing.OutBack
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: function(mouse) { root.focusAt(mouse.x, mouse.y) }
        }

        Timer {
            id: focusTimer
            interval: 1400
            onTriggered: focusBox.opacity = 0
        }
    }

    // Honest hardware status rendered over the simulated viewfinder.
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 48
        width: v4l2Label.implicitWidth + 24
        height: 26
        radius: 13
        visible: !root.hardwareCamera
        color: "#66000000"
        border.width: 1
        border.color: "#55FF6B6B"

        Text {
            id: v4l2Label
            anchors.centerIn: parent
            text: "V4L2: no camera device"
            color: "#FFB3B3"
            font.family: Theme.fontFamily
            font.pixelSize: 11
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.visible && !root.hasCamera
        onTriggered: root.simClock = Qt.formatTime(new Date(), "hh:mm:ss")
    }

    // ----------------------------------------------------------------- top UI
    Text {
        anchors.top: parent.top
        anchors.topMargin: 14
        anchors.left: parent.left
        anchors.leftMargin: 20
        text: App.tr("cameraTitle")
        color: "#D9FFFFFF"
        style: Text.Outline
        styleColor: "#66000000"
        font.family: Theme.fontFamily
        font.pixelSize: 13
        font.weight: Font.Bold
        font.letterSpacing: 1.4
    }

    Rectangle {
        anchors.top: parent.top
        anchors.topMargin: 14
        anchors.right: parent.right
        anchors.rightMargin: 20
        width: 82
        height: 24
        radius: 12
        color: "#55000000"
        border.width: 1
        border.color: "#33FFFFFF"

        Row {
            anchors.centerIn: parent
            spacing: 6

            Rectangle {
                width: 6
                height: 6
                radius: 3
                color: root.hasCamera ? "#4CD964" : Theme.accentColor
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.hasCamera ? "LIVE" : "SIM"
                color: "#CCFFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.weight: Font.Bold
            }
        }
    }

    // ------------------------------------------------------------ bottom UI
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 136
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#00000000" }
            GradientStop { position: 1.0; color: "#CC000000" }
        }
    }

    // Last captured photo indicator.
    Rectangle {
        id: lastPhoto
        anchors.left: parent.left
        anchors.leftMargin: 22
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        width: 54
        height: 54
        radius: 6
        color: "#33000000"
        border.width: 2
        border.color: "#88FFFFFF"
        clip: true

        Image {
            anchors.fill: parent
            source: root.lastPhotoUrl
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: root.lastPhotoUrl.length > 0
        }

        MetroIcon {
            anchors.centerIn: parent
            visible: root.lastPhotoUrl.length === 0
            name: "photos"
            color: "#AAFFFFFF"
            size: 22
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openPhotos()
        }
    }

    Text {
        anchors.left: lastPhoto.right
        anchors.leftMargin: 10
        anchors.verticalCenter: lastPhoto.verticalCenter
        text: App.tr("cameraLastPhoto")
        color: "#77FFFFFF"
        font.family: Theme.fontFamily
        font.pixelSize: 10
    }

    // WP8.1 shutter ring.
    Item {
        id: shutter
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 18
        width: 84
        height: 84

        Rectangle {
            anchors.centerIn: parent
            width: 78
            height: 78
            radius: 39
            color: "#00000000"
            border.width: 3
            border.color: "#F2FFFFFF"

            Rectangle {
                anchors.centerIn: parent
                width: 62
                height: 62
                radius: 31
                color: shutterArea.pressed ? "#CCFFFFFF" : "#FFFFFFFF"

                Behavior on color { ColorAnimation { duration: 70 } }
            }
        }

        MouseArea {
            id: shutterArea
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.takePhoto()
        }
    }

    // Gallery shortcut.
    Item {
        anchors.right: parent.right
        anchors.rightMargin: 22
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        width: 62
        height: 62

        Rectangle {
            anchors.centerIn: parent
            width: 54
            height: 54
            radius: 27
            color: "#33000000"
            border.width: 1
            border.color: "#66FFFFFF"

            MetroIcon {
                anchors.centerIn: parent
                name: "grid"
                color: "#FFFFFFFF"
                size: 24
            }
        }

        Text {
            anchors.top: parent.bottom
            anchors.topMargin: 2
            anchors.horizontalCenter: parent.horizontalCenter
            text: App.tr("cameraOpenGallery")
            color: "#99FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 10
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openPhotos()
        }
    }

    // Confirmation / error toast.
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 156
        width: root.notice.length > 0 ? noticeText.implicitWidth + 30 : 0
        height: 34
        radius: 17
        color: "#CC000000"
        border.width: 1
        border.color: "#44FFFFFF"
        visible: opacity > 0
        opacity: root.notice.length > 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }

        Text {
            id: noticeText
            anchors.centerIn: parent
            text: root.notice
            color: "#FFFFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 12
        }
    }

    Timer {
        id: noticeTimer
        interval: 2200
        onTriggered: root.notice = ""
    }

    // Screen flash, also used as the shutter acknowledgement.
    Rectangle {
        id: flash
        anchors.fill: parent
        z: 200
        color: "#FFFFFF"
        opacity: 0

        SequentialAnimation {
            id: flashAnimation
            NumberAnimation {
                target: flash
                property: "opacity"
                to: 0.92
                duration: 60
            }
            NumberAnimation {
                target: flash
                property: "opacity"
                to: 0
                duration: 260
                easing.type: Easing.OutCubic
            }
        }
    }
}
