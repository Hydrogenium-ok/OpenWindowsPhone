pragma ComponentBehavior: Bound
import QtQuick

/*!
  OWP Metro Shell — alphabetical application list.

  Reached by swiping left from the start screen or by tapping Search in the
  bottom system bar. White SVG app icons on accent squares, letter section
  headers, and a white search field with a vector magnifier.

  Built-in Metro apps are merged with the Android applications installed
  through the Store into Waydroid. The list is fully self-contained: no host
  desktop .desktop entries are shown or launched.
*/
MetroPage {
    id: listPage

    signal openApp(string appId)

    property var androidApps: []
    property string query: searchInput.text
    property int topPadding: 0

    // WP8.1 Turnstile launch state. Every row listens to turnstileSeq and
    // folds around the left screen edge in a small row-based cascade before
    // the requested application swings in from the same edge.
    property int turnstileSeq: 0
    property int turnstileDirection: -1
    property bool turnstileSnap: false
    property bool launching: false
    property var pendingItem: null

    // Combined and filtered alphabetical list with section headers.
    readonly property var apps: listPage.buildSections()

    function focusSearch() {
        searchInput.forceActiveFocus()
    }

    function refreshAndroidApps() {
        androidApps = App.installedAndroidApps()
    }

    //! MetroIcon glyph that replaces a missing/broken SVG app icon.
    function fallbackIconName(item) {
        if (item === null || item === undefined)
            return "grid"
        const id = String(item.id !== undefined ? item.id : "")
        if (String(item.kind) === "android" || id.indexOf("waydroid:") === 0)
            return "waydroid"
        if (id.length > 0)
            return id
        return "grid"
    }

    Component.onCompleted: refreshAndroidApps()
    onVisibleChanged: {
        if (visible) {
            refreshAndroidApps()
            snapTurnstile()
        }
    }

    function buildSections() {
        const needle = listPage.query.trim().toLowerCase()
        const items = []
        const seenNames = {}

        // Built-in Metro applications.
        for (let i = 0; i < App.applications.length; ++i) {
            const entry = App.applications[i]
            const name = App.tr(entry.nameKey, App.languageCode)
            const key = name.toLowerCase()
            if (seenNames[key])
                continue
            seenNames[key] = true
            items.push({
                "id": entry.id,
                "name": name,
                "icon": entry.icon,
                "exec": entry.command !== undefined ? entry.command : "",
                "kind": "builtin"
            })
        }

        // Android applications installed into Waydroid from the Store.
        // System packages are already filtered out by the backend.
        for (let n = 0; n < listPage.androidApps.length; ++n) {
            const android = listPage.androidApps[n]
            const androidName = String(android.name || android.packageName || "")
            if (androidName.length === 0)
                continue
            const androidKey = androidName.toLowerCase()
            if (seenNames[androidKey])
                continue
            seenNames[androidKey] = true
            items.push({
                "id": String(android.id || ("waydroid:" + android.packageName)),
                "name": androidName,
                "icon": android.icon || "",
                "exec": String(android.packageName || ""),
                "packageName": String(android.packageName || ""),
                "kind": "android"
            })
        }

        const filtered = []
        for (let k = 0; k < items.length; ++k) {
            const item = items[k]
            if (needle.length > 0) {
                const haystack = (item.name + " " + item.id + " "
                                  + item.exec).toLowerCase()
                if (haystack.indexOf(needle) === -1)
                    continue
            }
            filtered.push(item)
        }

        filtered.sort(function(a, b) { return a.name.localeCompare(b.name) })

        const result = []
        let letter = ""
        for (let m = 0; m < filtered.length; ++m) {
            const item = filtered[m]
            const first = item.name.length > 0
                    ? item.name.charAt(0).toUpperCase() : "#"
            if (first !== letter) {
                letter = first
                result.push({ "section": letter })
            }
            result.push(item)
        }
        return result
    }

    function activate(item) {
        if (item === null || item === undefined || launching)
            return
        launching = true
        pendingItem = item
        turnstileOut()
        launchTimer.restart()
    }

    //! Cascade every list row away around the left screen edge.
    function turnstileOut() {
        turnstileDirection = -1
        turnstileSeq += 1
    }

    //! Put the rows back without animation (page re-entered after an app).
    function snapTurnstile() {
        launching = false
        pendingItem = null
        turnstileSnap = true
        turnstileSeq += 1
        turnstileSnap = false
    }

    //! Animate the rows back in (used when an external launcher took over).
    function resetTurnstile() {
        if (!launching && pendingItem === null)
            return
        launching = false
        pendingItem = null
        turnstileDirection = 1
        turnstileSeq += 1
    }

    function finishLaunch() {
        const item = pendingItem
        pendingItem = null
        if (item === null)
            return
        if (item.kind === "android") {
            if (App.hasSystemLauncher())
                systemLauncher.launchWaydroidApp(item.exec)
            restoreTimer.restart()
            return
        }
        listPage.openApp(item.id)
    }

    function togglePin(item) {
        if (item === null || item === undefined)
            return
        const id = String(item.id !== undefined ? item.id : item)
        if (App.isAppPinned(id)) {
            // Already pinned: the same button now unpins instead of
            // creating a second clone of the application.
            App.unpinApp(id)
            return
        }
        if (App.isStartTile(id)) {
            // A built-in tile that is already on Start is "pinned" too;
            // pressing the button removes it instead of cloning it.
            App.removeTile(id)
            return
        }
        if (App.isBuiltinTile(id)) {
            // Re-add a built-in tile that was removed earlier.
            App.restoreTile(id)
            return
        }
        App.pinApp(item)
    }

    // The rows need roughly one 220 ms fold before the application window is
    // allowed to swing in, so the two Turnstile halves never fight each other.
    Timer {
        id: launchTimer
        interval: 240
        repeat: false
        onTriggered: listPage.finishLaunch()
    }

    // External Waydroid apps have no window of ours to animate back, so the
    // list restores itself shortly after the launcher takes over.
    Timer {
        id: restoreTimer
        interval: 420
        repeat: false
        onTriggered: listPage.resetTurnstile()
    }

    // ------------------------------------------------------------------ search
    Rectangle {
        id: searchBar
        width: parent.width - 32
        height: 44
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 20 + listPage.topPadding
        radius: 0
        color: "#141414"
        border.width: 1
        border.color: "#2E2E2E"

        Image {
            id: searchIcon
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            source: "../assets/icons/search.svg"
            width: 18
            height: 18
            fillMode: Image.PreserveAspectFit
            sourceSize.width: 32
            sourceSize.height: 32
        }

        TextInput {
            id: searchInput
            anchors.left: searchIcon.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            color: "#FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 15
            selectByMouse: true
            clip: true
        }

        Text {
            anchors.left: searchIcon.right
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: App.tr("appListSearch", App.languageCode)
            color: "#808080"
            font.family: Theme.fontFamily
            font.pixelSize: 15
            enabled: false
            visible: searchInput.text.length === 0
        }
    }

    // ----------------------------------------------------------- alphabetical list
    ListView {
        id: appList
        width: parent.width
        anchors.top: searchBar.bottom
        anchors.topMargin: 8
        anchors.bottom: parent.bottom
        clip: true
        model: listPage.apps
        delegate: appDelegate
        spacing: 0
    }

    Component {
        id: appDelegate

        Rectangle {
            id: row

            required property var modelData
            required property int index

            readonly property bool isSection: row.modelData.section !== undefined
            readonly property bool pinned: row.isSection
                    ? false
                    : (App.isAppPinned(row.modelData.id)
                       || (App.isBuiltinTile(row.modelData.id)
                           && !App.isTileHidden(row.modelData.id)))

            //! Local 3D press tilt, in degrees.
            property real tiltX: 0
            property real tiltY: 0
            //! Rows near the top of the viewport start folding first.
            readonly property int cascadeRow: Math.min(8, Math.max(0,
                    Math.round(row.y / 60)))
            //! Turnstile fold angle around the left screen edge.
            property real turnstileAngle: 0
            property real pendingAngle: 0
            property int pendingDuration: 220
            property int pendingEasing: Easing.InCubic

            width: ListView.view.width
            height: row.isSection ? 30 : 60
            color: "#000000"

            opacity: Math.max(0, Math.min(1, 1 + row.turnstileAngle / 85))

            // Press tilt around the item centre plus the full-height fold
            // whose pivot is the left edge of the screen (origin.x: 0).
            transform: [
                Rotation {
                    origin.x: row.width / 2
                    origin.y: row.height / 2
                    axis.x: 1
                    axis.y: 0
                    axis.z: 0
                    angle: row.tiltX
                },
                Rotation {
                    origin.x: 0
                    origin.y: row.height / 2
                    axis.x: 0
                    axis.y: 1
                    axis.z: 0
                    angle: row.turnstileAngle
                }
            ]

            Behavior on tiltX {
                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
            }
            Behavior on tiltY {
                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
            }

            function startTurnstile() {
                turnstileAnim.from = row.turnstileAngle
                turnstileAnim.to = row.pendingAngle
                turnstileAnim.duration = row.pendingDuration
                turnstileAnim.easing.type = row.pendingEasing
                turnstileAnim.start()
            }

            NumberAnimation {
                id: turnstileAnim
                target: row
                property: "turnstileAngle"
                duration: 220
                easing.type: Easing.InCubic
            }

            // Row-based cascade: 18 ms per row, like the Start tiles.
            Timer {
                id: turnstileDelay
                interval: row.cascadeRow * 18
                repeat: false
                onTriggered: row.startTurnstile()
            }

            Connections {
                target: listPage
                function onTurnstileSeqChanged() {
                    if (listPage.turnstileSnap) {
                        row.turnstileAngle = 0
                        return
                    }
                    row.pendingAngle = listPage.turnstileDirection < 0
                                        ? -85 : 0
                    row.pendingDuration = 220
                    row.pendingEasing = listPage.turnstileDirection < 0
                                        ? Easing.InCubic : Easing.OutCubic
                    if (row.cascadeRow > 0)
                        turnstileDelay.restart()
                    else
                        row.startTurnstile()
                }
            }

            Rectangle {
                id: iconBox
                visible: !row.isSection
                width: 40
                height: 40
                radius: 0
                color: Qt.rgba(App.accentColor.r, App.accentColor.g,
                               App.accentColor.b, 0.85)
                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.verticalCenter: parent.verticalCenter

                Image {
                    id: rowIcon
                    anchors.centerIn: parent
                    source: row.isSection ? "" : (row.modelData.icon || "")
                    width: 24
                    height: 24
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width: 48
                    sourceSize.height: 48
                    visible: !row.isSection && source !== ""
                             && status === Image.Ready
                }

                // Always-visible white vector fallback when the SVG icon is
                // missing or cannot be decoded by Qt.
                MetroIcon {
                    anchors.centerIn: parent
                    visible: !row.isSection && rowIcon.status !== Image.Ready
                    name: row.isSection ? "" : listPage.fallbackIconName(row.modelData)
                    color: "#FFFFFF"
                    size: 22
                }
            }

            Text {
                anchors.left: row.isSection ? parent.left : iconBox.right
                anchors.leftMargin: row.isSection ? 16 : 14
                anchors.right: pinButton.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: row.isSection ? String(row.modelData.section)
                                    : (row.modelData.name || "")
                color: row.isSection ? App.accentColor : "#FFFFFF"
                font.family: row.isSection ? Theme.fontFamilyLight : Theme.fontFamily
                font.pixelSize: row.isSection ? 18 : 16
                font.weight: row.isSection ? Font.Light : Font.Normal
                elide: Text.ElideRight
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                onPressed: function(mouse) {
                    if (row.isSection)
                        return
                    const halfW = row.width / 2
                    const halfH = row.height / 2
                    if (halfW > 0)
                        row.tiltY = ((mouse.x - halfW) / halfW) * 8
                    if (halfH > 0)
                        row.tiltX = -((mouse.y - halfH) / halfH) * 8
                }
                onReleased: {
                    row.tiltX = 0
                    row.tiltY = 0
                }
                onCanceled: {
                    row.tiltX = 0
                    row.tiltY = 0
                }
                onClicked: {
                    if (!row.isSection)
                        listPage.activate(row.modelData)
                }
            }

            Rectangle {
                id: pinButton
                visible: !row.isSection
                width: 34
                height: 28
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                color: row.pinned ? App.accentColor : "transparent"
                border.width: 1
                border.color: row.pinned ? App.accentColor : "#4DFFFFFF"

                Text {
                    anchors.centerIn: parent
                    text: row.pinned ? "\u2713" : "+"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: row.pinned ? 17 : 20
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (!row.isSection)
                            listPage.togglePin(row.modelData)
                    }
                }
            }
        }
    }
}
