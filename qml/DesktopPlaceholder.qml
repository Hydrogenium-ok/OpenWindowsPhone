pragma ComponentBehavior: Bound
import QtQuick.Controls
import QtQuick
import QtMultimedia

MetroPage {
    id: shell

    property bool actionCenterOpen: false
    property bool taskManagerOpen: false
    property bool locked: false
    property bool dimmed: false

    // --- WP8.1 Turnstile -----------------------------------------------------
    //! Angle of the currently visible app window around the left screen edge.
    property real appTurnstileAngle: 0
    //! True while an app is folding away and the Start tiles are returning.
    property bool turnstileReturning: false
    //! "close" (Back) or "suspend" (Start key) once the return settles.
    property string turnstileAction: ""

    //! Mirrors the native power controller so the whole shell dims together.
    readonly property bool batterySaverActive: App.hasSystemLauncher()
                                               ? systemLauncher.batterySaver
                                               : App.batterySaver
    //! Background refresh work is suspended while power saving is active.
    readonly property bool backgroundUpdatesSuspended: batterySaverActive

    // The panel itself is rotated.  Down-scale 90/270 so the rotated surface
    // still fits inside the physical window instead of being clipped.
    rotation: App.orientationAngle
    transformOrigin: Item.Center
    scale: App.orientationAngle === 0 || width <= 0 || height <= 0
           ? 1.0 : Math.min(width, height) / Math.max(width, height)

    //! True while any app window is on screen. Tracked through activeApp(),
    //! which reads the visible flags of every app component.
    readonly property bool appOpen: shell.activeApp() !== null
    //! True whenever a surface covers the Start screen: an app window, the
    //! task switcher, the notification shade or the lock screen. The lower
    //! layers (StartScreen / AppListPage) are disabled while this holds, so
    //! no tap can ever leak through to a tile underneath.
    readonly property bool shellCovered: shell.appOpen || shell.taskManagerOpen
                                         || shell.actionCenterOpen || shell.locked
                                         || powerMenu.open

    // Global alarm state. The shell owns the ringing overlay so an alarm is
    // shown even while another app (or the lock screen) is open.
    property bool alarmActive: false
    property int alarmHour: 0
    property int alarmMinute: 0
    property string alarmLabel: ""
    property int alarmIndex: -1
    property string lastAlarmKey: ""

    focus: true

    // The OOBE wizard pushes this page as its final step; mark the setup as
    // complete once the desktop actually becomes visible.
    Component.onCompleted: {
        if (!App.oobeCompleted)
            Qt.callLater(App.completeOobe)
    }

    // Esc and the hardware/software Back key follow the same path as the
    // on-screen <- button. Ctrl+L toggles the lock screen.
    Keys.onPressed: function(event) {
        shell.noteActivity()

        // Hardware volume keys, mirrored on Alt+Up / Alt+Down for testing on a
        // regular PC keyboard. Every press reopens the overlay and resets its
        // auto-hide timer.
        if (event.key === Qt.Key_VolumeUp
                || (event.key === Qt.Key_Up
                    && (event.modifiers & Qt.AltModifier))) {
            volumeOverlay.adjustVolume(5)
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_VolumeDown
                || (event.key === Qt.Key_Down
                    && (event.modifiers & Qt.AltModifier))) {
            volumeOverlay.adjustVolume(-5)
            event.accepted = true
            return
        }

        // Power menu: Ctrl+Q or the dedicated PowerOff key. Esc closes it.
        if (powerMenu.open) {
            if (event.key === Qt.Key_Escape) {
                powerMenu.open = false
                event.accepted = true
            }
            return
        }
        if (((event.key === Qt.Key_Q)
                && (event.modifiers & Qt.ControlModifier))
                || event.key === Qt.Key_PowerOff) {
            if (!shell.alarmActive) {
                shell.actionCenterOpen = false
                powerMenu.open = true
                event.accepted = true
            }
            return
        }

        if (event.key === Qt.Key_L
                && (event.modifiers & Qt.ControlModifier)) {
            shell.toggleLock()
            event.accepted = true
            return
        }

        // Ctrl+R rotates the panel for testing; the lock always wins.
        if (event.key === Qt.Key_R
                && (event.modifiers & Qt.ControlModifier)) {
            App.rotateScreen()
            event.accepted = true
            return
        }

        if (shell.locked) {
            if (event.key === Qt.Key_Escape || event.key === Qt.Key_Return
                    || event.key === Qt.Key_Enter || event.key === Qt.Key_Up) {
                lockScreen.requestUnlock()
                event.accepted = true
            }
            return
        }

        if (event.key === Qt.Key_Back || event.key === Qt.Key_Escape) {
            shell.handleSystemBack()
            event.accepted = true
        }
    }

    // Resets the idle timer on any pointer or key activity. The watcher sits
    // above the apps but lets every event pass through, so it observes clicks,
    // drags, movement and wheel scrolling without stealing input from the UI.
    MouseArea {
        id: activityWatcher
        anchors.fill: parent
        z: 25
        acceptedButtons: Qt.AllButtons
        propagateComposedEvents: true
        hoverEnabled: true

        onPressed: function(mouse) {
            shell.noteActivity()
            mouse.accepted = false
        }
        onReleased: function(mouse) {
            mouse.accepted = false
        }
        onPositionChanged: function(mouse) {
            shell.noteActivity()
            mouse.accepted = false
        }
        onWheel: function(wheel) {
            shell.noteActivity()
            wheel.accepted = false
        }
    }

    // iio-sensor-proxy reports the physical accelerometer orientation.  While
    // rotation is locked this timer is off, so the panel cannot turn at all.
    Timer {
        id: orientationSensorTimer
        interval: 2000
        repeat: true
        running: !App.rotationLocked && App.hasSystemLauncher()
                 && !shell.backgroundUpdatesSuspended
        onTriggered: {
            const sensorAngle = systemLauncher.sensorOrientationAngle()
            if (sensorAngle >= 0)
                App.setOrientationAngle(sensorAngle)
        }
    }

    Timer {
        id: lockTimer
        interval: App.lockTimeout * 1000
        repeat: false
        running: App.lockTimeout > 0 && !shell.locked
        onTriggered: shell.lockNow()
    }

    // Ten seconds before the lock timeout the shell fades to black, then the
    // lock screen appears on top of the dimmed surface.
    Timer {
        id: dimTimer
        interval: Math.max(0, App.lockTimeout * 1000 - 10000)
        repeat: false
        running: App.lockTimeout > 0 && !shell.locked
        onTriggered: shell.dimmed = true
    }

    // ------------------------------------------------------- turnstile motion
    // The incoming app window unfolds around the left edge (OutCubic), while
    // the return uses InCubic so it accelerates away like a spring door.
    NumberAnimation {
        id: appEnterAnim
        target: shell
        property: "appTurnstileAngle"
        from: 85
        to: 0
        duration: 280
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: appLeaveAnim
        target: shell
        property: "appTurnstileAngle"
        from: 0
        to: 85
        duration: 280
        easing.type: Easing.InCubic
        onStopped: shell.finishTurnstileReturn()
    }

    Connections {
        target: App

        function onLockTimeoutChanged() {
            shell.noteActivity()
            if (App.lockTimeout <= 0)
                shell.dimmed = false
        }
    }

    function noteActivity() {
        if (shell.locked)
            return
        if (App.lockTimeout <= 0) {
            shell.dimmed = false
            return
        }
        shell.dimmed = false
        lockTimer.restart()
        dimTimer.restart()
    }

    function toggleLock() {
        if (shell.locked)
            lockScreen.requestUnlock()
        else
            shell.lockNow()
    }

    function lockNow() {
        shell.actionCenterOpen = false
        shell.dimmed = false
        shell.locked = true
    }

    function unlockNow() {
        shell.locked = false
        shell.dimmed = false
        shell.actionCenterOpen = false
        shell.closeActiveApp()
        desktopView.currentIndex = 0
        shell.noteActivity()
    }

    // -------------------------------------------------------------- alarms
    function pad2(value) {
        return value < 10 ? "0" + value : String(value)
    }

    function checkAlarms() {
        if (shell.alarmActive)
            return
        const now = new Date()
        const hour = now.getHours()
        const minute = now.getMinutes()
        const timeKey = shell.pad2(hour) + ":" + shell.pad2(minute)
        const alarms = App.clockAlarms || []
        for (let i = 0; i < alarms.length; ++i) {
            const alarm = alarms[i]
            if (alarm === null || alarm === undefined
                    || alarm.enabled !== true
                    || alarm.hour !== hour || alarm.minute !== minute)
                continue
            const key = i + "|" + timeKey
            if (key === shell.lastAlarmKey)
                continue
            shell.lastAlarmKey = key
            shell.alarmIndex = i
            shell.alarmHour = hour
            shell.alarmMinute = minute
            shell.alarmLabel = alarm.label !== undefined
                    && String(alarm.label).length > 0
                    ? String(alarm.label)
                    : App.tr("clockAlarm", App.languageCode)
            shell.alarmActive = true
            if (App.hasSystemLauncher())
                systemLauncher.pushNotification("clock",
                                                App.tr("appAlarms", App.languageCode),
                                                shell.alarmLabel,
                                                shell.pad2(hour) + ":"
                                                + shell.pad2(minute))
            alarmSound.play()
            return
        }
    }

    function dismissAlarm() {
        const alarms = App.clockAlarms.slice()
        if (shell.alarmIndex >= 0 && shell.alarmIndex < alarms.length) {
            const old = alarms[shell.alarmIndex]
            alarms[shell.alarmIndex] = {
                "hour": old.hour,
                "minute": old.minute,
                "enabled": false,
                "label": old.label !== undefined ? old.label : ""
            }
            App.clockAlarms = alarms
        }
        shell.stopAlarm()
    }

    function snoozeAlarm() {
        const alarms = App.clockAlarms.slice()
        if (shell.alarmIndex < 0 || shell.alarmIndex >= alarms.length) {
            shell.stopAlarm()
            return
        }
        const target = new Date(Date.now() + 5 * 60 * 1000)
        const old = alarms[shell.alarmIndex]
        alarms[shell.alarmIndex] = {
            "hour": target.getHours(),
            "minute": target.getMinutes(),
            "enabled": true,
            "label": old.label !== undefined ? old.label : ""
        }
        App.clockAlarms = alarms
        shell.stopAlarm()
    }

    function stopAlarm() {
        shell.alarmActive = false
        alarmSound.stop()
    }

    Timer {
        interval: 1000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: shell.checkAlarms()
    }

    SoundEffect {
        id: alarmSound
        source: "../assets/sounds/alarm.wav"
        loops: SoundEffect.Infinite
        volume: 1.0
    }

    // ----------------------------------------------------------------- status bar
    StatusBar {
        id: statusBar
        z: 20
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        onOpenActionCenter: shell.actionCenterOpen = true
    }

    // Unread notification counter, centred in the status bar.  It mirrors the
    // real ActionCenter model and disappears as soon as the shade is opened.
    Rectangle {
        id: notificationBadge
        z: 21
        visible: actionCenter.unreadCount > 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 2
        height: 18
        width: Math.max(18, badgeLabel.implicitWidth + 10)
        radius: 9
        color: Theme.accentColor

        Text {
            id: badgeLabel
            anchors.centerIn: parent
            text: actionCenter.unreadCount > 99
                  ? "99+" : String(actionCenter.unreadCount)
            color: "#FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.weight: Font.Bold
        }
    }

    // WP8.1 style task switcher gesture: pull down just below the status bar.
    // The strip starts at statusBar.bottom, so the status bar itself keeps
    // its own action-center gesture untouched.
    MouseArea {
        id: taskGestureArea
        z: 30
        anchors.top: statusBar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 44
        enabled: !shell.locked && !shell.alarmActive && !shell.taskManagerOpen
        property real startY: 0
        property bool triggered: false

        // Compact grey pull-tab centred just below the status bar. Tap it or
        // pull it down to open the running-apps task manager.
        Rectangle {
            id: taskPocket
            z: 25
            width: 44
            height: 5
            radius: 2.5
            color: "#66FFFFFF"
            visible: taskGestureArea.enabled
            anchors.top: parent.top
            anchors.topMargin: 3
            anchors.horizontalCenter: parent.horizontalCenter

            MouseArea {
                id: taskPocketArea
                anchors.fill: parent
                anchors.margins: -8
                property real pressY: 0
                property bool dragged: false

                onPressed: function(mouse) {
                    pressY = mouse.y
                    dragged = false
                    shell.noteActivity()
                }
                onPositionChanged: function(mouse) {
                    if (!pressed || dragged)
                        return
                    if (mouse.y - pressY > 24) {
                        dragged = true
                        shell.openTaskManager()
                    }
                }
                onReleased: {
                    if (!dragged)
                        shell.openTaskManager()
                }
            }
        }

        onPressed: function(mouse) {
            startY = mouse.y
            triggered = false
            shell.noteActivity()
        }
        onPositionChanged: function(mouse) {
            if (!pressed || triggered)
                return
            if (mouse.y - startY > 32) {
                triggered = true
                shell.openTaskManager()
            }
        }
        onReleased: triggered = false
    }

    // -------------------------------------------------------- start screen / apps
    SwipeView {
        id: desktopView
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        currentIndex: 0
        // While tiles are being edited/resized a horizontal drag must resize
        // the tile instead of paging to AppListPage.
        interactive: !startPage.editMode

        StartScreen {
            id: startPage
            topPadding: statusBar.height
            // Never accept input while something is layered above the shell.
            enabled: !shell.shellCovered
            onLaunchRequested: function(info) { shell.launchWithFlip(info) }
        }

        AppListPage {
            id: appListPage
            topPadding: statusBar.height
            enabled: !shell.shellCovered
            onOpenApp: function(appId) {
                const entry = App.appById(String(appId))
                shell.launchWithFlip({
                    "appId": String(appId),
                    "name": entry !== null ? App.tr(entry.nameKey)
                                           : App.appName(String(appId)),
                    "icon": entry !== null ? entry.icon : "",
                    "command": entry !== null && entry.command !== undefined
                               ? entry.command : "",
                    "kind": "builtin"
                })
            }
        }

        // The list rows fold away on launch and stay folded while the app is
        // open. Once the shell returns to the Start page, restore them for the
        // next visit to the application list.
    }

    Connections {
        target: desktopView
        function onCurrentIndexChanged() {
            if (desktopView.currentIndex === 0) {
                appListPage.snapTurnstile()
                // Settle any interrupted tile cascade when Start becomes
                // visible again, unless a return animation is still playing.
                if (!shell.turnstileReturning)
                    startPage.resetTurnstile()
            }
        }
    }

    // Opaque input shield for the open application window. Every app window is
    // declared after this item, so it sits directly below them but above the
    // Start screen. Its MouseArea swallows any tap that misses an app control,
    // guaranteeing that it can never fall through to the tiles below.
    Rectangle {
        id: appBackdrop
        anchors.fill: parent
        color: "#000000"
        // Stay transparent while the app is folded sideways so the tile
        // cascade underneath remains visible during the Turnstile.
        visible: shell.appOpen && Math.abs(shell.appTurnstileAngle) < 0.5

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            preventStealing: true
        }
    }

    // -------------------------------------------------------- bottom navigation
    SystemNavBar {
        id: navBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        onBack: {
            shell.handleSystemBack()
        }
        onBackLongPressed: {
            shell.openTaskManager()
        }
        onStart: {
            // The Start/Home key always returns to StartScreen, no matter
            // which app (or sub-page such as Mail's reader/composer) is open.
            // The current app is suspended, not destroyed, so the task
            // manager can bring it back with its state intact.
            shell.actionCenterOpen = false
            if (shell.taskManagerOpen)
                taskManager.hide()
            // Settings must always leave the screen on Home; closing (rather
            // than suspending) also clears any open Settings sub-page.
            if (settingsApp.visible)
                shell.closeActiveAppWithTurnstile("close")
            else
                shell.closeActiveAppWithTurnstile("suspend")
            desktopView.currentIndex = 0
            startPage.scrollToTop()
        }
        onSearch: {
            shell.actionCenterOpen = false
            shell.closeActiveApp()
            desktopView.currentIndex = 1
            Qt.callLater(appListPage.focusSearch)
        }
    }

    // --------------------------------------------------------- action center shade
    ActionCenter {
        id: actionCenter
        open: shell.actionCenterOpen
        onCloseRequested: shell.actionCenterOpen = false
        onOpenSettings: function(page) { shell.openSettingsPage(page) }
        onLockRequested: shell.lockNow()
        onPowerRequested: {
            shell.actionCenterOpen = false
            powerMenu.open = true
        }
    }

    // ------------------------------------------------------- volume overlay
    VolumeOverlay {
        id: volumeOverlay
        anchors.fill: parent
    }

    // ---------------------------------------------------- notification toast
    NotificationToast {
        id: notificationToast
        onActivated: function(appId, notificationId) {
            actionCenter.removeNotificationById(notificationId)
            if (String(appId).length > 0)
                shell.openApp(String(appId))
        }
    }

    Connections {
        target: typeof systemLauncher !== "undefined" ? systemLauncher : null

        function onInstalledAppsChanged() {
            appListPage.refreshAndroidApps()
        }

        function onNotificationReceived(id, appId, appName, title, body, timeStr) {
            // The single notification bus feeds both the Action Center and
            // the transient WP8.1 banner.  Quiet hours keeps the list entry
            // but suppresses the top-of-screen toast.
            actionCenter.addNotification(id, appId, appName, title, body, timeStr)
            App.recordTileNotification(appId, appName, title, body)
            if (!App.quietHours) {
                notificationToast.enqueue({
                    "notificationId": id,
                    "appId": appId,
                    "appName": appName,
                    "title": title,
                    "body": body,
                    "time": timeStr
                })
            }
        }
    }

    // ------------------------------------------------------- night light
    // Warm amber screen filter, WP8.1 "night light" style. Purely visual:
    // it never intercepts input.
    Rectangle {
        id: nightLight
        anchors.fill: parent
        z: 150
        color: "#33FF8C00"
        visible: App.nightLightEnabled
        enabled: false
    }

    // --------------------------------------------------------- flashlight
    // Full-brightness white screen; tap anywhere to turn it off.
    Rectangle {
        id: flashlight
        anchors.fill: parent
        z: 170
        color: "#FFFFFF"
        visible: App.flashlightEnabled

        Text {
            anchors.centerIn: parent
            width: parent.width - 64
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: App.tr("flashlightHint", App.languageCode)
            color: "#99000000"
            font.family: Theme.fontFamily
            font.pixelSize: 15
        }

        MouseArea {
            anchors.fill: parent
            onClicked: App.flashlightEnabled = false
        }
    }

    // --------------------------------------------------- battery saver dim
    // Real power saving also lowers the perceived backlight: a soft 15% black
    // veil over the whole panel.  It never intercepts input.
    Rectangle {
        id: batterySaverDim
        anchors.fill: parent
        z: 160
        color: "#000000"
        opacity: shell.batterySaverActive ? 0.15 : 0
        visible: opacity > 0.001
        enabled: false

        Behavior on opacity {
            NumberAnimation { duration: 320; easing.type: Easing.InOutQuad }
        }
    }

    // ----------------------------------------------------------- power menu
    PowerMenuOverlay {
        id: powerMenu
        open: false
        onCloseRequested: powerMenu.open = false
    }

    // --------------------------------------------------------- settings app
    SettingsApp {
        id: settingsApp
        transform: Rotation {
            origin.x: 0
            origin.y: settingsApp.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: shell.appTurnstileAngle
        }
        topPadding: statusBar.height
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        visible: false
        onCloseRequested: {
            settingsApp.visible = false
            desktopView.currentIndex = 0
        }
        onRestartOobeRequested: {
            settingsApp.visible = false
            shell.actionCenterOpen = false
            shell.locked = false
            // Main.qml watches App.oobeCompleted and swaps the Loader back
            // to the setup wizard as soon as the flag is cleared.
            Qt.callLater(App.reset)
        }
        onLockRequested: shell.lockNow()
        onOpenApplicationRequested: function(appId) {
            settingsApp.visible = false
            shell.openApp(appId)
        }
    }

    AppStub {
        id: appStub
        transform: Rotation {
            origin.x: 0
            origin.y: appStub.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: shell.appTurnstileAngle
        }
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        visible: false
        onClosed: {
            appStub.visible = false
            desktopView.currentIndex = 0
        }
    }

    // ----------------------------------------------------------------- phone
    PhoneApp {
        id: phoneApp
        transform: Rotation {
            origin.x: 0
            origin.y: phoneApp.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: shell.appTurnstileAngle
        }
        topPadding: statusBar.height
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        visible: false
    }

    // ---------------------------------------------------------------- weather
    WeatherApp {
        id: weatherApp
        transform: Rotation {
            origin.x: 0
            origin.y: weatherApp.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: shell.appTurnstileAngle
        }
        topPadding: statusBar.height
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        visible: false
    }

    // ------------------------------------------------------------------ music
    MusicApp {
        id: musicApp
        transform: Rotation {
            origin.x: 0
            origin.y: musicApp.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: shell.appTurnstileAngle
        }
        topPadding: statusBar.height
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        clip: true
        visible: false
    }

    // ------------------------------------------------------------------ clock
    ClockApp {
        id: clockApp
        transform: Rotation {
            origin.x: 0
            origin.y: clockApp.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: shell.appTurnstileAngle
        }
        topPadding: statusBar.height
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        visible: false
    }

    // ------------------------------------------------------------------ maps
    MapsApp {
        id: mapsApp
        transform: Rotation {
            origin.x: 0
            origin.y: mapsApp.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: shell.appTurnstileAngle
        }
        topPadding: statusBar.height
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        visible: false
    }

    // ------------------------------------------------------------ calculator
    CalculatorApp {
        id: calculatorApp
        transform: Rotation {
            origin.x: 0
            origin.y: calculatorApp.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: shell.appTurnstileAngle
        }
        topPadding: statusBar.height
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        visible: false
    }

    // ---------------------------------------------------------------- browser
    BrowserApp {
        id: browserApp
        transform: Rotation {
            origin.x: 0
            origin.y: browserApp.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: shell.appTurnstileAngle
        }
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        // Follow the keyboard as it slides in: its visible height is the
        // full height minus the current slide offset. Binding to the animated
        // offset keeps the address bar moving smoothly in sync.
        keyboardInset: virtualKeyboard.visible
                       ? Math.max(0, virtualKeyboard.height - virtualKeyboard.slideOffset)
                       : 0
        visible: false
    }

    // ------------------------------------------------------------------ store
    StoreApp {
        id: storeApp
        onInstalledAppRegistered: function(appId) {
            Qt.callLater(appListPage.refreshAndroidApps)
        }
        transform: Rotation {
            origin.x: 0
            origin.y: storeApp.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: shell.appTurnstileAngle
        }
        topPadding: statusBar.height
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        clip: true
        visible: false
    }

    // --------------------------------------------------------------- terminal
    TerminalApp {
        id: terminalApp
        transform: Rotation {
            origin.x: 0
            origin.y: terminalApp.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: shell.appTurnstileAngle
        }
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        // Lift the input bar over the virtual keyboard while it slides in, so
        // the command field and quick keys always sit above the top key row.
        bottomMargin: virtualKeyboard.visible
                      ? Math.max(0, virtualKeyboard.height - virtualKeyboard.slideOffset)
                      : 0
        visible: false
    }

    // ----------------------------------------------------------------- photos
    PhotosApp {
        id: photosApp
        transform: Rotation {
            origin.x: 0
            origin.y: photosApp.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: shell.appTurnstileAngle
        }
        topPadding: statusBar.height
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        visible: false
    }

    // ------------------------------------------------------------------ files
    FilesApp {
        id: filesApp
        transform: Rotation {
            origin.x: 0
            origin.y: filesApp.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: shell.appTurnstileAngle
        }
        topPadding: statusBar.height
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        visible: false
    }

    // ------------------------------------------------------------------- mail
    MailApp {
        id: mailApp
        transform: Rotation {
            origin.x: 0
            origin.y: mailApp.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: shell.appTurnstileAngle
        }
        topPadding: statusBar.height
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        visible: false
    }

    // ----------------------------------------------------------------- camera
    CameraApp {
        id: cameraApp
        transform: Rotation {
            origin.x: 0
            origin.y: cameraApp.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: shell.appTurnstileAngle
        }
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        visible: false
        onOpenPhotos: {
            cameraApp.visible = false
            photosApp.refreshLibrary()
            photosApp.visible = true
        }
    }

    // -------------------------------------------------- task manager overlay
    Rectangle {
        id: taskManager
        anchors.fill: parent
        z: 90
        color: "#F2000000"
        opacity: 0
        visible: opacity > 0.001

        Behavior on opacity {
            NumberAnimation {
                duration: 200
                easing.type: Easing.InOutQuad
            }
        }

        function show() {
            shell.taskManagerOpen = true
            taskManager.opacity = 1
        }

        function hide() {
            shell.taskManagerOpen = false
            taskManager.opacity = 0
        }

        // Tapping the dimmed background dismisses the carousel.
        MouseArea {
            anchors.fill: parent
            onClicked: taskManager.hide()
        }

        Text {
            id: taskManagerTitle
            anchors.top: parent.top
            anchors.topMargin: statusBar.height + 18
            anchors.left: parent.left
            anchors.right: parent.right
            horizontalAlignment: Text.AlignHCenter
            text: App.tr("runningApps", App.languageCode)
            color: "#FFFFFF"
            font.family: Theme.fontFamilyLight
            font.pixelSize: 30
            font.weight: Font.Light
        }

        Text {
            anchors.centerIn: parent
            width: parent.width - 48
            horizontalAlignment: Text.AlignHCenter
            text: App.tr("noRunningApps", App.languageCode)
            color: "#99FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 18
            visible: App.runningApps.length === 0
        }

        ListView {
            id: taskList
            anchors.top: taskManagerTitle.bottom
            anchors.topMargin: 18
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: closeAllButton.top
            anchors.bottomMargin: 16
            orientation: ListView.Horizontal
            spacing: 16
            clip: true
            snapMode: ListView.SnapToItem
            boundsBehavior: Flickable.StopAtBounds
            model: App.runningApps

            delegate: Item {
                id: cardSlot
                required property var modelData

                width: Math.min(taskManager.width * 0.72, 380)
                height: taskList.height

                Item {
                    id: taskCard
                    width: parent.width
                    height: Math.min(parent.height - 24, 520)
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 12

                    Behavior on y {
                        enabled: !cardDrag.active
                        NumberAnimation {
                            duration: 160
                            easing.type: Easing.OutQuad
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: "#FF161616"
                        border.width: 2
                        border.color: "#33FFFFFF"
                    }

                    Text {
                        id: cardTitle
                        anchors.top: parent.top
                        anchors.topMargin: 14
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.right: cardClose.left
                        anchors.rightMargin: 8
                        text: cardSlot.modelData.name
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 18
                        elide: Text.ElideRight
                    }

                    // Lightweight live preview: the accent-tinted app surface
                    // with its icon, matching the WP8.1 task card language.
                    Rectangle {
                        id: cardPreview
                        anchors.top: cardTitle.bottom
                        anchors.topMargin: 12
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        anchors.bottomMargin: 12
                        color: Qt.rgba(Theme.accentColor.r, Theme.accentColor.g,
                                       Theme.accentColor.b, 0.28)

                        Image {
                            anchors.centerIn: parent
                            width: Math.min(parent.width, parent.height) * 0.42
                            height: width
                            source: cardSlot.modelData.icon
                                    && String(cardSlot.modelData.icon).length > 0
                                    ? cardSlot.modelData.icon
                                    : "../assets/icons/browser.svg"
                            fillMode: Image.PreserveAspectFit
                            sourceSize.width: 128
                            sourceSize.height: 128
                        }
                    }

                    Rectangle {
                        id: cardClose
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 8
                        width: 34
                        height: 34
                        color: cardCloseArea.pressed ? "#44FFFFFF" : "transparent"
                        z: 2

                        Text {
                            anchors.centerIn: parent
                            text: "×"
                            color: "#FFFFFF"
                            font.pixelSize: 24
                        }

                        MouseArea {
                            id: cardCloseArea
                            anchors.fill: parent
                            onClicked: shell.closeRunningApp(cardSlot.modelData.id)
                        }
                    }

                    MouseArea {
                        id: cardTapArea
                        anchors.fill: parent
                        onClicked: shell.resumeRunningApp(cardSlot.modelData.id)
                    }

                    // Swipe a card up or down to dismiss that application.
                    DragHandler {
                        id: cardDrag
                        target: taskCard
                        xAxis.enabled: false
                        yAxis.enabled: true

                        onActiveChanged: {
                            if (active)
                                return
                            if (Math.abs(taskCard.y) > 90)
                                shell.closeRunningApp(cardSlot.modelData.id)
                            else
                                taskCard.y = 12
                        }
                    }
                }
            }
        }

        Rectangle {
            id: closeAllButton
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 24
            width: Math.min(parent.width - 48, 360)
            height: 64
            color: closeAllArea.pressed
                   ? Qt.darker(Theme.accentColor, 1.2) : Theme.accentColor

            Text {
                anchors.centerIn: parent
                width: parent.width - 24
                horizontalAlignment: Text.AlignHCenter
                text: App.tr("closeAll", App.languageCode)
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 19
                font.weight: Font.Bold
            }

            MouseArea {
                id: closeAllArea
                anchors.fill: parent
                onClicked: shell.closeAllRunningApps()
            }
        }
    }

    // ------------------------------------------------------------ dim / lock
    Rectangle {
        id: dimOverlay
        anchors.fill: parent
        z: 5
        color: "#000000"
        opacity: shell.dimmed && !shell.locked ? 0.72 : 0
        visible: opacity > 0.001

        Behavior on opacity {
            NumberAnimation {
                duration: 900
                easing.type: Easing.InOutQuad
            }
        }
    }

    LockScreen {
        id: lockScreen
        z: 100
        anchors.fill: parent
        active: shell.locked
        onUnlocked: shell.unlockNow()
    }

    // WP8.1 touch keyboard. It slides in above the navigation bar whenever a
    // TextInput / TextField / TextEdit owns the focus.
    VirtualKeyboard {
        id: virtualKeyboard
        z: 90
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: navBar.top
        active: !shell.locked && !shell.alarmActive
    }

    // -------------------------------------------------------- ringing alarm
    // Sits above every other surface (including the lock screen) so the alarm
    // cannot be missed. Windows Phone 8.1 style: huge time, pulsing accent
    // ring and two large Metro action buttons.
    Rectangle {
        id: alarmOverlay
        anchors.fill: parent
        z: 100
        color: "#000000"
        visible: shell.alarmActive

        MouseArea {
            anchors.fill: parent
        }

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop {
                    position: 0.0
                    color: Qt.rgba(App.accentColor.r, App.accentColor.g,
                                   App.accentColor.b, 0.35)
                }
                GradientStop { position: 0.55; color: "#000000" }
                GradientStop { position: 1.0; color: "#000000" }
            }
        }

        Column {
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 520)
            spacing: 18

            Item {
                width: parent.width
                height: 190

                Rectangle {
                    id: pulseRing
                    anchors.centerIn: parent
                    width: 170
                    height: 170
                    radius: 85
                    color: "transparent"
                    border.width: 3
                    border.color: App.accentColor
                    opacity: 0.15

                    SequentialAnimation on opacity {
                        running: shell.alarmActive
                        loops: Animation.Infinite
                        NumberAnimation {
                            from: 0.15; to: 0.8; duration: 900
                            easing.type: Easing.InOutQuad
                        }
                        NumberAnimation {
                            from: 0.8; to: 0.15; duration: 900
                            easing.type: Easing.InOutQuad
                        }
                    }
                }

                // Strict Metro-style vector alarm clock (no emoji): two
                // bells and feet around a white round face with hands, all
                // drawn from QML primitives.
                Item {
                    anchors.centerIn: parent
                    width: 112
                    height: 118

                    // Bells / ringing ears.
                    Rectangle {
                        x: 2; y: 14
                        width: 34; height: 13
                        radius: 6.5
                        color: "#FFFFFF"
                        rotation: -34
                        transformOrigin: Item.Center
                    }
                    Rectangle {
                        x: 76; y: 14
                        width: 34; height: 13
                        radius: 6.5
                        color: "#FFFFFF"
                        rotation: 34
                        transformOrigin: Item.Center
                    }

                    // Feet.
                    Rectangle {
                        x: 18; y: 98
                        width: 10; height: 18
                        radius: 5
                        color: "#FFFFFF"
                        rotation: -20
                        transformOrigin: Item.Center
                    }
                    Rectangle {
                        x: 84; y: 98
                        width: 10; height: 18
                        radius: 5
                        color: "#FFFFFF"
                        rotation: 20
                        transformOrigin: Item.Center
                    }

                    // Round white clock face.
                    Rectangle {
                        id: alarmFace
                        x: 16; y: 22
                        width: 80
                        height: 80
                        radius: 40
                        color: "#FFFFFF"

                        // Hour hand.
                        Rectangle {
                            width: 5
                            height: 24
                            radius: 2.5
                            color: "#111111"
                            x: alarmFace.width / 2 - width / 2
                            y: alarmFace.height / 2 - height
                            transform: Rotation {
                                origin.x: 2.5
                                origin.y: 24
                                angle: 38
                            }
                        }

                        // Minute hand.
                        Rectangle {
                            width: 5
                            height: 32
                            radius: 2.5
                            color: "#111111"
                            x: alarmFace.width / 2 - width / 2
                            y: alarmFace.height / 2 - height
                            transform: Rotation {
                                origin.x: 2.5
                                origin.y: 32
                                angle: 122
                            }
                        }

                        // Centre pin.
                        Rectangle {
                            width: 10
                            height: 10
                            radius: 5
                            color: "#111111"
                            anchors.centerIn: parent
                        }
                    }
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: shell.pad2(shell.alarmHour) + ":"
                      + shell.pad2(shell.alarmMinute)
                color: "#FFFFFF"
                font.family: Theme.fontFamilyLight
                font.pixelSize: 104
                font.weight: Font.Light
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: shell.alarmLabel
                color: "#D9FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 26
                elide: Text.ElideRight
            }

            Row {
                width: parent.width
                spacing: 12

                Rectangle {
                    width: (parent.width - 12) / 2
                    height: 76
                    color: snoozeAlarmArea.pressed
                           ? Qt.darker(App.accentColor, 1.25)
                           : App.accentColor

                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 20
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: App.tr("clockAlarmSnooze", App.languageCode)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 17
                        font.weight: Font.Bold
                    }

                    MouseArea {
                        id: snoozeAlarmArea
                        anchors.fill: parent
                        onClicked: shell.snoozeAlarm()
                    }
                }

                Rectangle {
                    width: (parent.width - 12) / 2
                    height: 76
                    color: dismissAlarmArea.pressed ? "#33FFFFFF" : "#111111"
                    border.width: 2
                    border.color: "#FFFFFF"

                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 20
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: App.tr("clockAlarmDismiss", App.languageCode)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 17
                        font.weight: Font.Bold
                    }

                    MouseArea {
                        id: dismissAlarmArea
                        anchors.fill: parent
                        onClicked: shell.dismissAlarm()
                    }
                }
            }
        }
    }

    function activeApp() {
        if (phoneApp.visible)
            return phoneApp
        if (weatherApp.visible)
            return weatherApp
        if (musicApp.visible)
            return musicApp
        if (clockApp.visible)
            return clockApp
        if (mapsApp.visible)
            return mapsApp
        if (calculatorApp.visible)
            return calculatorApp
        if (storeApp.visible)
            return storeApp
        if (browserApp.visible)
            return browserApp
        if (terminalApp.visible)
            return terminalApp
        if (cameraApp.visible)
            return cameraApp
        if (photosApp.visible)
            return photosApp
        if (filesApp.visible)
            return filesApp
        if (mailApp.visible)
            return mailApp
        if (settingsApp.visible)
            return settingsApp
        if (appStub.visible)
            return appStub
        return null
    }

    function appIdFor(component) {
        if (component === phoneApp) return "phone"
        if (component === weatherApp) return "weather"
        if (component === musicApp) return "music"
        if (component === clockApp) return "clock"
        if (component === mapsApp) return "maps"
        if (component === calculatorApp) return "calculator"
        if (component === storeApp) return "store"
        if (component === browserApp) return "browser"
        if (component === terminalApp) return "terminal"
        if (component === cameraApp) return "camera"
        if (component === photosApp) return "photos"
        if (component === filesApp) return "files"
        if (component === mailApp) return "mail"
        if (component === settingsApp) return "settings"
        if (component === appStub) return "stub"
        return ""
    }

    function appComponent(appId) {
        switch (String(appId)) {
        case "phone": return phoneApp
        case "weather": return weatherApp
        case "music": return musicApp
        case "clock": return clockApp
        case "maps": return mapsApp
        case "calculator": return calculatorApp
        case "store": return storeApp
        case "browser":
        case "firefox":
        case "microsoftEdge": return browserApp
        case "terminal": return terminalApp
        case "camera": return cameraApp
        case "photos": return photosApp
        case "files": return filesApp
        case "mail": return mailApp
        case "settings": return settingsApp
        case "stub": return appStub
        }
        return null
    }

    function registerRunningApp(appId) {
        const id = String(appId)
        if (id === "stub") {
            App.registerRunningApp({
                "id": "stub",
                "name": appStub.appName,
                "icon": "",
                "command": appStub.command
            })
            return
        }
        const entry = App.appById(id)
        if (entry === null)
            return
        App.registerRunningApp({
            "id": id,
            "name": App.tr(entry.nameKey),
            "icon": entry.icon,
            "command": entry.command !== undefined ? entry.command : ""
        })
    }

    function closeAppById(appId) {
        const id = String(appId)
        if (id === "phone")
            phoneApp.endCall()
        if (id === "photos")
            photosApp.closeViewer()
        const component = shell.appComponent(id)
        if (component !== null)
            component.visible = false
        App.removeRunningApp(id)
    }

    //! Back button: destroy the current app and forget its task card.
    function closeActiveApp() {
        const app = shell.activeApp()
        if (app !== null) {
            const id = shell.appIdFor(app)
            if (id.length > 0)
                shell.closeAppById(id)
            else
                app.visible = false
        }
        desktopView.currentIndex = 0
        if (typeof startPage.resetTurnstile === "function")
            startPage.resetTurnstile()
    }

    //! Start button: keep the app alive in the task manager.
    function suspendActiveApp() {
        const app = shell.activeApp()
        if (app !== null) {
            const id = shell.appIdFor(app)
            if (id.length > 0)
                shell.registerRunningApp(id)
            app.visible = false
        }
        desktopView.currentIndex = 0
    }

    //! Fold the app away around the left edge while the Start tiles cascade
    //! back in. The real close/suspend happens once the animation settles.
    function closeActiveAppWithTurnstile(mode) {
        if (shell.turnstileReturning) {
            // A stale animation must never leave an app (Settings in
            // particular) stuck on screen. Settle it immediately.
            shell.turnstileReturning = false
            shell.turnstileAction = ""
            appLeaveAnim.stop()
            shell.appTurnstileAngle = 0
            if (mode === "suspend")
                shell.suspendActiveApp()
            else
                shell.closeActiveApp()
            return
        }
        if (shell.activeApp() === null) {
            if (mode === "suspend")
                shell.suspendActiveApp()
            else
                shell.closeActiveApp()
            return
        }
        shell.turnstileReturning = true
        shell.turnstileAction = mode
        startPage.turnstileIn()
        appLeaveAnim.restart()
    }

    function finishTurnstileReturn() {
        if (!shell.turnstileReturning)
            return
        shell.turnstileReturning = false
        shell.appTurnstileAngle = 0
        const action = shell.turnstileAction
        shell.turnstileAction = ""
        if (action === "suspend")
            shell.suspendActiveApp()
        else
            shell.closeActiveApp()
        if (typeof startPage.resetTurnstile === "function")
            startPage.resetTurnstile()
    }

    //! Snap every shell surface back to a clean Start state: no residual app
    //! fold angle, no pending tile cascade and a freshly aligned wallpaper.
    function resetStartSurface() {
        shell.turnstileReturning = false
        shell.turnstileAction = ""
        appEnterAnim.stop()
        appLeaveAnim.stop()
        shell.appTurnstileAngle = 0
        desktopView.currentIndex = 0
        if (typeof startPage.resetTurnstile === "function")
            startPage.resetTurnstile()
    }

    function openTaskManager() {
        if (shell.locked || shell.alarmActive)
            return
        if (shell.taskManagerOpen) {
            taskManager.hide()
            return
        }
        shell.actionCenterOpen = false
        const app = shell.activeApp()
        if (app !== null) {
            const id = shell.appIdFor(app)
            if (id.length > 0)
                shell.registerRunningApp(id)
            app.visible = false
        }
        desktopView.currentIndex = 0
        taskManager.show()
    }

    function resumeRunningApp(appId) {
        taskManager.hide()
        const id = String(appId)
        if (id === "stub") {
            appStub.visible = true
            return
        }
        shell.showApp(id)
    }

    function closeRunningApp(appId) {
        const id = String(appId)
        if (id.indexOf("waydroid:") === 0) {
            if (App.hasSystemLauncher())
                systemLauncher.stopWaydroidApp(id.slice(9))
            App.removeRunningApp(id)
            return
        }
        const app = shell.activeApp()
        if (app !== null && shell.appIdFor(app) === id)
            shell.closeAppById(id)
        else {
            const component = shell.appComponent(id)
            if (component !== null)
                component.visible = false
            App.removeRunningApp(id)
        }
    }

    function closeAllRunningApps() {
        const list = App.runningApps.slice()
        for (let i = 0; i < list.length; ++i) {
            const itemId = String(list[i].id)
            if (itemId.indexOf("waydroid:") === 0) {
                if (App.hasSystemLauncher())
                    systemLauncher.stopWaydroidApp(itemId.slice(9))
            } else {
                shell.closeAppById(itemId)
            }
        }
        if (shell.activeApp() !== null)
            shell.closeActiveApp()
        App.clearRunningApps()
        taskManager.hide()
        shell.resetStartSurface()
        startPage.scrollToTop()
    }

    //! Resolve a tile launch request after the flip splash has settled.
    function performLaunch(info) {
        if (info === null || info === undefined)
            return
        App.clearTileNotification(info.id, info.name)
        const kind = String(info.kind)
        if (kind === "native") {
            if (App.hasSystemLauncher()) {
                systemLauncher.launchApp(String(info.appId))
                return
            }
            shell.showStub(info.name, info.command)
            return
        }
        if (kind === "pinned") {
            const pinnedKind = String(info.pinnedKind)
            if (pinnedKind === "android") {
                const pkg = String(info.exec || info.appId)
                if (App.hasSystemLauncher()) {
                    App.registerRunningApp({
                        "id": "waydroid:" + pkg,
                        "name": String(info.name || pkg),
                        "icon": String(info.icon || ""),
                        "command": pkg
                    })
                    systemLauncher.launchWaydroidApp(pkg)
                } else
                    shell.showStub(info.name, "waydroid app launch " + pkg)
                return
            }
            if (pinnedKind === "desktop") {
                if (App.hasSystemLauncher())
                    systemLauncher.launchCommand(String(info.exec))
                else
                    shell.showStub(info.name, info.command)
                return
            }
            if (String(info.appId) === "waydroid") {
                if (App.hasSystemLauncher())
                    systemLauncher.launchApp(String(info.appId))
                else
                    shell.showStub(info.name, info.command)
                return
            }
            shell.openApp(String(info.appId))
            return
        }
        if (kind === "stub") {
            shell.showStub(info.name, info.command)
            return
        }
        shell.openApp(info.appId)
    }

    function showStub(name, command) {
        appStub.appName = String(name)
        appStub.command = String(command)
        appStub.visible = true
        shell.registerRunningApp("stub")
    }

    //! WP8.1 Turnstile launch: Start tiles cascade away around the left edge
    //! while the app window rotates in from the same edge (+85° -> 0°).
    function launchWithFlip(info) {
        if (shell.locked || shell.alarmActive)
            return
        if (shell.taskManagerOpen)
            taskManager.hide()
        shell.actionCenterOpen = false
        shell.turnstileReturning = false
        shell.turnstileAction = ""
        // Place the window edge-on before it becomes visible, so it never
        // flashes at its final orientation.
        shell.appTurnstileAngle = 85
        shell.performLaunch(info)
        if (shell.activeApp() === null) {
            // The app was handed to an external launcher: nothing to rotate.
            shell.appTurnstileAngle = 0
            return
        }
        startPage.turnstileOut()
        appEnterAnim.restart()
    }

    //! Show an already-running app without resetting its internal page.
    function showApp(appId) {
        const id = String(appId)
        if (id === "stub") {
            appStub.visible = true
            return
        }
        shell.registerRunningApp(id)
        if (id === "settings") {
            settingsApp.visible = true
            return
        }
        const component = shell.appComponent(id)
        if (component !== null) {
            if (id === "stub")
                appStub.visible = true
            else
                component.visible = true
            return
        }
        // Unknown apps stay in the stub window, preserving compatibility with
        // pinned entries that are not part of the built-in registry.
        const entry = App.appById(id)
        appStub.appName = entry !== null ? App.tr(entry.nameKey)
                                        : App.appName(id)
        appStub.command = entry !== null && entry.command !== undefined
                ? entry.command : ""
        appStub.visible = true
        shell.registerRunningApp("stub")
    }

    //! One back step: shade -> sub page inside an app -> app -> Start screen.
    function handleSystemBack() {
        if (shell.actionCenterOpen) {
            shell.actionCenterOpen = false
            return
        }

        if (shell.taskManagerOpen) {
            taskManager.hide()
            return
        }

        var app = shell.activeApp()
        if (app !== null) {
            // A sub-page (mail reader/composer, file preview/folder) consumes
            // the back step and returns true. Otherwise the app itself must
            // be left, no matter whether it implemented handleBack at all.
            var handled = false
            if (typeof app.handleBack === "function")
                handled = app.handleBack() === true
            if (!handled) {
                // Settings' root Back deliberately returns false. The generic
                // path below folds it away with the Turnstile onto Start.
                shell.closeActiveAppWithTurnstile("close")
            }
            return
        }

        if (desktopView.currentIndex !== 0) {
            desktopView.currentIndex = 0
            return
        }
        if (App.hasSystemLauncher())
            systemLauncher.waydroidBack()
    }

    //! Open the Settings app, optionally straight on a system sub-page.
    function openSettingsPage(page) {
        actionCenterOpen = false
        settingsApp.visible = true
        settingsApp.openPage(page)
    }

    function openApp(appId) {
        const id = String(appId)
        if (id !== "stub" && App.appById(id) !== null)
            shell.registerRunningApp(id)

        if (id === "settings") {
            settingsApp.openPage("")
            settingsApp.visible = true
            return
        }
        if (appId === "phone") {
            phoneApp.visible = true
            return
        }
        if (appId === "weather") {
            weatherApp.visible = true
            return
        }
        if (appId === "music") {
            musicApp.visible = true
            return
        }
        if (appId === "clock") {
            clockApp.visible = true
            return
        }
        if (appId === "maps") {
            mapsApp.visible = true
            return
        }
        if (appId === "calculator") {
            calculatorApp.visible = true
            return
        }
        if (appId === "store") {
            storeApp.visible = true
            return
        }
        if (id === "terminal") {
            terminalApp.visible = true
            return
        }
        if (appId === "photos") {
            photosApp.refreshLibrary()
            photosApp.visible = true
            return
        }
        if (appId === "camera") {
            cameraApp.visible = true
            return
        }
        if (appId === "files") {
            filesApp.visible = true
            return
        }
        if (appId === "mail") {
            mailApp.visible = true
            return
        }

        // In-phone Internet Explorer-style browser. The actual WebEngine view
        // is loaded lazily inside the phone window.
        if (appId === "browser" || appId === "firefox"
                || appId === "microsoftEdge") {
            browserApp.visible = true
            return
        }

        // Pinned Android applications launched from the Start screen.
        if (String(appId).indexOf("waydroid:") === 0
                && App.hasSystemLauncher()) {
            systemLauncher.launchWaydroidApp(String(appId).slice(9))
            return
        }

        // Built-in Metro apps without a native implementation stay as stubs.
        const entry = App.appById(id)
        appStub.appName = App.appName(id)
        appStub.command = entry !== null && entry.command !== undefined
                ? entry.command : ""
        appStub.visible = true
        shell.registerRunningApp("stub")
    }
}
