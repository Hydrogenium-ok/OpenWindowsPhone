pragma ComponentBehavior: Bound
import QtQuick
import "components"

MetroPage {
    id: screen

    //! Requests a launch; DesktopPlaceholder plays the 3D tile-flip splash
    //! and only then reveals the real application.
    signal launchRequested(var info)

    readonly property string formFactorMode: App.resolvedFormFactor(width, height, App.formFactor)

    onWidthChanged: App.deviceWidth = width
    onHeightChanged: App.deviceHeight = height
    Component.onCompleted: {
        App.deviceWidth = width
        App.deviceHeight = height
    }
    readonly property bool compactFlip: formFactorMode === "flip"
    readonly property bool tabletMode: formFactorMode === "tablet"
    readonly property int gridColumns: compactFlip ? 2 : (tabletMode ? 8 : (formFactorMode === "fold" ? 6 : 4))
    readonly property int gap: compactFlip ? 8 : 6
    readonly property int margin: compactFlip ? 10 : 12
    readonly property int small: 110
    readonly property int medium: small * 2 + gap          // 232
    readonly property int wide: small * 4 + gap * 3        // 464
    property int topPadding: 0
    readonly property int startY: 12 + topPadding
    readonly property bool backgroundEnabled: App.startBackgroundEnabled
    //! Full-screen surface every tile wallpaper window is aligned against.
    readonly property Item startRoot: screen
    readonly property color tileColor: Qt.rgba(Theme.accentColor.r,
                                               Theme.accentColor.g,
                                               Theme.accentColor.b,
                                               Theme.tileOpacity)

    //! Extra Start-screen chrome (the music widget) fades out together with
    //! the tiles during the Turnstile transition.
    property real chromeOpacity: 1

    Behavior on chromeOpacity {
        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
    }

    // --- grid editing -----------------------------------------------------
    property bool editMode: false
    property string selectedTileId: ""
    property string resizingId: ""
    //! True while the corner handle is held, so the page does not scroll.
    property bool isResizing: false
    property int resizeCols: 1
    property int resizeRows: 1
    property real resizeStartW: 0
    property real resizeStartH: 0
    property real resizeStartMouseX: 0
    property real resizeStartMouseY: 0

    // Width of one grid column. The count adapts to the active form factor
    // (2 for flip, 4 for phone, 6 for fold, 8 for tablet) while the row
    // height keeps the classic WP8.1 tile rhythm.
    readonly property real unitWidth: {
        const columns = Math.max(1, gridColumns)
        return Math.max(20, (tileFlow.width - gap * (columns - 1)) / columns)
    }

    readonly property var builtinTiles: [
        { "id": "phone",      "icon": "../assets/icons/phone.svg",      "iconSize": 46 },
        { "id": "settings",   "icon": "../assets/icons/settings.svg",   "iconSize": 30 },
        { "id": "browser",    "icon": "../assets/icons/browser.svg",    "iconSize": 56 },
        { "id": "store",      "icon": "../assets/icons/store.svg",      "iconSize": 42 },
        { "id": "waydroid",   "icon": "../assets/icons/waydroid.svg",   "iconSize": 34 },
        { "id": "files",      "icon": "../assets/icons/files.svg",      "iconSize": 34 },
        { "id": "mail",       "icon": "../assets/icons/mail.svg",       "iconSize": 34 },
        { "id": "weather",    "icon": "../assets/icons/weather.svg",    "iconSize": 34 },
        { "id": "photos",     "icon": "../assets/icons/photos.svg",     "iconSize": 38 },
        { "id": "camera",     "icon": "../assets/icons/camera.svg",     "iconSize": 38 },
        { "id": "clock",      "icon": "../assets/icons/clock.svg",      "iconSize": 36 },
        { "id": "calculator", "icon": "../assets/icons/calculator.svg", "iconSize": 36 },
        { "id": "maps",       "icon": "../assets/icons/location.svg",   "iconSize": 44 },
        { "id": "terminal",   "icon": "../assets/icons/terminal.svg",   "iconSize": 34 }
    ]

    // Built-in tiles first, then user-pinned applications. The explicit
    // App.tileOrder wins so up/down movement is persistent, hidden ids vanish,
    // and a pinned clone whose id already exists as a built-in is ignored.
    readonly property var allTiles: screen.orderedTiles()

    function orderedTiles() {
        const hidden = ({})
        for (let h = 0; h < App.hiddenTiles.length; ++h)
            hidden[String(App.hiddenTiles[h])] = true

        const byId = ({})
        const natural = []
        for (let i = 0; i < builtinTiles.length; ++i) {
            const tile = builtinTiles[i]
            byId[String(tile.id)] = tile
            natural.push(tile)
        }
        for (let p = 0; p < App.pinnedApps.length; ++p) {
            const pin = App.pinnedApps[p]
            const id = String(pin.id)
            if (byId[id] === undefined) {
                byId[id] = pin
                natural.push(pin)
            }
        }

        const result = []
        const seen = ({})
        const order = App.tileOrder
        for (let o = 0; o < order.length; ++o) {
            const id = String(order[o])
            if (seen[id] || byId[id] === undefined || hidden[id])
                continue
            seen[id] = true
            result.push(byId[id])
        }
        for (let n = 0; n < natural.length; ++n) {
            const id = String(natural[n].id)
            if (seen[id] || hidden[id])
                continue
            seen[id] = true
            result.push(natural[n])
        }
        return result
    }

    function widthForCols(cols) {
        var c = Math.max(1, Math.min(gridColumns, Math.round(cols)))
        return c * unitWidth + (c - 1) * gap
    }

    function heightForRows(rows) {
        var maxRows = compactFlip ? 2 : 4
        var r = Math.max(1, Math.min(maxRows, Math.round(rows)))
        return r * small + (r - 1) * gap
    }

    function tileColsForMode(appId) {
        var cols = App.tileCols(appId)
        if (compactFlip)
            return Math.min(cols, 2)
        return Math.min(cols, gridColumns)
    }

    function tileRowsForMode(appId) {
        var rows = App.tileRows(appId)
        if (compactFlip)
            return Math.min(rows, 2)
        return rows
    }

    function tileWidth(appId) {
        return widthForCols(tileColsForMode(appId))
    }

    function tileHeight(appId) {
        return heightForRows(tileRowsForMode(appId))
    }

    // --- occupancy grid ---------------------------------------------------
    //! Column/row span of a tile in the active form factor.  On the 6- and
    //! 8-column layouts (Fold / Tablet) mixed 1-, 2- and 4-wide tiles no longer
    //! add up to a full row, so the placement below has to be occupancy based
    //! instead of the naive Flow wrapping that left single-column niches empty.
    function tileSpanCols(appId) {
        return Math.max(1, Math.min(gridColumns, tileColsForMode(appId)))
    }

    function tileSpanRows(appId) {
        return Math.max(1, Math.min(compactFlip ? 2 : 4, tileRowsForMode(appId)))
    }

    //! True when the w x h window at (col, row) is completely free inside the
    //! 0 .. gridColumns - w range.  `ignoredId` skips the tile that is being
    //! moved, `packed` is the list of already placed rectangles.
    function canPlace(col, row, w, h, ignoredId, packed) {
        if (col < 0 || row < 0 || w < 1 || h < 1)
            return false
        if (col + w > gridColumns)
            return false
        for (let i = 0; i < packed.length; ++i) {
            const p = packed[i]
            if (ignoredId !== undefined && ignoredId !== null
                    && String(ignoredId).length > 0
                    && String(p.id) === String(ignoredId))
                continue
            // Rectangles overlap only when both axes overlap.
            if (col < p.col + p.cols && p.col < col + w
                    && row < p.row + p.rows && p.row < row + h)
                return false
        }
        return true
    }

    //! First-fit packing: every tile takes the first free window scanning the
    //! grid row by row, so a narrow tile backfills the niche next to a 2x2,
    //! 4x2 or 4x4 tile instead of wrapping to the next row.
    function packTiles(ignoredId) {
        const tiles = allTiles
        const placed = []
        for (let i = 0; i < tiles.length; ++i) {
            const id = String(tiles[i].id)
            if (ignoredId !== undefined && ignoredId !== null
                    && id === String(ignoredId))
                continue
            const w = tileSpanCols(id)
            const h = tileSpanRows(id)
            let col = 0
            let row = 0
            while (true) {
                let found = false
                for (let c = 0; c + w <= gridColumns; ++c) {
                    if (canPlace(c, row, w, h, ignoredId, placed)) {
                        col = c
                        found = true
                        break
                    }
                }
                if (found)
                    break
                ++row
            }
            placed.push({ "id": id, "col": col, "row": row,
                          "cols": w, "rows": h })
        }
        return placed
    }

    //! Position of one tile inside the packed grid.
    function slotFor(appId) {
        const layout = packTiles("")
        const key = String(appId)
        for (let i = 0; i < layout.length; ++i) {
            if (layout[i].id === key)
                return layout[i]
        }
        return { "id": key, "col": 0, "row": 0, "cols": 1, "rows": 1 }
    }

    //! Number of rows the packed grid occupies.
    function packedRows() {
        const layout = packTiles("")
        let rows = 0
        for (let i = 0; i < layout.length; ++i)
            rows = Math.max(rows, layout[i].row + layout[i].rows)
        return rows
    }

    function tileIsPinned(info) {
        return info !== null && info !== undefined && info.name !== undefined
    }

    function tileIcon(info) {
        if (tileIsPinned(info))
            return info.icon && info.icon.length > 0
                    ? info.icon : "../assets/icons/browser.svg"
        return info.icon !== undefined ? info.icon : ""
    }

    function tileIconSize(info) {
        if (tileIsPinned(info))
            return 34
        return info.iconSize !== undefined ? info.iconSize : 34
    }

    //! Vector glyph name used when the tile SVG fails to load. Built-in tile
    //! ids already match the MetroIcon names; pinned Android apps fall back to
    //! the Waydroid glyph, everything else to a neutral grid.
    function tileFallbackIcon(info) {
        if (info === null || info === undefined)
            return "grid"
        const id = String(info.id !== undefined ? info.id : "")
        if (id.indexOf("waydroid:") === 0)
            return "waydroid"
        if (tileIsPinned(info) && String(info.kind) === "android")
            return "waydroid"
        if (id.length > 0)
            return id
        return "grid"
    }

    function isMediaPlayerTile(id) {
        var s = String(id || "").toLowerCase()
        return s === "music" || s.indexOf("music") !== -1 || s.indexOf("metro") !== -1
               || s.indexOf("auxio") !== -1 || s.indexOf("antennapod") !== -1 || s.indexOf("vlc") !== -1
    }

    function isLiveTile(id) {
        return id === "weather" || id === "clock" || id === "mail" || id === "photos" || isMediaPlayerTile(id)
    }

    function liveTileHeadline(id) {
        if (id === "weather")
            return App.weatherDataValid ? (Math.round(App.weatherTemperature) + "°") : "--°"
        if (id === "clock")
            return Qt.formatTime(new Date(), "HH:mm")
        if (id === "mail")
            return "Inbox"
        if (isMediaPlayerTile(id)) {
            if (App.currentTrackTitle.length > 0)
                return App.currentTrackTitle
            return App.isPlaying ? "Now playing" : "Music"
        }
        return ""
    }

    function liveTileSubline(id) {
        if (id === "weather") {
            if (App.weatherDataValid)
                return App.weatherCity + (App.weatherCondition.length > 0 ? (" · " + App.weatherCondition) : "")
            return App.weatherCity.length > 0 ? App.weatherCity : "Tap to update weather"
        }
        if (id === "clock") {
            for (var i = 0; i < App.clockAlarms.length; ++i) {
                var a = App.clockAlarms[i]
                if (a.enabled)
                    return "Alarm " + (a.hour < 10 ? "0" : "") + a.hour + ":" + (a.minute < 10 ? "0" : "") + a.minute
            }
            return Qt.formatDate(new Date(), "ddd, d MMM")
        }
        if (id === "mail")
            return "No unread messages"
        if (isMediaPlayerTile(id)) {
            if (App.currentTrackArtist.length > 0)
                return App.currentTrackArtist + (App.currentTrackAlbum.length > 0 ? (" · " + App.currentTrackAlbum) : "")
            return App.isPlaying ? "Playing audio" : "Tap to open player"
        }
        return ""
    }

    function liveTileImage(id) {
        if (id === "photos")
            return App.lockScreenWallpaperPath.length > 0 ? App.lockScreenWallpaperPath : App.startWallpaperPath
        return ""
    }

    function liveTileInterval(id) {
        if (id === "weather") return 5600
        if (id === "clock") return 6700
        if (id === "photos") return 7400
        if (id === "mail") return 8300
        if (id === "music") return 6100
        return 7000
    }

    function tileLabel(info) {
        if (tileIsPinned(info)) {
            if (info.id === "weather" && App.weatherDataValid)
                return Math.round(App.weatherTemperature) + "°  " + App.weatherCity
            return info.name
        }
        return App.appName(String(info.id))
    }

    function tileActivated(info) {
        var id = String(info.id)
        if (editMode) {
            selectedTileId = id
            return
        }
        if (tileIsPinned(info))
            openPinned(info)
        else
            launchBuiltin(id)
    }

    function enterEdit(appId) {
        editMode = true
        selectedTileId = String(appId)
    }

    function leaveEdit() {
        editMode = false
        selectedTileId = ""
        resizingId = ""
        isResizing = false
    }

    //! Turnstile request counter/direction. Every tile listens to the counter
    //! change and starts its own delayed animation, which keeps the cascade
    //! fully declarative.
    property int turnstileSeq: 0
    property int turnstileDirection: -1
    //! Incremented to force every tile back to the flat, fully visible state.
    property int turnstileResetSeq: 0

    //! WP8.1 Turnstile, leaving the Start screen: every tile folds around the
    //! left screen edge in a row-based cascade. The delay grows with the row,
    //! which produces the characteristic diagonal sweep.
    function turnstileOut() {
        chromeOpacity = 0
        turnstileDirection = -1
        turnstileSeq += 1
    }

    //! Reverse cascade used when an application is dismissed.
    function turnstileIn() {
        chromeOpacity = 1
        turnstileDirection = 1
        turnstileSeq += 1
    }

    //! Force all tiles back to their resting state (no residual fold angle,
    //! opacity or scale) and recalculate the unified wallpaper offset.  Called
    //! whenever Start becomes visible again so tiles and wallpaper can never
    //! stay stuck in an interrupted Turnstile animation.
    function resetTurnstile() {
        chromeOpacity = 1
        turnstileDirection = 1
        turnstileResetSeq += 1
        Qt.callLater(function() {
            if (playerWallpaper)
                playerWallpaper.updatePosition()
        })
    }

    function startResize(appId, width, height, mouseX, mouseY) {
        var id = String(appId)
        resizingId = id
        selectedTileId = id
        isResizing = true
        resizeCols = tileColsForMode(id)
        resizeRows = tileRowsForMode(id)
        resizeStartW = width
        resizeStartH = height
        resizeStartMouseX = mouseX
        resizeStartMouseY = mouseY
    }

    function updateResize(mouseX, mouseY) {
        if (resizingId.length === 0)
            return
        var targetW = resizeStartW + (mouseX - resizeStartMouseX)
        var targetH = resizeStartH + (mouseY - resizeStartMouseY)
        var cols = Math.round((targetW + gap) / (unitWidth + gap))
        var rows = Math.round((targetH + gap) / (small + gap))
        var snapped = App.snappedTileSize(cols, rows)
        resizeCols = Math.min(gridColumns, snapped.cols)
        resizeRows = Math.min(compactFlip ? 2 : 4, snapped.rows)
    }

    function finishResize() {
        if (resizingId.length > 0)
            App.setTileSize(resizingId, resizeCols, resizeRows)
        resizingId = ""
        isResizing = false
    }

    function moveTile(appId, delta) {
        App.moveTile(String(appId), delta)
    }

    function deleteTile(appId) {
        var id = String(appId)
        App.removeTile(id)
        if (selectedTileId === id)
            selectedTileId = ""
        if (resizingId === id)
            resizingId = ""
        isResizing = false
    }

    // Default WP8.1 dark backdrop when no start wallpaper is selected.
    Rectangle {
        anchors.fill: parent
        visible: !screen.backgroundEnabled
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#0E1B2E" }
            GradientStop { position: 0.45; color: "#081120" }
            GradientStop { position: 0.78; color: "#040912" }
            GradientStop { position: 1.0; color: "#000000" }
        }

        Rectangle {
            width: parent.width
            height: parent.height * 0.55
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#401B3550" }
                GradientStop { position: 1.0; color: "#00000000" }
            }
        }
    }

    // One single wallpaper layer for the whole screen. It is covered by the
    // opaque black shell below; each tile opens a window into this layer,
    // so the picture is never duplicated per tile.
    Wallpaper {
        id: startWallpaper
        anchors.fill: parent
        visible: screen.backgroundEnabled
        preset: App.startWallpaperPreset
        source: App.startWallpaperPath
    }

    // The area around and between tiles stays strictly black.
    Rectangle {
        anchors.fill: parent
        color: Theme.shellBackground
        visible: screen.backgroundEnabled
    }

    Flickable {
        id: tileScroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: tileColumn.height + screen.startY + 12
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height && !screen.isResizing

        // Long press on empty space enters grid editing mode; a tap while
        // editing leaves it again.
        MouseArea {
            anchors.fill: parent
            z: -1
            onPressAndHold: {
                screen.editMode = true
                screen.selectedTileId = ""
            }
            onClicked: {
                if (screen.editMode)
                    screen.leaveEdit()
            }
        }

        Column {
            id: tileColumn
            width: tileScroll.width - 24
            anchors.horizontalCenter: parent.horizontalCenter
            y: screen.startY
            spacing: 6

            //! Occupancy-packed grid.  A plain Flow wrapped at the right edge
            //! and could not put a 1- or 2-column tile into the niche left by
            //! a wider tile, which is why the 6- and 8-column Fold / Tablet
            //! layouts kept empty holes.  Every tile now gets its slot from
            //! packTiles(), so narrow tiles backfill those niches.
            Item {
                id: tileFlow
                width: parent.width
                height: Math.max(0, screen.packedRows() * (screen.small + screen.gap)
                                 - screen.gap)

                Repeater {
                    id: tileRepeater
                    model: screen.allTiles

                    delegate: Item {
                        id: tileHost
                        required property var modelData

                        readonly property string tileId: String(modelData.id)
                        readonly property var slot: screen.slotFor(tileId)

                        x: slot.col * (screen.unitWidth + screen.gap)
                        y: slot.row * (screen.small + screen.gap)
                        readonly property bool pinnedTile: screen.tileIsPinned(modelData)
                        readonly property bool selected: screen.editMode
                                                                && screen.selectedTileId === tileId
                        readonly property bool resizing: screen.resizingId === tileId

                        //! 3D tilt towards the touch point, in degrees.
                        property real tiltX: 0
                        property real tiltY: 0
                        //! Turnstile fold angle around the left screen edge.
                        property real turnstileAngle: 0
                        //! Grid row, used for the 18 ms cascade delay.
                        readonly property int tileRow: Math.max(0, Math.round(
                                tileHost.y / (screen.small + screen.gap)))

                        width: screen.tileWidth(tileId)
                        height: screen.tileHeight(tileId)

                        // Fade out while folding away (and back in on return).
                        opacity: Math.max(0, Math.min(
                                1, 1 + tileHost.turnstileAngle / 85))
                        scale: 1.0

                        // 3D press tilt + full-screen Turnstile fold.
                        // Tilt pivots around the tile center; the fold pivots
                        // around the left edge of the screen (WP8.1 Turnstile).
                        transform: [
                            Rotation {
                                origin.x: tileHost.width / 2
                                origin.y: tileHost.height / 2
                                axis { x: 1; y: 0; z: 0 }
                                angle: tileHost.tiltX
                            },
                            Rotation {
                                origin.x: tileHost.width / 2
                                origin.y: tileHost.height / 2
                                axis { x: 0; y: 1; z: 0 }
                                angle: tileHost.tiltY
                            },
                            Rotation {
                                origin.x: -(tileColumn.x + tileHost.x)
                                origin.y: tileHost.height / 2
                                axis { x: 0; y: 1; z: 0 }
                                angle: tileHost.turnstileAngle
                            }
                        ]

                        // Springy return to the flat state, as in WP8.1.
                        Behavior on tiltX {
                            SpringAnimation {
                                spring: 4.5
                                damping: 0.35
                                epsilon: 0.2
                            }
                        }
                        Behavior on tiltY {
                            SpringAnimation {
                                spring: 4.5
                                damping: 0.35
                                epsilon: 0.2
                            }
                        }

                        property real pendingAngle: 0
                        property int pendingDuration: 240
                        property int pendingEasing: Easing.InCubic

                        function startTurnstile() {
                            turnstileAnim.from = tileHost.turnstileAngle
                            turnstileAnim.to = tileHost.pendingAngle
                            turnstileAnim.duration = tileHost.pendingDuration
                            turnstileAnim.easing.type = tileHost.pendingEasing
                            turnstileAnim.start()
                        }

                        NumberAnimation {
                            id: turnstileAnim
                            target: tileHost
                            property: "turnstileAngle"
                            duration: 240
                            easing.type: Easing.InCubic
                        }

                        // Row-based cascade delay of 18 ms per row.
                        Timer {
                            id: turnstileDelay
                            interval: tileHost.tileRow * 18
                            repeat: false
                            onTriggered: tileHost.startTurnstile()
                        }

                        Connections {
                            target: screen
                            function onTurnstileSeqChanged() {
                                tileHost.pendingAngle =
                                        screen.turnstileDirection < 0 ? -85 : 0
                                tileHost.pendingDuration = 240
                                tileHost.pendingEasing =
                                        screen.turnstileDirection < 0
                                        ? Easing.InCubic : Easing.OutCubic
                                if (tileHost.tileRow > 0)
                                    turnstileDelay.restart()
                                else
                                    tileHost.startTurnstile()
                            }
                            function onTurnstileResetSeqChanged() {
                                turnstileDelay.stop()
                                turnstileAnim.stop()
                                tileHost.pendingAngle = 0
                                tileHost.turnstileAngle = 0
                                tileHost.tiltX = 0
                                tileHost.tiltY = 0
                                tileHost.opacity = 1.0
                                // Restore the declarative fade binding after
                                // the explicit 1.0 snap above.
                                tileHost.opacity = Qt.binding(function() {
                                    return Math.max(0, Math.min(
                                            1, 1 + tileHost.turnstileAngle / 85))
                                })
                                tileHost.scale = 1.0
                            }
                        }

                        MetroTile {
                            anchors.fill: parent
                            iconSource: screen.tileIcon(tileHost.modelData)
                            iconSize: screen.tileIconSize(tileHost.modelData)
                            fallbackIcon: screen.tileFallbackIcon(tileHost.modelData)
                            fallbackIconSize: 36
                            label: screen.tileLabel(tileHost.modelData)
                            showLabel: true
                            selected: tileHost.selected
                            readonly property var liveNotif: App.tileNotificationFor(tileHost.modelData)
                            liveEnabled: !screen.editMode && (liveNotif !== null || screen.isLiveTile(tileHost.tileId))
                            liveHeadline: liveNotif !== null
                                          ? (liveNotif.count > 1 ? (liveNotif.count + " · " + liveNotif.title) : liveNotif.title)
                                          : screen.liveTileHeadline(tileHost.tileId)
                            liveSubline: liveNotif !== null && liveNotif.body.length > 0
                                         ? liveNotif.body
                                         : screen.liveTileSubline(tileHost.tileId)
                            liveImage: screen.liveTileImage(tileHost.tileId)
                            liveInterval: screen.liveTileInterval(tileHost.tileId)
                            liveCount: liveNotif !== null ? liveNotif.count : 0
                            liveBadge: screen.isMediaPlayerTile(tileHost.tileId) && App.currentTrackTitle.length > 0
                                       ? (App.isPlaying ? "▶" : "⏸") : ""
                            liveProgress: screen.isMediaPlayerTile(tileHost.tileId) && App.trackDuration > 0
                                          ? (App.trackPosition / App.trackDuration) : -1
                            backgroundWindow: screen.backgroundEnabled && !App.lowSpecMode
                            backgroundSource: startWallpaper
                            backgroundRoot: screen.startRoot
                            backgroundScroll: tileScroll.contentY
                            backgroundContentHeight: tileScroll.contentHeight
                            fillOpacity: App.lowSpecMode ? 0.74 : screen.tileColor.a
                        }

                        // Single interaction layer: launch on tap, select on
                        // tap while editing, enter the editor on long press.
                        MouseArea {
                            anchors.fill: parent
                            z: 20
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor

                            onPressed: function(mouse) {
                                if (screen.editMode)
                                    return
                                const halfW = tileHost.width / 2
                                const halfH = tileHost.height / 2
                                if (halfW > 0)
                                    tileHost.tiltY = ((mouse.x - halfW) / halfW) * 6
                                if (halfH > 0)
                                    tileHost.tiltX = -((mouse.y - halfH) / halfH) * 6
                            }
                            onReleased: {
                                tileHost.tiltX = 0
                                tileHost.tiltY = 0
                            }
                            onCanceled: {
                                tileHost.tiltX = 0
                                tileHost.tiltY = 0
                            }
                            onClicked: screen.tileActivated(tileHost.modelData)
                            onPressAndHold: {
                                tileHost.tiltX = 0
                                tileHost.tiltY = 0
                                screen.enterEdit(tileHost.tileId)
                            }
                        }

                        // Selection frame.
                        Rectangle {
                            anchors.fill: parent
                            visible: tileHost.selected
                            color: "transparent"
                            border.width: 2
                            border.color: "#FFFFFF"
                            z: 25
                        }

                        // Semi-transparent preview of the size being dragged.
                        Rectangle {
                            visible: tileHost.resizing
                            width: screen.widthForCols(screen.resizeCols)
                            height: screen.heightForRows(screen.resizeRows)
                            color: Qt.rgba(Theme.accentColor.r, Theme.accentColor.g,
                                           Theme.accentColor.b, 0.28)
                            border.width: 2
                            border.color: "#FFFFFF"
                            z: 30

                            Rectangle {
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                width: sizeBadge.width + 14
                                height: 24
                                color: "#CC000000"

                                Text {
                                    id: sizeBadge
                                    anchors.centerIn: parent
                                    text: screen.resizeCols + "×" + screen.resizeRows
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                }
                            }
                        }

                        // Interactive corner handle (24 x 24) with a white
                        // corner arrow.
                        Item {
                            id: resizeHandle
                            visible: tileHost.selected
                            width: 24
                            height: 24
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            z: 40

                            Rectangle {
                                anchors.fill: parent
                                color: "#CC000000"
                                border.width: 1
                                border.color: "#FFFFFF"
                            }

                            // Two white strokes forming the resize arrow.
                            Rectangle {
                                width: 12
                                height: 2
                                color: "#FFFFFF"
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.rightMargin: 5
                                anchors.bottomMargin: 5
                            }
                            Rectangle {
                                width: 2
                                height: 12
                                color: "#FFFFFF"
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.rightMargin: 5
                                anchors.bottomMargin: 5
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.SizeFDiagCursor
                                onPressed: function(mouse) {
                                    screen.startResize(tileHost.tileId,
                                                       tileHost.width,
                                                       tileHost.height,
                                                       mouse.x, mouse.y)
                                }
                                onPositionChanged: function(mouse) {
                                    if (pressed)
                                        screen.updateResize(mouse.x, mouse.y)
                                }
                                onReleased: screen.finishResize()
                                onCanceled: screen.finishResize()
                            }
                        }

                        // Delete button: available for every tile (built-in,
                        // pinned and widgets) while grid editing is active.
                        Item {
                            id: tileDeleteButton
                            visible: screen.editMode
                            width: 30
                            height: 30
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 4
                            z: 60

                            Rectangle {
                                anchors.fill: parent
                                color: tileDeleteArea.pressed ? "#E6B00020" : "#CC000000"
                                border.width: 1
                                border.color: "#FFFFFF"
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "×"
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 20
                            }

                            MouseArea {
                                id: tileDeleteArea
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: screen.deleteTile(tileHost.tileId)
                            }
                        }

                        // up / down move the selected tile one slot in the saved
                        // grid order without scrolling the Start screen.
                        Column {
                            visible: screen.editMode && tileHost.selected
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.margins: 4
                            spacing: 4
                            z: 60

                            Item {
                                width: 26
                                height: 24

                                Rectangle {
                                    anchors.fill: parent
                                    color: tileUpArea.pressed ? "#66000000" : "#CC000000"
                                    border.width: 1
                                    border.color: "#FFFFFF"
                                }

                                MetroIcon {
                                    anchors.centerIn: parent
                                    name: "up"
                                    color: "#FFFFFF"
                                    size: 16
                                }

                                MouseArea {
                                    id: tileUpArea
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: screen.moveTile(tileHost.tileId, -1)
                                }
                            }

                            Item {
                                width: 26
                                height: 24

                                Rectangle {
                                    anchors.fill: parent
                                    color: tileDownArea.pressed ? "#66000000" : "#CC000000"
                                    border.width: 1
                                    border.color: "#FFFFFF"
                                }

                                MetroIcon {
                                    anchors.centerIn: parent
                                    name: "down"
                                    color: "#FFFFFF"
                                    size: 16
                                }

                                MouseArea {
                                    id: tileDownArea
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: screen.moveTile(tileHost.tileId, 1)
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: playerWidget
                width: parent.width
                height: 84
                color: "transparent"
                clip: true
                opacity: screen.chromeOpacity
                visible: !App.isTileHidden("widget:player")

                // Full-screen wallpaper window: the image is as wide as the
                // screen and offset by the widget's real position, so no black
                // gap appears on the right edge.
                Wallpaper {
                    id: playerWallpaper
                    visible: screen.backgroundEnabled
                    width: screen.width
                    // Cover the whole scrollable grid, not just the visible
                    // screen: otherwise the lowest widget loses its wallpaper.
                    height: Math.max(screen.startRoot.height,
                                     tileScroll.contentHeight)
                    preset: App.startWallpaperPreset
                    source: App.startWallpaperPath

                    function updatePosition() {
                        const origin = playerWidget.mapToItem(screen.startRoot, 0, 0)
                        x = -origin.x
                        y = -origin.y
                    }

                    Component.onCompleted: updatePosition()
                    onWidthChanged: updatePosition()
                    onHeightChanged: updatePosition()

                    Connections {
                        target: tileScroll
                        function onContentYChanged() {
                            playerWallpaper.updatePosition()
                        }
                        function onContentHeightChanged() {
                            playerWallpaper.updatePosition()
                        }
                    }

                    Connections {
                        target: playerWidget
                        function onWidthChanged() {
                            playerWallpaper.updatePosition()
                        }
                        function onHeightChanged() {
                            playerWallpaper.updatePosition()
                        }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: screen.tileColor
                }

                Image {
                    id: playerIcon
                    source: "../assets/icons/music.svg"
                    width: 44
                    height: 44
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width: 64
                    sourceSize.height: 64
                }

                // Tapping the artwork or the track text opens the Music app.
                MouseArea {
                    id: playerOpenArea
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: playerControls.left
                    cursorShape: Qt.PointingHandCursor
                    onClicked: screen.launchBuiltin("music")
                }

                Column {
                    anchors.left: playerIcon.right
                    anchors.leftMargin: 18
                    anchors.right: playerControls.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Text {
                        width: parent.width
                        text: App.currentTrackTitle.length > 0
                              ? App.currentTrackTitle
                              : App.tr("widgetsPlayer", App.languageCode)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamilyLight
                        font.pixelSize: 20
                        font.weight: Font.Light
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        text: App.currentTrackArtist.length > 0
                              ? App.currentTrackArtist
                              : App.tr("nowPlaying", App.languageCode)
                        color: "#D9FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        width: parent.width
                        height: 3
                        color: "#4DFFFFFF"

                        Rectangle {
                            width: App.trackDuration > 0
                                   ? parent.width * Math.max(0, Math.min(
                                         1, App.trackPosition / App.trackDuration))
                                   : 0
                            height: 3
                            color: "#FFFFFF"
                        }
                    }
                }

                Row {
                    id: playerControls
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    Item {
                        width: 28
                        height: 42

                        MetroIcon {
                            anchors.centerIn: parent
                            name: "prev"
                            color: "#FFFFFF"
                            size: 20
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: App.prevTrack()
                        }
                    }

                    Rectangle {
                        width: 42
                        height: 42
                        radius: 21
                        color: Theme.accentColor

                        MetroIcon {
                            anchors.centerIn: parent
                            name: App.isPlaying ? "pause" : "play"
                            color: "#FFFFFF"
                            size: 18
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: App.togglePlayPause()
                        }
                    }

                    Item {
                        width: 28
                        height: 42

                        MetroIcon {
                            anchors.centerIn: parent
                            name: "next"
                            color: "#FFFFFF"
                            size: 20
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: App.nextTrack()
                        }
                    }
                }

                // The compact player is a widget too: in edit mode it gets the
                // same top-right × button that removes it from Start.
                Item {
                    id: playerDeleteButton
                    visible: screen.editMode
                    width: 30
                    height: 30
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 4
                    z: 60

                    Rectangle {
                        anchors.fill: parent
                        color: playerDeleteArea.pressed ? "#E6B00020" : "#CC000000"
                        border.width: 1
                        border.color: "#FFFFFF"
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 20
                    }

                    MouseArea {
                        id: playerDeleteArea
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: screen.deleteTile("widget:player")
                    }
                }
            }
        }
    }

    // Finish grid editing.
    Item {
        anchors.right: parent.right
        anchors.rightMargin: 8
        y: screen.topPadding + 4
        width: 48
        height: 48
        visible: screen.editMode
        z: 100

        Rectangle {
            anchors.fill: parent
            color: "#CC000000"
            border.width: 1
            border.color: "#FFFFFF"
        }

        MetroIcon {
            anchors.centerIn: parent
            name: "check"
            color: "#FFFFFF"
            size: 26
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: screen.leaveEdit()
        }
    }

    function scrollToTop() {
        tileScroll.contentY = 0
    }

    function appPhone() { return { name: App.appName("phone"), command: "" } }
    function appCalendar() { return { name: App.appName("clock"), command: "" } }
    function appMusic() { return { name: App.appName("music"), command: "" } }
    function appWeather() { return { name: App.appName("weather"), command: "" } }
    function appSettings() { return { name: App.appName("settings"), command: "" } }
    function appWaydroid() { return { name: App.appName("waydroid"), command: "" } }
    function appFiles() { return { name: App.appName("files"), command: "" } }
    function appBrowser() {
        var entry = App.appById("browser")
        return { name: App.appName("browser"),
                 command: entry !== null && entry.command !== undefined ? entry.command : "" }
    }

    function launchBuiltin(appId) {
        var id = String(appId)
        var entry = App.appById(id)
        screen.launchRequested({
            "appId": id,
            "name": entry !== null ? App.tr(entry.nameKey) : App.appName(id),
            "icon": entry !== null ? entry.icon : "",
            "command": entry !== null && entry.command !== undefined
                    ? entry.command : "",
            "kind": "builtin"
        })
    }

    function openStub(info) {
        screen.launchRequested({
            "appId": "stub",
            "name": info.name !== undefined ? info.name : "",
            "icon": "",
            "command": info.command !== undefined ? info.command : "",
            "kind": "stub"
        })
    }

    // Start a native app. DesktopPlaceholder decides whether the platform
    // launcher exists and keeps AppStub as the fallback for direct qml6 runs.
    function openNative(appId, fallback) {
        var id = String(appId)
        var entry = App.appById(id)
        screen.launchRequested({
            "appId": id,
            "name": fallback !== undefined && fallback.name !== undefined
                    ? fallback.name : App.appName(id),
            "icon": entry !== null ? entry.icon : "",
            "command": fallback !== undefined && fallback.command !== undefined
                    ? fallback.command : "",
            "kind": "native"
        })
    }

    function openPinned(info) {
        screen.launchRequested({
            "appId": String(info.id !== undefined ? info.id : ""),
            "name": info.name !== undefined ? info.name : "",
            "icon": info.icon !== undefined ? info.icon : "",
            "exec": info.exec !== undefined ? info.exec : "",
            "command": info.exec !== undefined ? info.exec : "",
            "pinnedKind": info.kind !== undefined ? info.kind : "builtin",
            "kind": "pinned"
        })
    }
}
