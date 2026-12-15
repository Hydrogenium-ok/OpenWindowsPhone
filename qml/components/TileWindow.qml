import QtQuick

/*!
  A “window” into one shared wallpaper layer.

  Each tile draws its own copy of the full-screen wallpaper, sized exactly to
  the Start screen and offset by the tile's position (`mapToItem`). The tile's
  clip then reveals only the matching rectangle, so the picture stays
  continuous across 1×1, 2×2 and 4×2 tiles without cropped halves.

  The layer is decoration only (`enabled: false`) so it never steals clicks
  from the tile below it.
*/
Item {
    id: root

    //! Pure decoration: never intercept clicks meant for the tile.
    enabled: false

    property var sourceLayer: null
    //! The full-screen item the wallpaper is aligned against (StartScreen).
    property Item backgroundRoot: null
    //! Height of the scrollable tile grid. The wallpaper window must span it
    //! so the picture reaches the lowest tiles (Clock, Calculator, Maps).
    property real backgroundContentHeight: 0
    //! Forces the source rect to be recomputed while the tile grid scrolls.
    property real scrollOffset: 0

    readonly property real wallpaperHeight: root.startRoot !== null
            ? Math.max(root.startRoot.height, root.backgroundContentHeight) : 0

    readonly property Item startRoot: root.backgroundRoot !== null
            ? root.backgroundRoot
            : (root.sourceLayer !== null ? root.sourceLayer.parent : null)
    readonly property int wallpaperPreset:
        root.sourceLayer !== null && root.sourceLayer.preset !== undefined
        ? root.sourceLayer.preset : 0
    readonly property string wallpaperImage:
        root.sourceLayer !== null && root.sourceLayer.source !== undefined
        ? String(root.sourceLayer.source) : ""

    function updateWallpaperPosition() {
        presetWallpaper.updatePosition()
        photoWallpaper.updatePosition()
    }

    Item {
        anchors.fill: parent
        visible: root.sourceLayer !== null && root.startRoot !== null

        // Preset gradients are painted over the whole screen, then clipped by
        // the tile just like a real wallpaper photo.
        Wallpaper {
            id: presetWallpaper
            readonly property Item screenItem: root.startRoot

            width: screenItem !== null ? screenItem.width : 0
            height: root.wallpaperHeight
            preset: root.wallpaperPreset
            source: ""

            function updatePosition() {
                if (screenItem === null) {
                    x = 0
                    y = 0
                    return
                }
                const origin = root.mapToItem(screenItem, 0, 0)
                x = -origin.x
                y = -origin.y
            }

            Component.onCompleted: updatePosition()
        }

        // Custom wallpaper photos are always as large as the whole Start
        // screen (startRoot) and are shifted by the tile's real position via
        // mapToItem. The tile then clips one continuous window out of this
        // full-size image, so 1x1, 2x2 and 4x2 tiles never show solid halves.
        Image {
            id: photoWallpaper
            readonly property Item screenItem: root.startRoot

            width: screenItem !== null ? screenItem.width : 0
            height: root.wallpaperHeight
            source: root.wallpaperImage
            visible: source.toString().length > 0
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false

            function updatePosition() {
                if (screenItem === null) {
                    x = 0
                    y = 0
                    return
                }
                const origin = root.mapToItem(screenItem, 0, 0)
                x = -origin.x
                y = -origin.y
            }

            Component.onCompleted: updatePosition()
        }

        // Re-align the windows whenever the grid scrolls or the layout moves.
        Connections {
            target: root

            function onScrollOffsetChanged() { root.updateWallpaperPosition() }
            function onWidthChanged() { root.updateWallpaperPosition() }
            function onHeightChanged() { root.updateWallpaperPosition() }
            function onBackgroundRootChanged() { root.updateWallpaperPosition() }
        }

        Connections {
            target: root.startRoot

            function onWidthChanged() { root.updateWallpaperPosition() }
            function onHeightChanged() { root.updateWallpaperPosition() }
        }
    }
}
