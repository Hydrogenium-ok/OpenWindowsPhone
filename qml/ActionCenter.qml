pragma ComponentBehavior: Bound
import QtQuick

/*!
  Windows Phone 8.1 / Windows 10 Mobile style notification center.

  Collapsed it shows a single row of four square quick-action tiles. The
  Expand button smoothly reveals the full 4×3 grid with every system toggle.
  Below the grid is the grouped notification list and, at the very bottom,
  the signature accent strip used to swipe the shade away.
*/
Item {
    id: shade

    property bool open: false
    property bool expanded: false

    // Height of one quick-action tile and the expanded row count.
    readonly property int tileSize: 68
    readonly property int gridSpacing: 8

    z: 100
    anchors.left: parent.left
    anchors.right: parent.right
    height: parent ? parent.height : 800
    y: shade.open ? 0 : -height
    visible: shade.y > -height
    clip: true

    Behavior on y {
        NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
    }

    signal closeRequested()
    signal openSettings(string page)
    signal lockRequested()
    signal powerRequested()

    // -------------------------------------------------------------- clock
    property var now: new Date()
    // Live battery value straight from the shared SystemLauncher monitor.
    readonly property int batteryLevel: App.hasSystemLauncher()
                                         ? systemLauncher.batteryPercent : 100

    readonly property string clockText:
        (now.getHours() < 10 ? "0" : "") + now.getHours() + ":"
        + (now.getMinutes() < 10 ? "0" : "") + now.getMinutes()

    readonly property string dateText: {
        const code = App.languageCode === "zh" ? "zh_CN" : App.languageCode
        const loc = Qt.locale(code)
        return loc.toString(now, "dd.MM") + "  ·  " + loc.toString(now, "ddd")
    }

    function refreshSystemInfo() {
        shade.now = new Date()
    }

    Component.onCompleted: shade.refreshSystemInfo()

    Timer {
        interval: 1000
        repeat: true
        running: shade.open
        triggeredOnStart: true
        onTriggered: shade.refreshSystemInfo()
    }

    // ------------------------------------------------------------- tiles
    property var tiles: [
        { kind: "wifi",      glyph: "wifi",      labelKey: "actionCenterWifi" },
        { kind: "settings",  glyph: "settings",  labelKey: "actionCenterSettings" },
        { kind: "airplane",  glyph: "airplane",  labelKey: "actionCenterAirplane" },
        { kind: "rotation",  glyph: "rotation",  labelKey: "actionCenterRotation" },
        { kind: "location",  glyph: "location",  labelKey: "actionCenterLocation" },
        { kind: "focus",     glyph: "quiet",     labelKey: "actionCenterFocus" },
        { kind: "flashlight", glyph: "flashlight", labelKey: "toggleFlashlight" },
        { kind: "nightlight", glyph: "nightlight", labelKey: "actionCenterNightLight" },
        { kind: "bluetooth", glyph: "bluetooth", labelKey: "actionCenterBluetooth" },
        { kind: "battery",   glyph: "battery",   labelKey: "toggleBatterySaver" },
        { kind: "screenshot", glyph: "screenshot", labelKey: "actionCenterScreenshot" },
        { kind: "power",     glyph: "power",     labelKey: "actionCenterPower" }
    ]

    function tileActive(kind) {
        const live = App.hasSystemLauncher()
        switch (kind) {
        case "wifi": return live ? systemLauncher.wifiEnabled : App.wifiEnabled
        case "airplane": return live ? systemLauncher.airplaneMode : App.airplaneMode
        case "rotation": return App.rotationLocked
        case "location": return App.locationEnabled
        case "focus": return App.quietHours
        case "flashlight": return App.flashlightEnabled
        case "nightlight": return App.nightLightEnabled
        case "bluetooth": return live ? systemLauncher.bluetoothEnabled
                                      : App.bluetoothEnabled
        case "battery": return live ? systemLauncher.batterySaver : App.batterySaver
        }
        return false
    }

    function syncAppMirrors() {
        if (!App.hasSystemLauncher())
            return
        App.wifiEnabled = systemLauncher.wifiEnabled
        App.bluetoothEnabled = systemLauncher.bluetoothEnabled
        App.airplaneMode = systemLauncher.airplaneMode
        App.batterySaver = systemLauncher.batterySaver
    }

    function perform(kind) {
        switch (kind) {
        case "wifi":
            if (App.hasSystemLauncher()) {
                systemLauncher.setWifiEnabled(!systemLauncher.wifiEnabled)
                shade.syncAppMirrors()
            } else {
                App.wifiEnabled = !App.wifiEnabled
            }
            break
        case "settings":
            shade.closeRequested()
            shade.openSettings("")
            break
        case "airplane":
            if (App.hasSystemLauncher()) {
                systemLauncher.setAirplaneMode(!systemLauncher.airplaneMode)
                shade.syncAppMirrors()
            } else {
                App.airplaneMode = !App.airplaneMode
            }
            break
        case "rotation":
            App.rotationLocked = !App.rotationLocked
            break
        case "location":
            App.locationEnabled = !App.locationEnabled
            break
        case "focus":
            App.quietHours = !App.quietHours
            break
        case "flashlight":
            App.flashlightEnabled = true
            break
        case "nightlight":
            App.nightLightEnabled = !App.nightLightEnabled
            break
        case "bluetooth":
            if (App.hasSystemLauncher()) {
                systemLauncher.setBluetoothEnabled(!systemLauncher.bluetoothEnabled)
                shade.syncAppMirrors()
            } else {
                App.bluetoothEnabled = !App.bluetoothEnabled
            }
            break
        case "battery":
            if (App.hasSystemLauncher()) {
                systemLauncher.setBatterySaver(!systemLauncher.batterySaver)
                shade.syncAppMirrors()
            } else {
                App.batterySaver = !App.batterySaver
            }
            break
        case "screenshot":
            shade.takeScreenshot()
            break
        case "power":
            shade.powerRequested()
            break
        }
    }

    function longPress(kind) {
        if (kind === "wifi")
            shade.openSettings("wifi")
        else if (kind === "bluetooth")
            shade.openSettings("bluetooth")
    }

    // ------------------------------------------------------ notifications
    readonly property int maxNotifications: 30
    property var notifications: [
        { id: "demo-store", appId: "store", appNameKey: "notifGroupStore",
          titleKey: "notifStoreText", time: "09:41", read: false },
        { id: "demo-alarm", appId: "clock", appNameKey: "notifGroupAlarm",
          titleKey: "notifAlarmText", time: "09:15", read: false },
        { id: "demo-system", appId: "settings", appNameKey: "notifGroupSystem",
          titleKey: "notifSystemText", time: "08:50", read: false }
    ]

    //! Notifications grouped by the application that posted them.
    readonly property var groupedNotifications: {
        const groups = []
        const lookup = {}
        for (let i = 0; i < shade.notifications.length; ++i) {
            const item = shade.notifications[i]
            const key = String(item.appId !== undefined ? item.appId
                                                        : item.groupKey)
            let group = lookup[key]
            if (group === undefined) {
                group = {
                    "appId": key,
                    "appName": item.appName !== undefined
                               && String(item.appName).length > 0
                               ? String(item.appName)
                               : App.tr(item.appNameKey !== undefined
                                        ? item.appNameKey : item.groupKey,
                                        App.languageCode),
                    "items": []
                }
                lookup[key] = group
                groups.push(group)
            }
            group.items.push(item)
        }
        return groups
    }

    readonly property int unreadCount: {
        let count = 0
        for (let i = 0; i < shade.notifications.length; ++i) {
            if (shade.notifications[i].read !== true)
                ++count
        }
        return count
    }

    onOpenChanged: if (open) shade.markAllRead()

    function markAllRead() {
        let changed = false
        const list = shade.notifications.slice()
        for (let i = 0; i < list.length; ++i) {
            if (list[i].read !== true) {
                const item = {}
                for (const key in list[i])
                    item[key] = list[i][key]
                item.read = true
                list[i] = item
                changed = true
            }
        }
        if (changed)
            shade.notifications = list
    }

    function addNotification(id, appId, appName, title, body, time) {
        const list = shade.notifications.slice(0, Math.max(0, shade.maxNotifications - 1))
        list.unshift({
            "id": String(id),
            "appId": String(appId),
            "appName": String(appName),
            "title": String(title),
            "body": String(body),
            "time": String(time),
            "read": false
        })
        shade.notifications = list
    }

    function notificationTitle(item) {
        if (item.titleKey !== undefined && String(item.titleKey).length > 0)
            return App.tr(item.titleKey, App.languageCode)
        return item.title !== undefined ? String(item.title) : ""
    }

    function notificationBody(item) {
        if (item.body !== undefined && String(item.body).length > 0)
            return String(item.body)
        if (item.textKey !== undefined && String(item.textKey).length > 0)
            return App.tr(item.textKey, App.languageCode)
        return item.text !== undefined ? String(item.text) : ""
    }

    function removeNotificationById(id) {
        const target = String(id)
        const list = []
        for (let i = 0; i < shade.notifications.length; ++i) {
            if (String(shade.notifications[i].id) !== target)
                list.push(shade.notifications[i])
        }
        shade.notifications = list
    }

    function removeNotification(index) {
        const list = shade.notifications.slice()
        list.splice(index, 1)
        shade.notifications = list
    }

    function clearNotifications() {
        shade.notifications = []
    }

    // --------------------------------------------------------- screenshot
    function takeScreenshot() {
        shade.closeRequested()
        screenshotTimer.restart()
    }

    Timer {
        id: screenshotTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!App.hasSystemLauncher())
                return
            const path = systemLauncher.saveScreenshotPath()
            const win = shade.Window.window
            if (!win || !win.contentItem)
                return
            win.contentItem.grabToImage(function(result) {
                if (result.saveToFile(path)) {
                    const text = App.tr("screenshotSaved", App.languageCode)
                    if (App.hasSystemLauncher())
                        systemLauncher.pushNotification("photos",
                                                       App.tr("appPhotos", App.languageCode),
                                                       text, path)
                    else
                        shade.addNotification("screenshot-" + Date.now(),
                                              "photos",
                                              App.tr("appPhotos", App.languageCode),
                                              text, path, shade.clockText)
                }
            })
        }
    }

    // strictly opaque backdrop
    Rectangle {
        anchors.fill: parent
        color: "#000000"

        MouseArea {
            anchors.fill: parent
            onClicked: shade.closeRequested()
        }
    }

    Flickable {
        id: flick
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: accentStrip.top
        contentWidth: width
        contentHeight: content.implicitHeight + 28
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: content
            x: 16
            y: 16
            width: flick.width - 32
            spacing: 12

            // ----------------------------------------------------- header
            Item {
                width: parent.width
                height: 56

                // Network signal bars + battery percentage.
                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 14

                    Item {
                        width: 26
                        height: 18
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !systemLauncher.airplaneMode

                        Repeater {
                            model: [6, 9, 12, 15]

                            Rectangle {
                                required property int index
                                required property int modelData
                                x: index * 6
                                width: 4
                                height: modelData
                                anchors.bottom: parent.bottom
                                color: "#FFFFFF"
                                opacity: systemLauncher.mobileDataEnabled
                                         && index < systemLauncher.cellularBars
                                         ? 1.0 : 0.3
                            }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: shade.batteryLevel + "%"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: systemLauncher.batteryCharging
                        text: "\u26A1"
                        color: Theme.accentColor
                        font.pixelSize: 12
                    }

                    // Crisp vector battery: white outline, right terminal and
                    // an inner charge bar sized to the current percentage.
                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 27
                        height: 14

                        Rectangle {
                            x: 0
                            y: 0
                            width: 24
                            height: 14
                            radius: 2
                            color: "transparent"
                            border.width: 1.5
                            border.color: "#FFFFFF"
                        }

                        Rectangle {
                            x: 25
                            y: 4
                            width: 2
                            height: 6
                            radius: 1
                            color: "#FFFFFF"
                        }

                        Rectangle {
                            x: 2
                            y: 2
                            width: 20 * Math.max(0, Math.min(100, shade.batteryLevel)) / 100
                            height: 10
                            radius: 1
                            color: "#FFFFFF"
                        }
                    }
                }

                // Compact power glyph in the corner.
                Item {
                    id: powerBtn
                    width: 36
                    height: 36
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: powerMouse.pressed ? 0.55
                             : (powerMouse.containsMouse ? 0.85 : 1.0)

                    Behavior on opacity { NumberAnimation { duration: 90 } }

                    MetroIcon {
                        anchors.centerIn: parent
                        name: "power"
                        color: "#FFFFFF"
                        size: 24
                    }

                    MouseArea {
                        id: powerMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: shade.powerRequested()
                    }
                }

                // Time and date, WP8.1 style, right aligned next to power.
                Column {
                    anchors.right: powerBtn.left
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Text {
                        anchors.right: parent.right
                        text: shade.clockText
                        color: "#FFFFFF"
                        font.family: Theme.fontFamilyLight
                        font.pixelSize: 26
                        font.weight: Font.Light
                    }

                    Text {
                        anchors.right: parent.right
                        text: shade.dateText
                        color: "#AAAAAA"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                    }
                }
            }

            // ----------------------------------------- expand / collapse
            Item {
                width: parent.width
                height: 28

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: App.tr("quickActions", App.languageCode)
                    color: "#FFFFFF"
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 17
                    font.weight: Font.Light
                }

                Item {
                    id: expandBtn
                    width: expandLabel.implicitWidth + 20
                    height: 24
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: expandMouse.pressed ? 0.6 : 1.0

                    Behavior on opacity { NumberAnimation { duration: 90 } }

                    Text {
                        id: expandLabel
                        anchors.centerIn: parent
                        text: shade.expanded
                              ? App.tr("actionCenterCollapse", App.languageCode)
                              : App.tr("actionCenterExpand", App.languageCode)
                        color: Theme.accentColor
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Bold
                    }

                    MouseArea {
                        id: expandMouse
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: shade.expanded = !shade.expanded
                    }
                }
            }

            // ----------------------------------------------- quick grid
            Grid {
                id: quickGrid
                // Four dense columns stretched across the full shade width.
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                columns: 4
                columnSpacing: 6
                rowSpacing: 6
                height: shade.expanded
                        ? shade.tileSize * 3 + 12
                        : shade.tileSize

                Behavior on height {
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                readonly property real cell: (width - 18) / 4

                Repeater {
                    model: shade.tiles

                    delegate: Rectangle {
                        id: tile
                        required property int index
                        required property var modelData

                        width: quickGrid.cell
                        height: shade.tileSize
                        visible: shade.expanded || index < 4
                        color: shade.tileActive(modelData.kind)
                               ? Theme.accentColor : "#262626"
                        scale: pointer.pressed ? 0.96 : 1.0

                        Behavior on color {
                            ColorAnimation { duration: 120 }
                        }
                        Behavior on scale {
                            NumberAnimation { duration: 90 }
                        }

                        // White vector icon, top-left corner.
                        MetroIcon {
                            x: 8
                            y: 8
                            name: tile.modelData.glyph !== undefined
                                  ? tile.modelData.glyph : ""
                            color: "#FFFFFF"
                            size: 22
                        }

                        // Caption, bottom-left corner.
                        Text {
                            x: 8
                            width: parent.width - 12
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 7
                            text: App.tr(tile.modelData.labelKey, App.languageCode)
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            lineHeight: 0.9
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        MouseArea {
                            id: pointer
                            anchors.fill: parent
                            hoverEnabled: true

                            onPressed: {
                                tileLongPress.stop()
                                tileLongPress.restart()
                            }
                            onReleased: {
                                tileLongPress.stop()
                                if (!tileLongPress.triggered)
                                    shade.perform(tile.modelData.kind)
                            }
                            onCanceled: tileLongPress.stop()

                            Timer {
                                id: tileLongPress
                                interval: 550
                                repeat: false
                                property bool triggered: false
                                onRunningChanged: if (running) triggered = false
                                onTriggered: {
                                    triggered = true
                                    shade.longPress(tile.modelData.kind)
                                }
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------ clear all
            Item {
                width: parent.width
                height: 26

                Item {
                    id: clearBtn
                    width: clearLabel.implicitWidth + 16
                    height: 24
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: clearMouse.pressed ? 0.6 : 1.0

                    Behavior on opacity { NumberAnimation { duration: 90 } }

                    Row {
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\u2715"
                            color: "#FFFFFF"
                            font.pixelSize: 11
                        }

                        Text {
                            id: clearLabel
                            anchors.verticalCenter: parent.verticalCenter
                            text: App.tr("actionCenterClearAll", App.languageCode).toUpperCase()
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.letterSpacing: 0.5
                        }
                    }

                    MouseArea {
                        id: clearMouse
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: shade.clearNotifications()
                    }
                }
            }

            // ------------------------------------------- notifications
            Column {
                width: parent.width
                spacing: 2

                Repeater {
                    model: shade.groupedNotifications

                    delegate: Column {
                        id: notificationGroup
                        required property var modelData

                        width: content.width
                        spacing: 2

                        // Application group header, WP8.1 style.
                        Item {
                            width: notificationGroup.width
                            height: 24

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 2
                                anchors.verticalCenter: parent.verticalCenter
                                text: notificationGroup.modelData.appName
                                color: Theme.accentColor
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Bold
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 2
                                anchors.verticalCenter: parent.verticalCenter
                                visible: notificationGroup.modelData.items.length > 1
                                text: notificationGroup.modelData.items.length
                                color: "#8A8A8A"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                            }
                        }

                        Repeater {
                            model: notificationGroup.modelData.items

                            delegate: Item {
                                id: notificationRow
                                required property int index
                                required property var modelData

                                width: content.width
                                height: 60

                                // Accent hint revealed while swiping right.
                                Rectangle {
                                    anchors.fill: parent
                                    color: Qt.rgba(Theme.accentColor.r, Theme.accentColor.g,
                                                   Theme.accentColor.b, 0.35)
                                    visible: notificationRow.x > 1
                                }

                                Rectangle {
                                    id: rowBody
                                    width: parent.width
                                    height: parent.height
                                    color: "#161616"
                                    x: 0

                                    Behavior on x {
                                        enabled: !rowDrag.active
                                        NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
                                    }

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        width: 3
                                        color: Theme.accentColor
                                    }

                                    Column {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 14
                                        anchors.right: timeLabel.left
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2

                                        Text {
                                            width: parent.width
                                            text: shade.notificationTitle(notificationRow.modelData)
                                            color: "#FFFFFF"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            font.weight: Font.Bold
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                        }

                                        Text {
                                            width: parent.width
                                            text: shade.notificationBody(notificationRow.modelData)
                                            color: "#B8B8B8"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                            visible: text.length > 0
                                        }
                                    }

                                    Text {
                                        id: timeLabel
                                        anchors.right: parent.right
                                        anchors.rightMargin: 12
                                        anchors.top: parent.top
                                        anchors.topMargin: 12
                                        text: notificationRow.modelData.time
                                        color: "#8A8A8A"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                    }

                                    DragHandler {
                                        id: rowDrag
                                        target: rowBody
                                        yAxis.enabled: false
                                        xAxis.enabled: true
                                        xAxis.minimum: 0
                                        xAxis.maximum: notificationRow.width

                                        onActiveChanged: {
                                            if (active)
                                                return
                                            if (rowBody.x > 90)
                                                shade.removeNotificationById(
                                                    notificationRow.modelData.id)
                                            else
                                                rowBody.x = 0
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    height: visible ? 40 : 0
                    verticalAlignment: Text.AlignVCenter
                    visible: shade.notifications.length === 0
                    text: App.tr("notifications", App.languageCode)
                    color: "#8A8A8A"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                }
            }
        }
    }

    // ------------------------------------------------ accent bottom strip
    Rectangle {
        id: accentStrip
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 28
        color: Theme.accentColor

        Rectangle {
            width: 46
            height: 3
            radius: 1.5
            color: "#FFFFFF"
            anchors.centerIn: parent
        }

        MouseArea {
            id: stripArea
            anchors.fill: parent

            property real pressY: 0

            onPressed: function(mouse) { pressY = mouse.y }
            onReleased: function(mouse) {
                if (pressY - mouse.y > 24)
                    shade.closeRequested()
                else
                    shade.closeRequested()
            }
        }

        DragHandler {
            id: stripDrag
            yAxis.enabled: true
            xAxis.enabled: false

            onActiveChanged: {
                if (active)
                    return
                if (stripDrag.translation.y < -24)
                    shade.closeRequested()
            }
        }
    }
}
