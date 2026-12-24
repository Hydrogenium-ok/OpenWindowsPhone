import QtQuick
import ".."

Rectangle {
    id: tile

    property string label: ""
    property url iconSource: ""
    property string fallbackIcon: ""
    property int fallbackIconSize: 36
    property bool showLabel: false
    property int iconSize: 34
    property color swatch: Theme.accentColor
    property bool active: false
    property bool selected: false
    property bool tiltEnabled: true

    property bool liveEnabled: false
    property string liveHeadline: ""
    property string liveSubline: ""
    property url liveImage: ""
    property int liveInterval: 6500
    property int liveCount: 0
    property string liveBadge: ""
    property real liveProgress: -1

    property bool showingBack: false
    property real flipAngle: 0

    property bool backgroundWindow: false
    property Item backgroundSource: null
    property Item backgroundRoot: null
    property real backgroundScroll: 0
    property real backgroundContentHeight: 0
    property real fillOpacity: 0.85

    property real tiltX: 0
    property real tiltY: 0

    signal clicked()

    readonly property bool canFlip: tile.liveEnabled && tile.width >= 110 && !tile.selected
                                    && (tile.liveHeadline.length > 0 || tile.liveSubline.length > 0 || tile.liveImage.toString().length > 0)

    onCanFlipChanged: {
        if (!canFlip) {
            flipOut.stop()
            flipIn.stop()
            showingBack = false
            flipAngle = 0
        }
    }

    radius: 0
    color: "transparent"
    border.width: selected ? 2 : 0
    border.color: "#FFFFFF"
    clip: true

    TileWindow {
        anchors.fill: parent
        z: -1
        visible: tile.backgroundWindow && tile.backgroundSource !== null
        sourceLayer: tile.backgroundWindow ? tile.backgroundSource : null
        backgroundRoot: tile.backgroundRoot
        backgroundContentHeight: tile.backgroundContentHeight
        scrollOffset: tile.backgroundScroll
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(tile.swatch.r, tile.swatch.g, tile.swatch.b, tile.fillOpacity)
    }

    transform: [
        Rotation { angle: tile.tiltX; axis: Qt.vector3d(1, 0, 0); origin.x: tile.width / 2; origin.y: tile.height / 2 },
        Rotation { angle: tile.tiltY; axis: Qt.vector3d(0, 1, 0); origin.x: tile.width / 2; origin.y: tile.height / 2 }
    ]

    Behavior on tiltX { NumberAnimation { duration: 110 } }
    Behavior on tiltY { NumberAnimation { duration: 110 } }

    Timer {
        interval: Math.max(3000, tile.liveInterval)
        running: tile.visible && tile.canFlip
        repeat: true
        onTriggered: if (!flipOut.running && !flipIn.running) flipOut.start()
    }

    NumberAnimation {
        id: flipOut
        target: tile; property: "flipAngle"
        from: 0; to: -90; duration: 240; easing.type: Easing.InQuad
        onStopped: {
            if (!tile.canFlip) { tile.showingBack = false; tile.flipAngle = 0; return }
            tile.showingBack = !tile.showingBack
            tile.flipAngle = 90
            flipIn.start()
        }
    }

    NumberAnimation {
        id: flipIn
        target: tile; property: "flipAngle"
        from: 90; to: 0; duration: 360; easing.type: Easing.OutBack; easing.overshoot: 1.15
    }

    Item {
        anchors.fill: parent
        transform: Rotation {
            origin.x: tile.width / 2; origin.y: tile.height / 2
            axis: Qt.vector3d(1, 0, 0); angle: tile.flipAngle
        }

        Item {
            anchors.fill: parent
            visible: !tile.showingBack

            Image {
                id: iconImage
                source: tile.iconSource; width: tile.iconSize; height: tile.iconSize
                anchors.centerIn: parent; fillMode: Image.PreserveAspectFit
                sourceSize.width: 64; sourceSize.height: 64
                visible: tile.iconSource.toString().length > 0 && status === Image.Ready
            }

            MetroIcon {
                anchors.centerIn: parent
                visible: tile.fallbackIcon.length > 0 && iconImage.status !== Image.Ready
                name: tile.fallbackIcon; color: "#FFFFFF"; size: tile.fallbackIconSize
            }

            Text {
                visible: tile.showLabel && tile.label.length > 0
                text: tile.label; color: "#FFFFFF"; font.family: Theme.fontFamily
                font.pixelSize: tile.width < 120 ? 10 : 12
                elide: Text.ElideRight; wrapMode: Text.NoWrap
                anchors.left: parent.left; anchors.leftMargin: 8
                anchors.bottom: parent.bottom; anchors.bottomMargin: 6
                width: parent.width - (tile.liveCount > 0 || tile.liveBadge.length > 0 ? 44 : 16)
            }

            // Bottom-right WP10M counter or media badge (works on 1x1 tiles too)
            Text {
                visible: tile.liveCount > 0 || tile.liveBadge.length > 0
                text: tile.liveCount > 0 ? String(tile.liveCount) : tile.liveBadge
                color: "#FFFFFF"
                font.family: Theme.fontFamilyLight
                font.weight: Font.Light
                font.pixelSize: tile.width < 120 ? 15 : 18
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4
            }

            // Thin 2px progress bar along the bottom edge for active media tiles
            Rectangle {
                visible: tile.liveProgress >= 0 && tile.liveProgress <= 1
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                height: 2
                width: parent.width * Math.max(0, Math.min(1, tile.liveProgress))
                color: "#CCFFFFFF"
            }
        }

        Item {
            anchors.fill: parent
            visible: tile.showingBack

            Image {
                id: backPhoto
                anchors.fill: parent; source: tile.liveImage
                fillMode: Image.PreserveAspectCrop; asynchronous: true
                visible: tile.liveImage.toString().length > 0 && status === Image.Ready
            }

            Rectangle {
                anchors.fill: parent; visible: backPhoto.visible
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#11000000" }
                    GradientStop { position: 1.0; color: "#B3000000" }
                }
            }

            Column {
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top; anchors.margins: 10; spacing: 3
                visible: tile.liveHeadline.length > 0 || tile.liveSubline.length > 0

                Text {
                    width: parent.width; visible: tile.liveHeadline.length > 0
                    text: tile.liveHeadline; color: "#FFFFFF"
                    font.family: Theme.fontFamilyLight; font.weight: Font.Light
                    font.pixelSize: tile.width >= 220 ? 28 : 22; elide: Text.ElideRight
                }

                Text {
                    width: parent.width; visible: tile.liveSubline.length > 0
                    text: tile.liveSubline; color: "#E6FFFFFF"; font.family: Theme.fontFamily
                    font.pixelSize: 12; maximumLineCount: 2; wrapMode: Text.WordWrap; elide: Text.ElideRight
                }
            }

            Text {
                visible: tile.showLabel && tile.label.length > 0
                text: tile.label; color: "#CCFFFFFF"; font.family: Theme.fontFamily
                font.pixelSize: 11; elide: Text.ElideRight
                anchors.left: parent.left; anchors.leftMargin: 8
                anchors.bottom: parent.bottom; anchors.bottomMargin: 6
                width: parent.width - 16
            }
        }
    }

    Rectangle {
        anchors.fill: parent; color: "#FFFFFF"
        opacity: touch.pressed ? 0.10 : (touch.containsMouse ? 0.06 : 0.0)
        Behavior on opacity { NumberAnimation { duration: 90 } }
    }

    MouseArea {
        id: touch
        anchors.fill: parent; z: 10; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        onPressed: if (tile.tiltEnabled) { tile.tiltX = 8; tile.tiltY = -8 }
        onReleased: { tile.tiltX = 0; tile.tiltY = 0 }
        onClicked: tile.clicked()
        onCanceled: { tile.tiltX = 0; tile.tiltY = 0 }
    }
}
