import QtQuick
import ".."

/*!
  Base Metro tile: radius 0, bright accent colour (85 % opacity) over the
  dark wallpaper, Windows-Phone-style 3D tilt on press, a centred white SVG
  icon and a small white label in the bottom-left corner.
*/
Rectangle {
    id: tile

    property string label: ""
    property url iconSource: ""
    //! Vector glyph drawn whenever the SVG icon is missing or fails to load.
    property string fallbackIcon: ""
    property int fallbackIconSize: 36
    property bool showLabel: false
    property int iconSize: 34
    property color swatch: Theme.accentColor
    property bool active: false
    property bool selected: false
    property bool tiltEnabled: true

    //! Shared wallpaper window (see TileWindow.qml).
    property bool backgroundWindow: false
    property Item backgroundSource: null
    //! Full-screen item the wallpaper is aligned against (the Start screen).
    property Item backgroundRoot: null
    property real backgroundScroll: 0
    //! Height of the scrollable tile grid, so the wallpaper window can cover
    //! the lowest tiles instead of running out of image.
    property real backgroundContentHeight: 0
    property real fillOpacity: 0.85

    property real tiltX: 0
    property real tiltY: 0

    signal clicked()

    radius: 0
    color: "transparent"
    border.width: selected ? 2 : 0
    border.color: "#FFFFFF"
    clip: true

    // The single shared wallpaper is visible through the tile window first;
    // the translucent accent fill is painted on top of it.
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
        color: Qt.rgba(tile.swatch.r, tile.swatch.g, tile.swatch.b,
                       tile.fillOpacity)
    }

    transform: [
        Rotation {
            angle: tile.tiltX
            axis: Qt.vector3d(1, 0, 0)
            origin.x: tile.width / 2
            origin.y: tile.height / 2
        },
        Rotation {
            angle: tile.tiltY
            axis: Qt.vector3d(0, 1, 0)
            origin.x: tile.width / 2
            origin.y: tile.height / 2
        }
    ]

    Behavior on tiltX { NumberAnimation { duration: 110 } }
    Behavior on tiltY { NumberAnimation { duration: 110 } }

    // hover / press sheen above the tile fill, below the content
    Rectangle {
        anchors.fill: parent
        color: "#FFFFFF"
        opacity: touch.pressed ? 0.10
                 : (touch.containsMouse ? 0.06 : 0.0)
        Behavior on opacity { NumberAnimation { duration: 90 } }
    }

    Image {
        id: iconImage
        source: tile.iconSource
        width: tile.iconSize
        height: tile.iconSize
        anchors.centerIn: parent
        fillMode: Image.PreserveAspectFit
        sourceSize.width: 64
        sourceSize.height: 64
        visible: tile.iconSource.toString().length > 0
                 && status === Image.Ready
    }

    // Guaranteed fallback: a white Metro vector glyph is shown over the tile
    // whenever the SVG above is absent, missing on disk or cannot be decoded
    // (e.g. a bare Qt install without qt6-svg / qt6-imageformats).
    MetroIcon {
        anchors.centerIn: parent
        visible: tile.fallbackIcon.length > 0
                 && iconImage.status !== Image.Ready
        name: tile.fallbackIcon
        color: "#FFFFFF"
        size: tile.fallbackIconSize
    }

    Text {
        visible: tile.showLabel && tile.label.length > 0
        text: tile.label
        color: "#FFFFFF"
        font.family: Theme.fontFamily
        font.pixelSize: tile.width < 120 ? 10 : 12
        elide: Text.ElideRight
        wrapMode: Text.NoWrap
        anchors.left: parent.left
        anchors.leftMargin: 6
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 5
        width: parent.width - 12
    }

    MouseArea {
        id: touch
        anchors.fill: parent
        z: 10
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: {
            if (tile.tiltEnabled) {
                tile.tiltX = 8
                tile.tiltY = -8
            }
        }
        onReleased: {
            tile.tiltX = 0
            tile.tiltY = 0
        }
        onClicked: tile.clicked()
        onCanceled: {
            tile.tiltX = 0
            tile.tiltY = 0
        }
    }
}
