pragma ComponentBehavior: Bound
import "components"
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs

/*!
  Windows Phone 8.1 style Settings app.

  The `system` pivot keeps the authentic WP8.1 order and opens every entry
  as an in-app sub-page. Hardware / on-screen Back resets the sub-page and
  returns to the root system list.
*/
MetroPivotPage {
    id: settingsRoot
    signal closeRequested()
    signal restartOobeRequested()
    signal lockRequested()
    signal openApplicationRequested(string appId)

    appTitle: App.tr("settingsTitle", App.languageCode)
    tabs: [App.tr("settingsTabSystem", App.languageCode),
           App.tr("settingsTabApplications", App.languageCode)]
    pages: [systemPage, applicationsPage]

    property string currentSubPage: ""
    property string selectedAppId: ""
    property string appResetMessage: ""
    property string patternMessage: ""
    property var installedApps: []
    property var storageData: ({})

    readonly property bool wideMode: width >= 720
    // Hard cap keeps the settings list readable on very wide screens: the
    // title/subtitle column never grows past 300 px or 36 % of the window.
    readonly property real leftPaneWidth: wideMode
                                          ? Math.min(300, width * 0.36)
                                          : width

    // WP8.1 Turnstile state for the menu <-> sub-page transition. The rows
    // listen to menuTurnstileSeq and fold around the left screen edge in a
    // small cascade, while the sub-page swings in from the right.
    property bool subPageShown: false
    property real subPageTurnstileAngle: 0
    property real menuTurnstileAngle: 0
    property int menuTurnstileSeq: 0
    property int menuTurnstileDirection: -1
    property bool menuTurnstileSnap: false

    Behavior on menuTurnstileAngle {
        enabled: !settingsRoot.menuTurnstileSnap
        NumberAnimation { duration: 220; easing.type: Easing.InOutCubic }
    }

    function menuTurnstileOut() {
        menuTurnstileDirection = -1
        menuTurnstileAngle = -85
        menuTurnstileSeq += 1
    }

    function menuTurnstileIn() {
        menuTurnstileDirection = 1
        menuTurnstileAngle = 0
        menuTurnstileSeq += 1
    }

    //! Restore the menu rows instantly, e.g. when the app is re-entered.
    function resetMenuTurnstile() {
        menuTurnstileSnap = true
        menuTurnstileDirection = 1
        menuTurnstileAngle = 0
        menuTurnstileSeq += 1
        menuTurnstileSnap = false
    }

    function uiText(english, russian) {
        return App.languageCode === "ru" ? russian : english
    }

    function formatBytes(bytes) {
        const value = Number(bytes || 0)
        if (value >= 1073741824)
            return (value / 1073741824).toFixed(1) + " GB"
        if (value >= 1048576)
            return (value / 1048576).toFixed(1) + " MB"
        if (value >= 1024)
            return Math.round(value / 1024) + " KB"
        return value + " B"
    }

    function refreshDeviceState() {
        if (App.hasSystemLauncher()) {
            installedApps = systemLauncher.getInstalledWaydroidPackages() || []
            storageData = systemLauncher.storageInfo() || ({})
        } else {
            installedApps = []
            storageData = ({})
        }
    }

    function storageSubtitle() {
        if (!storageData || !storageData.totalText)
            return uiText("Storage and apps", "Память и приложения")
        return String(storageData.usedText) + " / "
                + String(storageData.totalText) + " · "
                + String(storageData.freeText) + " "
                + uiText("free", "свободно")
    }

    function uninstallInstalled(item) {
        if (!item || !App.hasSystemLauncher())
            return
        if (systemLauncher.uninstallApp(String(item.packageName || "")))
            refreshDeviceState()
    }

    onVisibleChanged: {
        if (!visible) {
            currentSubPage = ""
            selectedAppId = ""
            appResetMessage = ""
            patternMessage = ""
            subPageShown = false
            subPageTurnstileAngle = 0
            resetMenuTurnstile()
        } else {
            refreshDeviceState()
        }
    }

    readonly property var systemItems: [
        { "title": App.tr("settingsTheme", App.languageCode),
          "subtitle": settingsRoot.currentAccentName(), "action": "theme" },
        { "title": App.tr("settingsLockScreen", App.languageCode),
          "subtitle": settingsRoot.lockSubtitle(),
          "action": "lock" },
        { "title": App.tr("settingsLanguage", App.languageCode),
          "subtitle": App.tr("settingsLanguageSubtitle", App.languageCode),
          "action": "language+region" },
        { "title": App.tr("settingsKeyboard", App.languageCode),
          "subtitle": settingsRoot.keyboardSubtitle(),
          "action": "keyboard" },
        { "title": App.tr("settingsNotifications", App.languageCode),
          "subtitle": App.tr("settingsNotificationsSubtitle", App.languageCode),
          "action": "notifications" },
        { "title": App.tr("settingsWifi", App.languageCode),
          "subtitle": settingsRoot.wifiSubtitle(), "action": "wifi" },
        { "title": App.tr("settingsBluetooth", App.languageCode),
          "subtitle": settingsRoot.bluetoothSubtitle(), "action": "bluetooth" },
        { "title": App.tr("settingsAirplane", App.languageCode),
          "subtitle": settingsRoot.airplaneSubtitle(), "action": "airplane" },
        { "title": App.tr("toggleBatterySaver", App.languageCode),
          "subtitle": settingsRoot.batterySaverSubtitle(), "action": "battery" },
        { "title": settingsRoot.uiText("Storage", "Хранилище"),
          "subtitle": settingsRoot.storageSubtitle(), "action": "storage" },
        { "title": App.tr("settingsAbout", App.languageCode),
          "subtitle": "OWP Metro Shell", "action": "about" }
    ]

    // Every installed built-in app comes straight from the shared registry,
    // so the list can never drift from StartScreen or AppListPage.
    readonly property var applicationItems: {
        const list = []
        for (let i = 0; i < App.applications.length; ++i) {
            const entry = App.applications[i]
            if (entry === null || entry === undefined || entry.id === undefined)
                continue
            // "microsoftEdge" is an alias of the built-in Browser.
            if (entry.id === "microsoftEdge")
                continue
            list.push({
                "id": String(entry.id),
                "title": entry.nameKey !== undefined
                         ? App.tr(entry.nameKey, App.languageCode)
                         : String(entry.id),
                "subtitle": settingsRoot.applicationVersion(entry.id)
                              + " · " + settingsRoot.applicationCacheSize(entry.id),
                "icon": entry.icon !== undefined
                        && String(entry.icon).length > 0
                        ? String(entry.icon) : "../assets/icons/browser.svg"
            })
        }
        return list
    }

    // Real scans come from systemLauncher.scanWifiNetworks(); the cached list
    // keeps the page responsive while nmcli performs a fresh rescan.
    property var wifiScanResults: []

    readonly property var savedWifiNetworks: {
        const list = []
        if (App.hasSystemLauncher()) {
            if (systemLauncher.wifiSsid.length > 0)
                list.push({ "ssid": systemLauncher.wifiSsid,
                            "strength": settingsRoot.signalStrength(
                                            systemLauncher.wifiSignal),
                            "secured": true })
        } else if (App.wifiSsid.length > 0) {
            list.push({ "ssid": App.wifiSsid, "strength": 4, "secured": true })
        }
        return list
    }

    readonly property var availableWifiNetworks: {
        const list = []
        const current = App.hasSystemLauncher() ? systemLauncher.wifiSsid
                                                : App.wifiSsid
        for (let i = 0; i < settingsRoot.wifiScanResults.length; ++i) {
            const network = settingsRoot.wifiScanResults[i]
            if (network === null || network === undefined)
                continue
            if (String(network.ssid) === String(current))
                continue
            list.push(network)
        }
        return list
    }

    function refreshWifiNetworks() {
        if (!App.hasSystemLauncher())
            return
        wifiScanResults = systemLauncher.scanWifiNetworks() || []
    }

    // Wi-Fi password dialog state.  The dialog hosts a TextField so the
    // shell-wide VirtualKeyboard (DesktopPlaceholder) slides in automatically.
    property bool wifiDialogOpen: false
    property string wifiDialogSsid: ""
    property string wifiDialogPassword: ""
    property string wifiDialogStatus: ""
    property bool wifiDialogSecured: true

    function openWifiConnect(ssid, secured) {
        const name = String(ssid || "")
        if (name.length === 0)
            return
        const current = App.hasSystemLauncher() ? systemLauncher.wifiSsid
                                                : App.wifiSsid
        if (name === String(current)) {
            settingsRoot.refreshWifiNetworks()
            return
        }
        wifiDialogSsid = name
        wifiDialogSecured = secured !== false
        wifiDialogPassword = ""
        wifiDialogStatus = ""
        wifiDialogOpen = true
    }

    function closeWifiDialog() {
        wifiDialogOpen = false
        wifiDialogPassword = ""
        wifiDialogStatus = ""
    }

    function submitWifiConnection() {
        if (wifiDialogSsid.length === 0)
            return
        if (App.hasSystemLauncher()) {
            wifiDialogStatus = settingsRoot.uiText("Connecting…",
                                                   "Подключение…")
            systemLauncher.connectWifi(wifiDialogSsid, wifiDialogPassword)
        } else {
            App.connectWifi(wifiDialogSsid)
            closeWifiDialog()
        }
    }

    Connections {
        target: App.hasSystemLauncher() ? systemLauncher : null

        function onWifiConnectionResult(success, message) {
            settingsRoot.wifiDialogStatus = String(message || "")
            if (success) {
                settingsRoot.wifiDialogOpen = false
                settingsRoot.refreshWifiNetworks()
            }
        }
    }

    // Bluetooth results are filled by a real BlueZ scan in system mode and
    // fall back to the demo list on a desktop host.
    property var bluetoothScanResults: []
    property string bluetoothStatus: ""

    readonly property var bluetoothDevices: {
        if (settingsRoot.bluetoothScanResults.length > 0)
            return settingsRoot.bluetoothScanResults
        return [
            { "name": "OWP Headphones", "address": "00:11:22:33:44:55",
              "paired": true, "connected": false },
            { "name": "Surface Mouse", "address": "00:11:22:33:44:66",
              "paired": true, "connected": false },
            { "name": "Lumia 950", "address": "00:11:22:33:44:77",
              "paired": false, "connected": false }
        ]
    }

    function refreshBluetoothDevices() {
        if (!App.hasSystemLauncher()) {
            bluetoothStatus = uiText("Demo mode: no hardware scan",
                                     "Демо-режим: без аппаратного поиска")
            return
        }
        bluetoothStatus = uiText("Scanning for devices…",
                                 "Поиск устройств…")
        bluetoothScanResults = systemLauncher.scanBluetoothDevices() || []
        bluetoothStatus = bluetoothScanResults.length > 0
                ? uiText("Devices found: " + bluetoothScanResults.length,
                         "Найдено устройств: " + bluetoothScanResults.length)
                : uiText("No Bluetooth devices found",
                         "Устройства Bluetooth не найдены")
    }

    function connectBluetoothDevice(address) {
        const mac = String(address || "")
        if (mac.length === 0)
            return
        if (App.hasSystemLauncher()) {
            bluetoothStatus = uiText("Connecting " + mac + "…",
                                     "Подключение " + mac + "…")
            systemLauncher.connectBluetooth(mac)
        } else {
            bluetoothStatus = uiText("Demo mode: " + mac + " connected",
                                     "Демо-режим: " + mac + " подключено")
        }
    }

    readonly property var aboutItems: [
        { "label": App.tr("settingsAboutOs", App.languageCode),
          "value": "OWP Metro Shell" },
        { "label": App.tr("settingsAboutBuild", App.languageCode),
          "value": "8.10.14219.341 (Linux Qt6)" },
        { "label": App.tr("settingsAboutModel", App.languageCode),
          "value": "OWP Reference Hardware" },
        { "label": App.tr("settingsAboutProcessor", App.languageCode),
          "value": "Intel Core i5-6400" },
        { "label": App.tr("settingsAboutGraphics", App.languageCode),
          "value": "NVIDIA GeForce GTX 1070" },
        { "label": App.tr("settingsAboutRam", App.languageCode),
          "value": "16 GB" },
        { "label": App.tr("settingsAboutResolution", App.languageCode),
          "value": "1920 × 1080" },
        { "label": App.tr("settingsWifi", App.languageCode),
          "value": App.hasSystemLauncher()
                   ? (systemLauncher.wifiSsid.length > 0
                      ? systemLauncher.wifiSsid
                      : settingsRoot.onOff(systemLauncher.wifiEnabled))
                   : "—" },
        { "label": App.tr("toggleBatterySaver", App.languageCode),
          "value": App.hasSystemLauncher()
                   ? systemLauncher.batteryPercent + "%  ·  "
                     + systemLauncher.cellularOperator
                   : "—" }
    ]

    function currentAccentName() {
        return App.accentName(App.accentIndex)
    }

    function lockSubtitle() {
        return App.tr("settingsLockTimeout", App.languageCode) + ": "
                + App.lockTimeoutLabel()
    }

    function onOff(value) {
        return value ? App.tr("settingsOn", App.languageCode)
                     : App.tr("settingsOff", App.languageCode)
    }

    function wifiSubtitle() {
        if (App.hasSystemLauncher())
            return systemLauncher.airplaneMode
                    ? App.tr("settingsOff", App.languageCode)
                    : onOff(systemLauncher.wifiEnabled)
        return App.airplaneMode ? App.tr("settingsOff", App.languageCode)
                                : onOff(App.wifiEnabled)
    }

    function bluetoothSubtitle() {
        if (App.hasSystemLauncher())
            return systemLauncher.airplaneMode
                    ? App.tr("settingsOff", App.languageCode)
                    : onOff(systemLauncher.bluetoothEnabled)
        return App.airplaneMode ? App.tr("settingsOff", App.languageCode)
                                : onOff(App.bluetoothEnabled)
    }

    function airplaneSubtitle() {
        return App.hasSystemLauncher() ? onOff(systemLauncher.airplaneMode)
                                       : onOff(App.airplaneMode)
    }

    function batterySaverSubtitle() {
        return App.hasSystemLauncher() ? onOff(systemLauncher.batterySaver)
                                       : onOff(App.batterySaver)
    }

    function signalStrength(value) {
        if (value <= 0)
            return 0
        return Math.min(4, Math.max(1, Math.round(value / 25)))
    }

    function batteryStatusText() {
        const ru = App.languageCode === "ru"
        if (!App.hasSystemLauncher())
            return ""
        if (systemLauncher.batteryCharging)
            return ru ? "заряжается" : "charging"
        return ru ? "от батареи" : "on battery"
    }

    function keyboardSubtitle() {
        const list = []
        for (let i = 0; i < App.keyboardLayouts.length; ++i)
            list.push(App.keyboardLayoutName(App.keyboardLayouts[i]))
        return list.join(", ")
    }

    function securitySubtitle() {
        for (let i = 0; i < App.securityOptions.length; ++i) {
            if (App.securityOptions[i].id === App.lockSecurity)
                return App.tr(App.securityOptions[i].nameKey, App.languageCode)
        }
        return App.tr("settingsSecurityNone", App.languageCode)
    }

    // Application detail labels. Kept local so the app settings page does not
    // need a new translation key for every supported language.
    function appText(key) {
        const ru = App.languageCode === "ru"
        switch (key) {
        case "version": return ru ? "Версия" : "version"
        case "cache": return ru ? "Размер кэша" : "cache size"
        case "open": return ru ? "Открыть приложение" : "open"
        case "reset": return ru ? "Сбросить данные" : "reset data"
        case "resetDone": return ru ? "Данные приложения сброшены"
                                      : "App data was reset"
        }
        return key
    }

    function applicationVersion(appId) {
        switch (String(appId)) {
        case "maps": return "4.3.7"
        case "clock": return "8.1.2"
        case "calculator": return "2.4.0"
        case "photos": return "16.2"
        case "camera": return "5.0.1"
        case "mail": return "17.0"
        case "store": return "6.2.1"
        case "terminal": return "1.9"
        case "weather": return "3.6"
        case "music": return "10.1"
        case "files": return "8.0"
        case "browser": return "11.0"
        case "phone": return "8.10"
        case "settings": return "8.10"
        case "waydroid": return "1.4"
        }
        return "1.0"
    }

    function applicationCacheSize(appId) {
        switch (String(appId)) {
        case "maps": return "24.8 MB"
        case "clock": return "3.1 MB"
        case "calculator": return "0.6 MB"
        case "photos": return "48.2 MB"
        case "camera": return "6.4 MB"
        case "mail": return "12.7 MB"
        case "store": return "18.3 MB"
        case "terminal": return "1.2 MB"
        case "weather": return "2.8 MB"
        case "music": return "32.5 MB"
        case "files": return "4.9 MB"
        case "browser": return "56.1 MB"
        case "phone": return "7.3 MB"
        case "settings": return "5.6 MB"
        case "waydroid": return "0.0 MB"
        }
        return "0.0 MB"
    }

    function selectedApplication() {
        return App.appById(selectedAppId)
    }

    function selectedApplicationTitle() {
        var entry = selectedApplication()
        return entry !== null ? App.tr(entry.nameKey, App.languageCode)
                              : selectedAppId
    }

    function openApplication(appId) {
        selectedAppId = String(appId)
        appResetMessage = ""
        openPage("application")
        currentIndex = 1
    }

    function resetApplicationData(appId) {
        var id = String(appId)
        if (id === "weather") {
            App.weatherDataValid = false
            App.weatherCity = ""
            App.weatherRegion = ""
            App.weatherCondition = ""
            App.weatherTemperature = 0
        } else if (id === "music") {
            App.musicPlaylist = []
            App.currentTrackIndex = -1
            App.currentTrackTitle = ""
            App.currentTrackArtist = ""
            App.currentTrackAlbum = ""
        } else if (id === "clock") {
            App.clockAlarms = []
        }
        App.removeRunningApp(id)
        appResetMessage = appText("resetDone")
        resetMessageTimer.restart()
    }

    Timer {
        id: resetMessageTimer
        interval: 2600
        repeat: false
        onTriggered: settingsRoot.appResetMessage = ""
    }

    function isPage(name) {
        return currentSubPage === name
    }

    function subPageTitle() {
        if (isPage("theme"))
            return App.tr("settingsThemePage", App.languageCode)
        if (isPage("lock"))
            return App.tr("settingsLockScreen", App.languageCode)
        if (isPage("language+region"))
            return App.tr("settingsLanguagePage", App.languageCode)
        if (isPage("keyboard"))
            return App.tr("settingsKeyboardPage", App.languageCode)
        if (isPage("notifications"))
            return App.tr("settingsNotifications", App.languageCode)
        if (isPage("wifi"))
            return App.tr("settingsWifi", App.languageCode)
        if (isPage("bluetooth"))
            return App.tr("settingsBluetooth", App.languageCode)
        if (isPage("airplane"))
            return App.tr("settingsAirplane", App.languageCode)
        if (isPage("battery"))
            return App.tr("toggleBatterySaver", App.languageCode)
        if (isPage("storage"))
            return uiText("Storage", "Хранилище")
        if (isPage("about"))
            return App.tr("settingsAboutPage", App.languageCode)
        if (isPage("application"))
            return selectedApplicationTitle()
        return ""
    }

    function openPage(page) {
        if (String(page).length === 0) {
            currentSubPage = ""
            selectedAppId = ""
            appResetMessage = ""
            currentIndex = 0
            subPageShown = false
            subPageTurnstileAngle = 0
            resetMenuTurnstile()
            return
        }
        currentSubPage = page
        if (page !== "application")
            selectedAppId = ""
        appResetMessage = ""
        currentIndex = 0
        if (page === "wifi")
            refreshWifiNetworks()
        if (page === "storage")
            refreshDeviceState()

        subPageLeaveAnim.stop()
        subPageShown = true
        if (wideMode) {
            // Split view: keep menu visible, show content in right pane.
            subPageTurnstileAngle = 0
            resetMenuTurnstile()
        } else {
            // WP8.1 Turnstile: the menu rows fold left while the sub-page swings
            // in from the right edge (+85° -> 0°).
            subPageTurnstileAngle = 85
            menuTurnstileOut()
            subPageEnterAnim.restart()
        }
    }

    Connections {
        target: App.hasSystemLauncher() ? systemLauncher : null

        function onWifiEnabledChanged() {
            if (settingsRoot.isPage("wifi"))
                settingsRoot.refreshWifiNetworks()
        }

        function onWifiSsidChanged() {
            if (settingsRoot.isPage("wifi"))
                settingsRoot.refreshWifiNetworks()
        }

        function onInstalledAppsChanged() {
            settingsRoot.refreshDeviceState()
        }
    }

    function handleBack() {
        if (currentSubPage !== "") {
            subPageEnterAnim.stop()
            if (wideMode) {
                finishSubPageClose()
                resetMenuTurnstile()
                return true
            }
            if (!subPageShown) {
                // The sub-page is already gone (or still opening): settle the
                // root menu immediately instead of leaving a stale page.
                finishSubPageClose()
                resetMenuTurnstile()
                return true
            }
            // Reverse Turnstile: the sub-page folds away to the right while
            // the settings menu rows swing back in from the left.
            menuTurnstileIn()
            subPageLeaveAnim.from = subPageTurnstileAngle
            subPageLeaveAnim.restart()
            return true
        }
        // We are already on the Settings root. Never consume Back here: the
        // shell must close/suspend the whole app with the Turnstile animation.
        subPageEnterAnim.stop()
        subPageLeaveAnim.stop()
        subPageShown = false
        subPageTurnstileAngle = 0
        resetMenuTurnstile()
        return false
    }

    function finishSubPageClose() {
        subPageShown = false
        currentSubPage = ""
        selectedAppId = ""
        appResetMessage = ""
        currentIndex = 0
        subPageTurnstileAngle = 0
    }

    // Incoming sub-page: +85° -> 0° around the left edge, OutCubic as WP8.1.
    NumberAnimation {
        id: subPageEnterAnim
        target: settingsRoot
        property: "subPageTurnstileAngle"
        from: 85
        to: 0
        duration: 260
        easing.type: Easing.OutCubic
    }

    // Outgoing sub-page: 0° -> +85°, revealing the returning menu underneath.
    NumberAnimation {
        id: subPageLeaveAnim
        target: settingsRoot
        property: "subPageTurnstileAngle"
        from: 0
        to: 85
        duration: 260
        easing.type: Easing.OutCubic
        onFinished: settingsRoot.finishSubPageClose()
    }

    function activateSystemItem(action) {
        openPage(action)
    }

    FileDialog {
        id: startWallpaperDialog
        title: App.tr("settingsChoosePhoto", App.languageCode)
        currentFolder: "file:///home/ventura"
        nameFilters: ["Images (*.png *.jpg *.jpeg *.webp)"]
        onAccepted: {
            var picked = selectedFile.toString()
            if (picked.length > 0)
                App.startWallpaperPath = picked
        }
    }

    FileDialog {
        id: lockWallpaperDialog
        title: App.tr("settingsChoosePhoto", App.languageCode)
        currentFolder: "file:///home/ventura"
        nameFilters: ["Images (*.png *.jpg *.jpeg *.webp)"]
        onAccepted: {
            var picked = selectedFile.toString()
            if (picked.length > 0)
                App.lockScreenWallpaperPath = picked
        }
    }

    // ---------------------------------------------------------- system list
    // Structural left column. In split view the pivot pages are constrained to
    // this width, and the detail pane is anchored to its right edge so the two
    // columns can never overlap.
    Item {
        id: leftPane
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: settingsRoot.wideMode ? settingsRoot.leftPaneWidth : 0
        clip: true
        z: -1
    }

    Component {
        id: systemPage

        Flickable {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            width: settingsRoot.wideMode ? settingsRoot.leftPaneWidth
                                         : parent.width
            contentHeight: sysCol.height + 32
            clip: true

            Column {
                id: sysCol
                x: 16
                y: 16
                width: parent.width - 32
                spacing: 18
                clip: true

                Repeater {
                    model: settingsRoot.systemItems

                    delegate: Item {
                        id: sysRow
                        required property var modelData
                        required property int index

                        readonly property int cascadeRow: Math.min(10, index)
                        property real turnstileAngle: 0
                        property real pendingAngle: 0
                        property int pendingDuration: 220
                        property int pendingEasing: Easing.InCubic

                        width: sysCol.width
                        height: sysRowText.height

                        opacity: Math.max(0, Math.min(1,
                                1 + sysRow.turnstileAngle / 85))

                        transform: Rotation {
                            origin.x: -sysCol.x
                            origin.y: sysRow.height / 2
                            axis.x: 0
                            axis.y: 1
                            axis.z: 0
                            angle: sysRow.turnstileAngle
                        }

                        function startTurnstile() {
                            sysTurnstileAnim.from = sysRow.turnstileAngle
                            sysTurnstileAnim.to = sysRow.pendingAngle
                            sysTurnstileAnim.duration = sysRow.pendingDuration
                            sysTurnstileAnim.easing.type = sysRow.pendingEasing
                            sysTurnstileAnim.start()
                        }

                        NumberAnimation {
                            id: sysTurnstileAnim
                            target: sysRow
                            property: "turnstileAngle"
                            duration: 220
                            easing.type: Easing.InCubic
                        }

                        Timer {
                            id: sysTurnstileDelay
                            interval: sysRow.cascadeRow * 18
                            repeat: false
                            onTriggered: sysRow.startTurnstile()
                        }

                        Connections {
                            target: settingsRoot
                            function onMenuTurnstileSeqChanged() {
                                if (settingsRoot.menuTurnstileSnap) {
                                    sysRow.turnstileAngle = 0
                                    return
                                }
                                sysRow.pendingAngle =
                                        settingsRoot.menuTurnstileDirection < 0
                                        ? -85 : 0
                                sysRow.pendingDuration = 220
                                sysRow.pendingEasing =
                                        settingsRoot.menuTurnstileDirection < 0
                                        ? Easing.InCubic : Easing.OutCubic
                                if (sysRow.cascadeRow > 0)
                                    sysTurnstileDelay.restart()
                                else
                                    sysRow.startTurnstile()
                            }
                        }

                        Column {
                            id: sysRowText
                            width: parent.width
                            spacing: 2

                            Text {
                                width: parent.width
                                text: sysRow.modelData.title
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: settingsRoot.wideMode ? 20 : 23
                                font.weight: Font.Normal
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: sysRow.modelData.subtitle
                                visible: text.length > 0
                                color: "#8E8E8E"
                                font.family: Theme.fontFamily
                                font.pixelSize: settingsRoot.wideMode ? 12 : 13
                                font.weight: Font.Normal
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsRoot.activateSystemItem(sysRow.modelData.action)
                        }
                    }
                }
            }
        }
    }

    // ----------------------------------------------------- applications list
    Component {
        id: applicationsPage

        Flickable {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            width: settingsRoot.wideMode ? settingsRoot.leftPaneWidth
                                         : parent.width
            contentHeight: appsCol.height + 32
            clip: true

            Column {
                id: appsCol
                x: 16
                y: 16
                width: parent.width - 32
                spacing: 18
                clip: true

                Repeater {
                    model: settingsRoot.applicationItems

                    delegate: Item {
                        id: appRow
                        required property var modelData
                        required property int index

                        readonly property int cascadeRow: Math.min(10, index)
                        property real turnstileAngle: 0
                        property real pendingAngle: 0
                        property int pendingDuration: 220
                        property int pendingEasing: Easing.InCubic

                        width: appsCol.width
                        height: Math.max(52, appRowText.height)

                        opacity: Math.max(0, Math.min(1,
                                1 + appRow.turnstileAngle / 85))

                        transform: Rotation {
                            origin.x: -appsCol.x
                            origin.y: appRow.height / 2
                            axis.x: 0
                            axis.y: 1
                            axis.z: 0
                            angle: appRow.turnstileAngle
                        }

                        function startTurnstile() {
                            appTurnstileAnim.from = appRow.turnstileAngle
                            appTurnstileAnim.to = appRow.pendingAngle
                            appTurnstileAnim.duration = appRow.pendingDuration
                            appTurnstileAnim.easing.type = appRow.pendingEasing
                            appTurnstileAnim.start()
                        }

                        NumberAnimation {
                            id: appTurnstileAnim
                            target: appRow
                            property: "turnstileAngle"
                            duration: 220
                            easing.type: Easing.InCubic
                        }

                        Timer {
                            id: appTurnstileDelay
                            interval: appRow.cascadeRow * 18
                            repeat: false
                            onTriggered: appRow.startTurnstile()
                        }

                        Connections {
                            target: settingsRoot
                            function onMenuTurnstileSeqChanged() {
                                if (settingsRoot.menuTurnstileSnap) {
                                    appRow.turnstileAngle = 0
                                    return
                                }
                                appRow.pendingAngle =
                                        settingsRoot.menuTurnstileDirection < 0
                                        ? -85 : 0
                                appRow.pendingDuration = 220
                                appRow.pendingEasing =
                                        settingsRoot.menuTurnstileDirection < 0
                                        ? Easing.InCubic : Easing.OutCubic
                                if (appRow.cascadeRow > 0)
                                    appTurnstileDelay.restart()
                                else
                                    appRow.startTurnstile()
                            }
                        }

                        Image {
                            id: appIcon
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 32
                            height: 32
                            source: appRow.modelData.icon
                            fillMode: Image.PreserveAspectFit
                            sourceSize.width: 64
                            sourceSize.height: 64
                        }

                        Column {
                            id: appRowText
                            anchors.left: appIcon.right
                            anchors.leftMargin: 14
                            anchors.right: appChevron.left
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                width: parent.width
                                text: appRow.modelData.title
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: settingsRoot.wideMode ? 20 : 23
                                font.weight: Font.Normal
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: appRow.modelData.subtitle
                                color: "#8E8E8E"
                                font.family: Theme.fontFamily
                                font.pixelSize: settingsRoot.wideMode ? 12 : 13
                                font.weight: Font.Normal
                                elide: Text.ElideRight
                            }
                        }

                        MetroIcon {
                            id: appChevron
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            name: "chevronRight"
                            color: "#8E8E8E"
                            size: 18
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: "#1FFFFFFF"
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsRoot.openApplication(appRow.modelData.id)
                        }
                    }
                }

                Text {
                    id: installedAppsHeader
                    width: parent.width
                    text: settingsRoot.uiText("Installed applications",
                                              "Установленные приложения")
                    visible: settingsRoot.installedApps.length > 0
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 18
                    topPadding: 8

                    opacity: Math.max(0, Math.min(1,
                            1 + settingsRoot.menuTurnstileAngle / 85))

                    transform: Rotation {
                        origin.x: -appsCol.x
                        origin.y: installedAppsHeader.height / 2
                        axis.x: 0
                        axis.y: 1
                        axis.z: 0
                        angle: settingsRoot.menuTurnstileAngle
                    }
                }

                Repeater {
                    model: settingsRoot.installedApps

                    delegate: Item {
                        id: androidRow
                        required property var modelData

                        width: appsCol.width
                        height: 56

                        opacity: Math.max(0, Math.min(1,
                                1 + settingsRoot.menuTurnstileAngle / 85))

                        transform: Rotation {
                            origin.x: -appsCol.x
                            origin.y: androidRow.height / 2
                            axis.x: 0
                            axis.y: 1
                            axis.z: 0
                            angle: settingsRoot.menuTurnstileAngle
                        }

                        Rectangle {
                            id: androidIcon
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 34
                            height: 34
                            color: Qt.rgba(App.accentColor.r, App.accentColor.g,
                                           App.accentColor.b, 0.85)

                            Text {
                                anchors.centerIn: parent
                                text: String(androidRow.modelData.name || "?")
                                      .charAt(0).toUpperCase()
                                color: "#FFFFFF"
                                font.family: Theme.fontFamilyLight
                                font.pixelSize: 18
                            }
                        }

                        Column {
                            anchors.left: androidIcon.right
                            anchors.leftMargin: 14
                            anchors.right: androidRemove.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                width: parent.width
                                text: String(androidRow.modelData.name || "")
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 18
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: String(androidRow.modelData.packageName || "")
                                      + " · "
                                      + settingsRoot.formatBytes(
                                            androidRow.modelData.sizeBytes)
                                color: "#8E8E8E"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            id: androidRemove
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: 88
                            height: 32
                            color: "#8E1B12"

                            Text {
                                anchors.centerIn: parent
                                text: settingsRoot.uiText("Uninstall", "Удалить")
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: settingsRoot.uninstallInstalled(
                                               androidRow.modelData)
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: "#1FFFFFFF"
                        }
                    }
                }

                Text {
                    id: noAndroidAppsText
                    width: parent.width
                    text: settingsRoot.uiText("No Android applications installed",
                                              "Нет установленных Android-приложений")
                    visible: settingsRoot.installedApps.length === 0
                    color: "#8E8E8E"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    wrapMode: Text.WordWrap

                    opacity: Math.max(0, Math.min(1,
                            1 + settingsRoot.menuTurnstileAngle / 85))

                    transform: Rotation {
                        origin.x: -appsCol.x
                        origin.y: noAndroidAppsText.height / 2
                        axis.x: 0
                        axis.y: 1
                        axis.z: 0
                        angle: settingsRoot.menuTurnstileAngle
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------ sub pages
    Rectangle {
        id: subPage
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: leftPane.right
        anchors.right: parent.right
        color: "#000000"
        visible: settingsRoot.subPageShown
        clip: true
        z: 10

        // Turnstile pivot: the left edge of the screen (disabled in wide split mode).
        transform: Rotation {
            origin.x: 0
            origin.y: subPage.height / 2
            axis.x: 0
            axis.y: 1
            axis.z: 0
            angle: settingsRoot.wideMode ? 0 : settingsRoot.subPageTurnstileAngle
        }

        Flickable {
            anchors.fill: parent
            contentHeight: subColumn.height + 32
            clip: true

            Column {
                id: subColumn
                x: 20
                y: 20
                width: parent.width - 40
                spacing: 16

                Text {
                    width: parent.width
                    text: settingsRoot.subPageTitle()
                    color: "#FFFFFF"
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: settingsRoot.wideMode ? 26 : 36
                    elide: Text.ElideRight
                }

                // -------------------------------------------------- theme
                Column {
                    width: parent.width
                    spacing: 12
                    visible: settingsRoot.isPage("theme")

                    Grid {
                        id: accentGrid
                        width: parent.width
                        columns: 7
                        spacing: 8

                        readonly property real cell: (width - 6 * spacing) / columns

                        Repeater {
                            model: App.accentPalette

                            delegate: ColorTile {
                                required property var modelData
                                required property int index

                                width: accentGrid.cell
                                height: width
                                swatch: modelData.color
                                selected: App.accentIndex === index
                                onClicked: App.selectAccent(index)
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        text: App.tr("themeHint", App.languageCode)
                        color: "#8A8A8A"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        wrapMode: Text.WordWrap
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: "#242424"
                    }

                    Text {
                        width: parent.width
                        text: settingsRoot.uiText("Form factor", "Форм-фактор")
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                    }

                    Text {
                        width: parent.width
                        text: settingsRoot.uiText("Current: ", "Текущий: ")
                              + App.formFactorLabel(App.resolvedFormFactor(
                                                        settingsRoot.width,
                                                        settingsRoot.height,
                                                        App.formFactor))
                              + "  (" + Math.round(settingsRoot.width) + "×"
                              + Math.round(settingsRoot.height) + ")"
                        color: "#8E8E8E"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }

                    Flow {
                        width: parent.width
                        spacing: 8

                        Repeater {
                            model: App.formFactorOptions

                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool selected: App.formFactor === modelData.id
                                width: Math.max(96, factorLabel.implicitWidth + 24)
                                height: 38
                                color: selected ? App.accentColor : "#1A1A1A"
                                border.width: 1
                                border.color: selected ? App.accentColor : "#444444"

                                Text {
                                    id: factorLabel
                                    anchors.centerIn: parent
                                    text: App.formFactorLabel(parent.modelData.id)
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: App.formFactor = parent.modelData.id
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: "#242424"
                    }

                    SettingsToggle {
                        width: parent.width
                        label: App.tr("settingsStartBackground", App.languageCode)
                        subtitle: App.tr("settingsStartBackgroundSubtitle", App.languageCode)
                        checked: App.startBackgroundEnabled
                        onToggled: App.startBackgroundEnabled = !App.startBackgroundEnabled
                    }

                    SettingsToggle {
                        width: parent.width
                        label: App.tr("settingsCustomTileSizes", App.languageCode)
                        subtitle: App.tr("settingsCustomTileSizesSubtitle", App.languageCode)
                        checked: App.allowCustomTileSizes
                        onToggled: App.allowCustomTileSizes = !App.allowCustomTileSizes
                    }

                    SettingsToggle {
                        width: parent.width
                        label: App.languageCode === "ru" ? "Режим производительности" : "Performance mode"
                        subtitle: App.languageCode === "ru" ? "Отключает шейдерные эффекты плиток для слабых устройств" : "Disables heavy tile shaders for low-spec tablets"
                        checked: App.lowSpecMode
                        onToggled: {
                            App.lowSpecMode = !App.lowSpecMode
                            App.saveState()
                        }
                    }

                    Column {
                        width: parent.width
                        spacing: 10
                        visible: App.startBackgroundEnabled

                        Text {
                            width: parent.width
                            text: App.tr("settingsWallpaper", App.languageCode)
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 16
                        }

                        Grid {
                            id: startWallpaperGrid
                            width: parent.width
                            columns: 3
                            spacing: 8

                            readonly property real cell: (width - 2 * spacing) / columns

                            Repeater {
                                model: App.wallpaperPresets

                                delegate: Item {
                                    id: startPreset
                                    required property var modelData
                                    required property int index

                                    width: startWallpaperGrid.cell
                                    height: 64

                                    readonly property bool chosen:
                                        App.startWallpaperPath.length === 0
                                        && App.startWallpaperPreset === index

                                    Rectangle {
                                        anchors.fill: parent
                                        color: "#101010"
                                        border.width: startPreset.chosen ? 2 : 1
                                        border.color: startPreset.chosen
                                                      ? App.accentColor : "#333333"
                                    }

                                    Wallpaper {
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        preset: startPreset.index
                                    }

                                    Text {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 5
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 3
                                        text: App.wallpaperName(startPreset.index)
                                        color: "#FFFFFF"
                                        style: Text.Outline
                                        styleColor: "#99000000"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                        width: parent.width - 10
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: App.selectStartWallpaper(startPreset.index)
                                    }
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 74
                            visible: App.startWallpaperPath.length > 0
                            color: "#101010"
                            border.width: 1
                            border.color: App.accentColor

                            Wallpaper {
                                anchors.fill: parent
                                anchors.margins: 2
                                source: App.startWallpaperPath
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.bottom: parent.bottom
                                anchors.margins: 5
                                text: App.tr("settingsCustomPhoto", App.languageCode)
                                color: "#FFFFFF"
                                style: Text.Outline
                                styleColor: "#99000000"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                            }
                        }

                        MetroButton {
                            width: 168
                            height: 38
                            text: App.tr("settingsChoosePhoto", App.languageCode)
                            fontSize: 14
                            outline: true
                            onClicked: startWallpaperDialog.open()
                        }

                        Text {
                            width: parent.width
                            text: App.tr("settingsTileOpacity", App.languageCode)
                                  + ": " + Math.round(App.tileOpacity * 100) + "%"
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                        }

                        Slider {
                            width: parent.width
                            from: 0.35
                            to: 1.0
                            stepSize: 0.05
                            value: App.tileOpacity
                            onMoved: App.tileOpacity = value
                        }
                    }
                }

                // ---------------------------------------- language + region
                Column {
                    width: parent.width
                    spacing: 12
                    visible: settingsRoot.isPage("language+region")

                    Text {
                        width: parent.width
                        text: App.tr("settingsLanguageInterface", App.languageCode)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                    }

                    Repeater {
                        model: App.languages

                        delegate: Item {
                            id: languageRow
                            required property var modelData

                            width: parent.width
                            height: 46

                            Text {
                                anchors.left: parent.left
                                anchors.right: languageCheck.left
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: languageRow.modelData.name
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 18
                                elide: Text.ElideRight
                            }

                            MetroIcon {
                                id: languageCheck
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                visible: App.languageCode === languageRow.modelData.code
                                name: "check"
                                color: App.accentColor
                                size: 18
                            }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 1
                                color: "#242424"
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: App.selectLanguage(languageRow.modelData.name,
                                                             languageRow.modelData.code)
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        text: App.tr("settingsLanguageHint", App.languageCode)
                        color: "#8E8E8E"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        wrapMode: Text.WordWrap
                    }
                }

                // ------------------------------------------------- keyboard
                Column {
                    width: parent.width
                    spacing: 12
                    visible: settingsRoot.isPage("keyboard")

                    Text {
                        width: parent.width
                        text: App.tr("settingsKeyboardLayouts", App.languageCode)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                    }

                    Repeater {
                        model: App.keyboardLayoutOptions

                        delegate: Item {
                            id: keyboardRow
                            required property var modelData

                            readonly property bool layoutEnabled:
                                App.keyboardLayoutEnabled(keyboardRow.modelData.code)

                            width: parent.width
                            height: 46

                            Text {
                                anchors.left: parent.left
                                anchors.right: keyboardCheck.left
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: App.tr(keyboardRow.modelData.nameKey,
                                             App.languageCode)
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 18
                                elide: Text.ElideRight
                            }

                            MetroIcon {
                                id: keyboardCheck
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                visible: keyboardRow.layoutEnabled
                                name: "check"
                                color: App.accentColor
                                size: 18
                            }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 1
                                color: "#242424"
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: App.toggleKeyboardLayout(keyboardRow.modelData.code)
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        text: App.tr("settingsKeyboardHint", App.languageCode)
                        color: "#8E8E8E"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        wrapMode: Text.WordWrap
                    }
                }

                // --------------------------------------------------- lock
                Column {
                    width: parent.width
                    spacing: 12
                    visible: settingsRoot.isPage("lock")

                    Text {
                        width: parent.width
                        text: App.tr("settingsLockWallpaper", App.languageCode)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                    }

                    Grid {
                        id: lockWallpaperGrid
                        width: parent.width
                        columns: 3
                        spacing: 8

                        readonly property real cell: (width - 2 * spacing) / columns

                        Repeater {
                            model: App.wallpaperPresets

                            delegate: Item {
                                id: lockPreset
                                required property var modelData
                                required property int index

                                width: lockWallpaperGrid.cell
                                height: 64

                                readonly property bool chosen:
                                    App.lockScreenWallpaperPath.length === 0
                                    && App.lockScreenWallpaperPreset === index

                                Rectangle {
                                    anchors.fill: parent
                                    color: "#101010"
                                    border.width: lockPreset.chosen ? 2 : 1
                                    border.color: lockPreset.chosen
                                                  ? App.accentColor : "#333333"
                                }

                                Wallpaper {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    preset: lockPreset.index
                                }

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 5
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 3
                                    text: App.wallpaperName(lockPreset.index)
                                    color: "#FFFFFF"
                                    style: Text.Outline
                                    styleColor: "#99000000"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                    width: parent.width - 10
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: App.selectLockScreenWallpaper(lockPreset.index)
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 74
                        visible: App.lockScreenWallpaperPath.length > 0
                        color: "#101010"
                        border.width: 1
                        border.color: App.accentColor

                        Wallpaper {
                            anchors.fill: parent
                            anchors.margins: 2
                            source: App.lockScreenWallpaperPath
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.bottom: parent.bottom
                            anchors.margins: 5
                            text: App.tr("settingsCustomPhoto", App.languageCode)
                            color: "#FFFFFF"
                            style: Text.Outline
                            styleColor: "#99000000"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                    }

                    MetroButton {
                        width: 168
                        height: 38
                        text: App.tr("settingsChoosePhoto", App.languageCode)
                        fontSize: 14
                        outline: true
                        onClicked: lockWallpaperDialog.open()
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: "#242424"
                    }

                    Text {
                        width: parent.width
                        text: App.tr("settingsLockTimeout", App.languageCode)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                    }

                    Repeater {
                        model: App.lockTimeoutOptions

                        delegate: Item {
                            id: timeoutRow
                            required property var modelData

                            width: parent.width
                            height: 44

                            Text {
                                anchors.left: parent.left
                                anchors.right: timeoutCheck.left
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: App.tr(timeoutRow.modelData.nameKey, App.languageCode)
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 17
                                elide: Text.ElideRight
                            }

                            MetroIcon {
                                id: timeoutCheck
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                visible: App.lockTimeout === timeoutRow.modelData.seconds
                                name: "check"
                                color: App.accentColor
                                size: 18
                            }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 1
                                color: "#242424"
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: App.lockTimeout = timeoutRow.modelData.seconds
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: "#242424"
                    }

                    Text {
                        width: parent.width
                        text: App.tr("settingsSecurity", App.languageCode)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                    }

                    Repeater {
                        model: App.securityOptions

                        delegate: Item {
                            id: securityRow
                            required property var modelData

                            width: parent.width
                            height: 44

                            Text {
                                anchors.left: parent.left
                                anchors.right: securityCheck.left
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: App.tr(securityRow.modelData.nameKey, App.languageCode)
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 17
                                elide: Text.ElideRight
                            }

                            MetroIcon {
                                id: securityCheck
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                visible: App.lockSecurity === securityRow.modelData.id
                                name: "check"
                                color: App.accentColor
                                size: 18
                            }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 1
                                color: "#242424"
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    App.lockSecurity = securityRow.modelData.id
                                    settingsRoot.patternMessage = ""
                                }
                            }
                        }
                    }

                    Column {
                        width: parent.width
                        spacing: 6
                        visible: App.lockSecurity === "pin"

                        TextField {
                            id: pinField
                            width: parent.width
                            height: 44
                            text: App.lockPin
                            maximumLength: 6
                            inputMethodHints: Qt.ImhDigitsOnly
                            placeholderText: App.tr("settingsSecurityPinField",
                                                    App.languageCode)
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 18
                            selectByMouse: true
                            background: Rectangle {
                                color: "#151515"
                                border.width: 1
                                border.color: pinField.activeFocus
                                              ? App.accentColor : "#363636"
                            }
                            onTextChanged: {
                                if (/^[0-9]{4,6}$/.test(text))
                                    App.lockPin = text
                            }
                        }

                        Text {
                            width: parent.width
                            text: App.tr("settingsSecurityInvalidPin", App.languageCode)
                            visible: !/^[0-9]{4,6}$/.test(pinField.text)
                            color: "#FF6B6B"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                        }
                    }

                    Column {
                        width: parent.width
                        spacing: 6
                        visible: App.lockSecurity === "password"

                        TextField {
                            id: passwordField
                            width: parent.width
                            height: 44
                            text: App.lockPassword
                            echoMode: TextInput.Password
                            placeholderText: App.tr("settingsSecurityPasswordField",
                                                    App.languageCode)
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 18
                            selectByMouse: true
                            background: Rectangle {
                                color: "#151515"
                                border.width: 1
                                border.color: passwordField.activeFocus
                                              ? App.accentColor : "#363636"
                            }
                            onTextChanged: {
                                if (text.length > 0)
                                    App.lockPassword = text
                            }
                        }

                        Text {
                            width: parent.width
                            text: App.tr("settingsSecurityInvalidPassword", App.languageCode)
                            visible: passwordField.text.length === 0
                            color: "#FF6B6B"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                        }
                    }

                    Column {
                        width: parent.width
                        spacing: 8
                        visible: App.lockSecurity === "pattern"

                        Text {
                            width: parent.width
                            text: App.tr("settingsSecurityPatternPad", App.languageCode)
                            color: "#8E8E8E"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                        }

                        PatternPad {
                            id: settingsPatternPad
                            width: Math.min(parent.width, 260)
                            height: width
                            accentColor: App.accentColor
                            onPatternCompleted: function(pattern) {
                                if (pattern.length >= 4) {
                                    App.lockPattern = pattern
                                    settingsRoot.patternMessage =
                                        App.tr("settingsSecuritySaved",
                                               App.languageCode)
                                } else {
                                    settingsRoot.patternMessage =
                                        App.tr("settingsSecurityInvalidPattern",
                                               App.languageCode)
                                }
                            }
                        }

                        Text {
                            width: parent.width
                            text: settingsRoot.patternMessage
                            visible: text.length > 0
                            color: App.accentColor
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                        }
                    }

                    MetroButton {
                        width: parent.width
                        height: 40
                        text: App.tr("settingsLockNow", App.languageCode)
                        fontSize: 15
                        onClicked: settingsRoot.lockRequested()
                    }
                }

                // ------------------------------------------ notifications
                Column {
                    width: parent.width
                    spacing: 12
                    visible: settingsRoot.isPage("notifications")

                    SettingsToggle {
                        width: parent.width
                        label: App.tr("settingsNotificationsLockScreen", App.languageCode)
                        subtitle: App.tr("settingsNotificationsLockScreenSubtitle", App.languageCode)
                        checked: App.notificationsOnLockScreen
                        onToggled: App.notificationsOnLockScreen = !App.notificationsOnLockScreen
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: "#242424"
                    }

                    Text {
                        width: parent.width
                        text: App.tr("settingsNotificationsQuickActions", App.languageCode)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        wrapMode: Text.WordWrap
                    }

                    SettingsToggle {
                        width: parent.width
                        label: App.tr("actionCenterWifi", App.languageCode)
                        checked: App.showQuickWifi
                        onToggled: App.showQuickWifi = !App.showQuickWifi
                    }

                    SettingsToggle {
                        width: parent.width
                        label: App.tr("actionCenterBluetooth", App.languageCode)
                        checked: App.showQuickBluetooth
                        onToggled: App.showQuickBluetooth = !App.showQuickBluetooth
                    }

                    SettingsToggle {
                        width: parent.width
                        label: App.tr("actionCenterAirplane", App.languageCode)
                        checked: App.showQuickAirplane
                        onToggled: App.showQuickAirplane = !App.showQuickAirplane
                    }

                    SettingsToggle {
                        width: parent.width
                        label: App.tr("actionCenterRotation", App.languageCode)
                        checked: App.showQuickRotation
                        onToggled: App.showQuickRotation = !App.showQuickRotation
                    }
                }

                // --------------------------------------------------- Wi-Fi
                Column {
                    width: parent.width
                    spacing: 12
                    visible: settingsRoot.isPage("wifi")

                    SettingsToggle {
                        width: parent.width
                        label: App.tr("settingsWifi", App.languageCode)
                        checked: App.hasSystemLauncher()
                                 ? systemLauncher.wifiEnabled : App.wifiEnabled
                        onToggled: {
                            if (App.hasSystemLauncher()) {
                                systemLauncher.setWifiEnabled(
                                            !systemLauncher.wifiEnabled)
                                App.wifiEnabled = systemLauncher.wifiEnabled
                            } else {
                                App.wifiEnabled = !App.wifiEnabled
                            }
                        }
                    }

                    Column {
                        width: parent.width
                        spacing: 8
                        visible: App.hasSystemLauncher()
                                 ? systemLauncher.wifiEnabled : App.wifiEnabled

                        Text {
                            width: parent.width
                            text: App.tr("settingsWifiSaved", App.languageCode)
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 16
                        }

                        Repeater {
                            model: settingsRoot.savedWifiNetworks

                            delegate: WifiRow {
                                required property var modelData

                                width: parent.width
                                ssid: modelData.ssid
                                strength: modelData.strength
                                secured: modelData.secured
                                selected: App.hasSystemLauncher()
                                          ? systemLauncher.wifiSsid === modelData.ssid
                                          : (App.wifiConnected
                                             && App.wifiSsid === modelData.ssid)
                                onClicked: {
                                    if (App.hasSystemLauncher())
                                        settingsRoot.openWifiConnect(
                                            modelData.ssid,
                                            modelData.secured)
                                    else
                                        App.connectWifi(modelData.ssid)
                                }
                            }
                        }

                        Text {
                            width: parent.width
                            text: App.tr("settingsWifiAvailable", App.languageCode)
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 16
                            topPadding: 8
                        }

                        Repeater {
                            model: settingsRoot.availableWifiNetworks

                            delegate: WifiRow {
                                required property var modelData

                                width: parent.width
                                ssid: modelData.ssid
                                strength: modelData.strength
                                secured: modelData.secured
                                selected: App.hasSystemLauncher()
                                          ? systemLauncher.wifiSsid === modelData.ssid
                                          : (App.wifiConnected
                                             && App.wifiSsid === modelData.ssid)
                                onClicked: {
                                    if (App.hasSystemLauncher())
                                        settingsRoot.openWifiConnect(
                                            modelData.ssid,
                                            modelData.secured)
                                    else
                                        App.connectWifi(modelData.ssid)
                                }
                            }
                        }
                    }
                }

                // ------------------------------------------------ Bluetooth
                Column {
                    width: parent.width
                    spacing: 12
                    visible: settingsRoot.isPage("bluetooth")

                    SettingsToggle {
                        width: parent.width
                        label: App.tr("settingsBluetooth", App.languageCode)
                        checked: App.hasSystemLauncher()
                                 ? systemLauncher.bluetoothEnabled
                                 : App.bluetoothEnabled
                        onToggled: {
                            if (App.hasSystemLauncher()) {
                                systemLauncher.setBluetoothEnabled(
                                            !systemLauncher.bluetoothEnabled)
                                App.bluetoothEnabled = systemLauncher.bluetoothEnabled
                            } else {
                                App.bluetoothEnabled = !App.bluetoothEnabled
                            }
                        }
                    }

                    Column {
                        width: parent.width
                        spacing: 8
                        visible: App.hasSystemLauncher()
                                 ? systemLauncher.bluetoothEnabled
                                 : App.bluetoothEnabled

                        Text {
                            width: parent.width
                            text: App.tr("settingsBluetoothDevices", App.languageCode)
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 16
                        }

                        MetroButton {
                            width: parent.width
                            height: 44
                            text: settingsRoot.uiText("Find devices",
                                                      "Поиск устройств")
                            fontSize: 16
                            outline: true
                            onClicked: settingsRoot.refreshBluetoothDevices()
                        }

                        Text {
                            width: parent.width
                            text: settingsRoot.bluetoothStatus
                            visible: text.length > 0
                            color: "#8E8E8E"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            wrapMode: Text.WordWrap
                        }

                        Repeater {
                            model: settingsRoot.bluetoothDevices

                            delegate: Item {
                                id: deviceRow
                                required property var modelData

                                width: parent.width
                                height: 52

                                Image {
                                    id: deviceIcon
                                    source: "../assets/icons/bluetooth.svg"
                                    width: 20
                                    height: 20
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    fillMode: Image.PreserveAspectFit
                                }

                                Column {
                                    anchors.left: deviceIcon.right
                                    anchors.leftMargin: 14
                                    anchors.right: deviceState.left
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2

                                    Text {
                                        width: parent.width
                                        text: deviceRow.modelData.name
                                        color: "#FFFFFF"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 17
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        width: parent.width
                                        text: (deviceRow.modelData.connected
                                               ? settingsRoot.uiText("connected",
                                                                     "подключено")
                                               : (deviceRow.modelData.paired
                                                  ? App.tr("settingsBluetoothPaired",
                                                           App.languageCode)
                                                  : App.tr("settingsBluetoothNotPaired",
                                                           App.languageCode)))
                                              + (deviceRow.modelData.address
                                                 !== undefined
                                                 ? "  ·  " + deviceRow.modelData.address
                                                 : "")
                                        color: "#8E8E8E"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                    }
                                }

                                MetroIcon {
                                    id: deviceState
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: deviceRow.modelData.paired
                                           || deviceRow.modelData.connected
                                    name: "check"
                                    color: App.accentColor
                                    size: 18
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 1
                                    color: "#242424"
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: settingsRoot.connectBluetoothDevice(
                                                   deviceRow.modelData.address
                                                   !== undefined
                                                   ? deviceRow.modelData.address
                                                   : "")
                                }
                            }
                        }
                    }
                }

                // ----------------------------------------------- airplane
                Column {
                    width: parent.width
                    spacing: 12
                    visible: settingsRoot.isPage("airplane")

                    SettingsToggle {
                        width: parent.width
                        label: App.tr("settingsAirplane", App.languageCode)
                        checked: App.hasSystemLauncher()
                                 ? systemLauncher.airplaneMode : App.airplaneMode
                        onToggled: {
                            if (App.hasSystemLauncher()) {
                                systemLauncher.setAirplaneMode(
                                            !systemLauncher.airplaneMode)
                                App.wifiEnabled = systemLauncher.wifiEnabled
                                App.bluetoothEnabled = systemLauncher.bluetoothEnabled
                                App.airplaneMode = systemLauncher.airplaneMode
                            } else {
                                App.airplaneMode = !App.airplaneMode
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        text: App.tr("settingsAirplaneDescription", App.languageCode)
                        color: "#8E8E8E"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        lineHeight: 1.2
                        wrapMode: Text.WordWrap
                    }
                }

                // ------------------------------------------------ battery
                Column {
                    width: parent.width
                    spacing: 12
                    visible: settingsRoot.isPage("battery")

                    SettingsToggle {
                        width: parent.width
                        label: App.tr("toggleBatterySaver", App.languageCode)
                        checked: App.hasSystemLauncher()
                                 ? systemLauncher.batterySaver : App.batterySaver
                        onToggled: {
                            if (App.hasSystemLauncher()) {
                                systemLauncher.setBatterySaver(
                                            !systemLauncher.batterySaver)
                                App.batterySaver = systemLauncher.batterySaver
                            } else {
                                App.batterySaver = !App.batterySaver
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        text: App.hasSystemLauncher()
                              ? systemLauncher.batteryPercent + "%  ·  "
                                + settingsRoot.batteryStatusText()
                              : ""
                        visible: text.length > 0
                        color: "#8E8E8E"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        wrapMode: Text.WordWrap
                    }
                }

                // ------------------------------------------------- storage
                Column {
                    width: parent.width
                    spacing: 14
                    visible: settingsRoot.isPage("storage")

                    Text {
                        width: parent.width
                        text: settingsRoot.uiText("Device storage",
                                                  "Память устройства")
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 22
                    }

                    Text {
                        width: parent.width
                        text: settingsRoot.storageSubtitle()
                        color: "#B3FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        wrapMode: Text.WordWrap
                    }

                    Rectangle {
                        width: parent.width
                        height: 10
                        color: "#2A2A2A"

                        Rectangle {
                            width: {
                                const total = Number(settingsRoot.storageData.totalBytes || 0)
                                const used = Number(settingsRoot.storageData.usedBytes || 0)
                                return total > 0 ? parent.width * used / total : 0
                            }
                            height: parent.height
                            color: App.accentColor
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 20

                        Text {
                            text: settingsRoot.uiText("Used", "Занято") + ": "
                                  + String(settingsRoot.storageData.usedText || "—")
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                        }

                        Text {
                            text: settingsRoot.uiText("Free", "Свободно") + ": "
                                  + String(settingsRoot.storageData.freeText || "—")
                            color: "#8E8E8E"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                        }
                    }

                    Text {
                        width: parent.width
                        text: settingsRoot.uiText("Installed applications",
                                                  "Установленные приложения")
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 18
                    }

                    Repeater {
                        model: settingsRoot.installedApps

                        delegate: Item {
                            id: storageAppRow
                            required property var modelData

                            width: parent.width
                            height: 48

                            Column {
                                anchors.left: parent.left
                                anchors.right: storageRemove.left
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: String(storageAppRow.modelData.name || "")
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 16
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: String(storageAppRow.modelData.packageName || "")
                                          + " · "
                                          + settingsRoot.formatBytes(
                                                storageAppRow.modelData.sizeBytes)
                                    color: "#8E8E8E"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }

                            Rectangle {
                                id: storageRemove
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: 88
                                height: 30
                                color: "#8E1B12"

                                Text {
                                    anchors.centerIn: parent
                                    text: settingsRoot.uiText("Uninstall",
                                                              "Удалить")
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: settingsRoot.uninstallInstalled(
                                                   storageAppRow.modelData)
                                }
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        text: settingsRoot.uiText("No Android applications installed",
                                                  "Нет установленных Android-приложений")
                        visible: settingsRoot.installedApps.length === 0
                        color: "#8E8E8E"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                    }

                    MetroButton {
                        width: parent.width
                        height: 44
                        text: settingsRoot.uiText("Refresh", "Обновить")
                        fontSize: 15
                        outline: true
                        onClicked: settingsRoot.refreshDeviceState()
                    }
                }

                // -------------------------------------- application details
                Column {
                    width: parent.width
                    spacing: 14
                    visible: settingsRoot.isPage("application")

                    Row {
                        width: parent.width
                        spacing: 16

                        Image {
                            width: 64
                            height: 64
                            source: {
                                var entry = settingsRoot.selectedApplication()
                                return entry !== null ? entry.icon : ""
                            }
                            fillMode: Image.PreserveAspectFit
                            sourceSize.width: 128
                            sourceSize.height: 128
                        }

                        Column {
                            width: parent.width - 80
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Text {
                                width: parent.width
                                text: settingsRoot.selectedApplicationTitle()
                                color: "#FFFFFF"
                                font.family: Theme.fontFamilyLight
                                font.pixelSize: 30
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: settingsRoot.appText("version")
                                      + ": "
                                      + settingsRoot.applicationVersion(settingsRoot.selectedAppId)
                                color: "#B3FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: settingsRoot.appText("cache")
                                      + ": "
                                      + settingsRoot.applicationCacheSize(settingsRoot.selectedAppId)
                                color: "#B3FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                elide: Text.ElideRight
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: "#242424"
                    }

                    MetroButton {
                        width: parent.width
                        height: 54
                        text: settingsRoot.appText("open")
                        fontSize: 18
                        onClicked: settingsRoot.openApplicationRequested(
                                       settingsRoot.selectedAppId)
                    }

                    MetroButton {
                        width: parent.width
                        height: 54
                        text: settingsRoot.appText("reset")
                        fontSize: 18
                        outline: true
                        onClicked: settingsRoot.resetApplicationData(
                                       settingsRoot.selectedAppId)
                    }

                    Text {
                        width: parent.width
                        text: settingsRoot.appResetMessage
                        visible: text.length > 0
                        color: App.accentColor
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        wrapMode: Text.WordWrap
                    }
                }

                // -------------------------------------------------- about
                Column {
                    width: parent.width
                    spacing: 12
                    visible: settingsRoot.isPage("about")

                    Text {
                        width: parent.width
                        text: App.tr("settingsAboutDevice", App.languageCode)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                    }

                    Repeater {
                        model: settingsRoot.aboutItems

                        delegate: Item {
                            id: aboutRow
                            required property var modelData

                            width: parent.width
                            height: aboutText.height

                            Column {
                                id: aboutText
                                width: parent.width
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: aboutRow.modelData.label
                                    color: "#8E8E8E"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: aboutRow.modelData.value
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 18
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }

                    MetroButton {
                        width: parent.width
                        height: 40
                        text: App.tr("restartOobe", App.languageCode)
                        fontSize: 15
                        outline: true
                        onClicked: settingsRoot.restartOobeRequested()
                    }
                }
            }
        }
    }

    // ------------------------------------------------ Wi-Fi password dialog
    // Sits above the settings page but below the shell-wide VirtualKeyboard
    // (z: 90 in DesktopPlaceholder), which opens as soon as the TextField has
    // focus.  The TextField is a real QML TextField, so the keyboard's focus
    // polling works exactly as it does for the PIN/password fields above.
    Item {
        id: wifiConnectDialog
        z: 80
        anchors.fill: parent
        visible: settingsRoot.wifiDialogOpen

        Rectangle {
            anchors.fill: parent
            color: "#CC000000"

            MouseArea {
                anchors.fill: parent
                onClicked: settingsRoot.closeWifiDialog()
            }
        }

        Rectangle {
            id: wifiDialogPanel
            width: Math.min(parent.width - 48, 440)
            height: wifiDialogColumn.height + 40
            anchors.centerIn: parent
            color: "#1B1B1B"
            border.width: 1
            border.color: "#3A3A3A"

            Column {
                id: wifiDialogColumn
                x: 20
                y: 20
                width: parent.width - 40
                spacing: 12

                Text {
                    width: parent.width
                    text: settingsRoot.uiText("Connect to Wi-Fi",
                                              "Подключение к Wi-Fi")
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 22
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: settingsRoot.wifiDialogSsid
                    color: App.accentColor
                    font.family: Theme.fontFamily
                    font.pixelSize: 17
                    elide: Text.ElideRight
                }

                TextField {
                    id: wifiPasswordField
                    width: parent.width
                    height: 44
                    text: settingsRoot.wifiDialogPassword
                    echoMode: TextInput.Password
                    placeholderText: settingsRoot.wifiDialogSecured
                                     ? settingsRoot.uiText("Network password",
                                                           "Пароль сети")
                                     : settingsRoot.uiText("Open network (no password)",
                                                           "Открытая сеть (без пароля)")
                    enabled: settingsRoot.wifiDialogSecured
                    inputMethodHints: Qt.ImhNoAutoUppercase
                                      | Qt.ImhNoPredictiveText
                                      | Qt.ImhSensitiveData
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 18
                    selectByMouse: true
                    background: Rectangle {
                        color: "#151515"
                        border.width: 1
                        border.color: wifiPasswordField.activeFocus
                                      ? App.accentColor : "#363636"
                    }
                    onTextChanged: settingsRoot.wifiDialogPassword = text
                }

                Text {
                    width: parent.width
                    text: settingsRoot.wifiDialogStatus
                    visible: text.length > 0
                    color: "#8E8E8E"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    wrapMode: Text.WordWrap
                }

                MetroButton {
                    width: parent.width
                    height: 48
                    text: settingsRoot.uiText("Connect", "Подключить")
                    fontSize: 17
                    onClicked: settingsRoot.submitWifiConnection()
                }

                MetroButton {
                    width: parent.width
                    height: 44
                    text: settingsRoot.uiText("Cancel", "Отмена")
                    fontSize: 16
                    outline: true
                    onClicked: settingsRoot.closeWifiDialog()
                }
            }
        }

        onVisibleChanged: {
            if (visible) {
                wifiPasswordField.text = settingsRoot.wifiDialogPassword
                wifiPasswordField.forceActiveFocus()
            } else {
                wifiPasswordField.focus = false
            }
        }
    }
}
