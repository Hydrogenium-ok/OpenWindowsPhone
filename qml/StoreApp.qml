pragma ComponentBehavior: Bound
import QtQuick
import "components"

/*!
  Windows Phone 8.1 style Store.

  The catalogue comes from F-Droid (cached by main.py), the starter list is
  curated for OWP, and every install goes through Waydroid.  Android apps are
  launched as native windows (multi-window mode), so no Android launcher or
  desktop is shown.
*/
MetroPivotPage {
    id: store
    objectName: "storeApp"
    clip: true

    // Offline starter catalogue.  Mirrors _STARTER_APPS in main.py so the
    // Store is never blank, even when launched directly with qml6 or before
    // the F-Droid index has been downloaded.
    readonly property var fallbackCatalog: [
        {
            "appId": "newpipe",
            "packageName": "org.schabi.newpipe",
            "name": "NewPipe",
            "developer": "Team NewPipe",
            "category": "multimedia",
            "summary": "Lightweight YouTube frontend without Google services.",
            "description": "A lightweight YouTube frontend for Android. Play videos and music, download audio or video, and follow channels without Google services. Subscriptions, playlists and background playback work without a Google account or proprietary libraries.",
            "version": "latest",
            "size": 0,
            "apkUrl": "",
            "icon": "",
            "featured": true
        },
        {
            "appId": "vlc",
            "packageName": "org.videolan.vlc",
            "name": "VLC for Android",
            "developer": "VideoLAN",
            "category": "multimedia",
            "summary": "Plays almost any audio and video format.",
            "description": "A free and open source cross-platform multimedia player that plays most video and audio formats without extra codecs. It supports playlists, subtitles, network streams and audio-only playback.",
            "version": "latest",
            "size": 0,
            "apkUrl": "",
            "icon": "",
            "featured": true
        },
        {
            "appId": "kore",
            "packageName": "org.xbmc.kore",
            "name": "Kore",
            "developer": "XBMC Foundation",
            "category": "multimedia",
            "summary": "Official Kodi remote control.",
            "description": "The official remote control for Kodi. Browse your media library, control playback and manage your Kodi media center. It can also start and stop the Kodi application on the local network.",
            "version": "latest",
            "size": 0,
            "apkUrl": "",
            "icon": "",
            "featured": false
        },
        {
            "appId": "termux",
            "packageName": "com.termux",
            "name": "Termux",
            "developer": "Termux",
            "category": "development",
            "summary": "Terminal emulator and Linux environment.",
            "description": "A terminal emulator and Linux environment for Android, with a full package manager and support for common command line tools. It can run scripts, edit files and install many command line packages.",
            "version": "latest",
            "size": 0,
            "apkUrl": "",
            "icon": "",
            "featured": true
        },
        {
            "appId": "organicmaps",
            "packageName": "app.organicmaps",
            "name": "Organic Maps",
            "developer": "Organic Maps",
            "category": "navigation",
            "summary": "Offline maps and navigation without tracking.",
            "description": "Offline maps and navigation for hiking, biking and driving. Privacy-focused, with no tracking and no ads. Maps can be downloaded for entire regions and used without a connection.",
            "version": "latest",
            "size": 0,
            "apkUrl": "",
            "icon": "",
            "featured": true
        },
        {
            "appId": "fdroid",
            "packageName": "org.fdroid.fdroid",
            "name": "F-Droid",
            "developer": "F-Droid Limited",
            "category": "system",
            "summary": "Catalogue of free and open source Android apps.",
            "description": "An installable catalogue of free and open source Android applications. Browse, install and keep apps up to date. F-Droid only distributes apps built from publicly available source code.",
            "version": "latest",
            "size": 0,
            "apkUrl": "",
            "icon": "",
            "featured": false
        },
        {
            "appId": "antennapod",
            "packageName": "de.danoeh.antennapod",
            "name": "AntennaPod",
            "developer": "AntennaPod",
            "category": "multimedia",
            "summary": "Open source podcast manager.",
            "description": "A podcast manager for Android. Subscribe to feeds, stream or download episodes and control playback with a sleep timer. It also supports playback speed control and automatic episode cleanup.",
            "version": "latest",
            "size": 0,
            "apkUrl": "",
            "icon": "",
            "featured": false
        },
        {
            "appId": "keepassdx",
            "packageName": "com.kunzisoft.keepass.libre",
            "name": "KeePassDX",
            "developer": "Kunzisoft",
            "category": "security",
            "summary": "Secure KeePass-compatible password manager.",
            "description": "A secure and open source password manager compatible with KeePass databases. Fill credentials with the built-in keyboard. Databases stay encrypted and can be unlocked with a key file or biometrics.",
            "version": "latest",
            "size": 0,
            "apkUrl": "",
            "icon": "",
            "featured": false
        },
        {
            "appId": "fossify-gallery",
            "packageName": "org.fossify.gallery",
            "name": "Fossify Gallery",
            "developer": "Fossify",
            "category": "multimedia",
            "summary": "Fast and private photo and video gallery.",
            "description": "A simple, fast and privacy-friendly photo and video gallery with editing, slideshow and widget support. It also offers folder sorting, favourites and basic image adjustments.",
            "version": "latest",
            "size": 0,
            "apkUrl": "",
            "icon": "",
            "featured": false
        },
        {
            "appId": "fossify-messages",
            "packageName": "org.fossify.messages",
            "name": "Fossify Messages",
            "developer": "Fossify",
            "category": "communication",
            "summary": "Lightweight open source SMS and MMS messenger.",
            "description": "A lightweight open source SMS and MMS messenger with a clean interface, blocking and backup support. Messages can be searched, archived and exported without cloud services.",
            "version": "latest",
            "size": 0,
            "apkUrl": "",
            "icon": "",
            "featured": false
        }
    ]

    property var appCatalog: fallbackCatalog
    property var installedApps: []
    // appId -> { percent, status, message }
    property var installState: ({})
    property var selectedApp: null
    property string query: ""
    property string categoryFilter: ""

    signal installedAppRegistered(string appId)

    readonly property bool detailOpen: selectedApp !== null

    appTitle: App.tr("storeTitle", App.languageCode)
    tabs: [
        App.tr("storeTabFeatured", App.languageCode),
        App.tr("storeTabApps", App.languageCode),
        App.tr("storeTabInstalled", App.languageCode)
    ]
    pages: [featuredPage, catalogPage, installedPage]

    function tr(key) {
        return App.tr(key, App.languageCode)
    }

    // ------------------------------------------------------------ data
    function refreshCatalog() {
        var catalog = []
        if (App.hasSystemLauncher()) {
            if (typeof systemLauncher.getStoreCatalog === "function")
                catalog = systemLauncher.getStoreCatalog() || []
            else if (systemLauncher.storeCatalog !== undefined)
                catalog = systemLauncher.storeCatalog || []
        }
        appCatalog = catalog.length > 0 ? catalog : fallbackCatalog
    }

    function refreshInstalled() {
        installedApps = App.installedAndroidApps()
    }

    function refreshAll() {
        refreshCatalog()
        refreshInstalled()
    }

    function featuredList() {
        const result = []
        for (let i = 0; i < appCatalog.length; ++i) {
            if (appCatalog[i].featured)
                result.push(appCatalog[i])
        }
        return result.length > 0 ? result : appCatalog.slice(0, 6)
    }

    function categoryList() {
        const seen = {}
        const result = [
            { "key": "", "label": tr("storeAllCategories") },
            { "key": "__metro__", "label": "Metro UI" }
        ]
        for (let i = 0; i < appCatalog.length; ++i) {
            const key = String(appCatalog[i].category || "other")
            if (seen[key])
                continue
            seen[key] = true
            result.push({ "key": key, "label": categoryLabel(key) })
        }
        result.sort(function(a, b) {
            if (a.key === "") return -1
            if (b.key === "") return 1
            if (a.key === "__metro__") return -1
            if (b.key === "__metro__") return 1
            return a.label.localeCompare(b.label)
        })
        return result
    }

    function categoryLabel(key) {
        if (!key)
            return tr("storeAllCategories")
        const text = String(key).replace(/[_-]/g, " ")
        return text.charAt(0).toUpperCase() + text.slice(1)
    }

    function filteredCatalog() {
        const needle = query.trim().toLowerCase()
        const category = categoryFilter
        const result = []
        for (let i = 0; i < appCatalog.length; ++i) {
            const app = appCatalog[i]
            if (category === "__metro__") {
                if (!isMetroFriendly(app))
                    continue
            } else if (category.length > 0
                    && String(app.category || "other") !== category)
                continue
            if (needle.length > 0) {
                const haystack = (String(app.name || "") + " "
                                  + String(app.developer || "") + " "
                                  + String(app.packageName || "") + " "
                                  + String(app.category || "")).toLowerCase()
                if (haystack.indexOf(needle) === -1)
                    continue
            }
            result.push(app)
        }
        return result
    }

    function findApp(appId) {
        for (let i = 0; i < appCatalog.length; ++i) {
            if (String(appCatalog[i].appId) === String(appId))
                return appCatalog[i]
        }
        return null
    }

    function installedRecord(app) {
        if (!app)
            return null
        const packageName = String(app.packageName || "")
        for (let i = 0; i < installedApps.length; ++i) {
            if (String(installedApps[i].packageName) === packageName)
                return installedApps[i]
        }
        return null
    }

    function isInstalled(app) {
        return installedRecord(app) !== null
    }

    function stateFor(app) {
        if (!app)
            return undefined
        return installState[String(app.appId)]
    }

    function isBusy(app) {
        const state = stateFor(app)
        if (!state)
            return false
        return state.status === "preparing" || state.status === "connecting"
                || state.status === "downloading" || state.status === "installing"
    }

    function percentFor(app) {
        const state = stateFor(app)
        return state && state.percent !== undefined
                ? Math.max(0, Math.min(100, Number(state.percent))) : 0
    }

    function statusText(app) {
        const state = stateFor(app)
        if (!state)
            return ""
        switch (state.status) {
        case "preparing":  return tr("storePreparing")
        case "connecting": return tr("storeConnecting")
        case "downloading": return tr("storeDownloading")
        case "installing": return tr("storeInstalling")
        case "installed":  return tr("storeInstalledSuccess")
        case "failed":
            return state.message && state.message.length > 0
                    ? String(state.message) : tr("storeFailed")
        default: return String(state.status)
        }
    }

    function updateInstall(appId, percent, status, message) {
        const next = Object.assign({}, installState)
        next[String(appId)] = {
            "percent": percent,
            "status": status,
            "message": message !== undefined ? message : ""
        }
        installState = next
    }

    function formatSize(bytes) {
        const value = Number(bytes || 0)
        if (value <= 0)
            return "—"
        if (value >= 1048576)
            return (value / 1048576).toFixed(1) + " MB"
        if (value >= 1024)
            return Math.round(value / 1024) + " KB"
        return value + " B"
    }

    function metaLine(app) {
        if (!app)
            return ""
        const parts = []
        if (app.version)
            parts.push("v" + String(app.version))
        parts.push(categoryLabel(String(app.category || "other")))
        parts.push(formatSize(app.size))
        return parts.join("  •  ")
    }

    // --------------------------------------------------------- actions
    function openDetail(app) {
        if (!app)
            return
        selectedApp = app
        detailCard.openPage()
    }

    function closeDetail() {
        detailCard.closePage()
    }

    function installApp(app) {
        if (!app || isBusy(app))
            return
        if (!App.hasSystemLauncher()) {
            updateInstall(app.appId, 0, "failed", tr("storeWaydroidMissing"))
            return
        }
        updateInstall(app.appId, 0, "preparing", "")
        systemLauncher.installWaydroidApp(String(app.appId),
                                          String(app.packageName || ""),
                                          String(app.apkUrl || ""))
        // Installation happens in the background. Leave the full-screen
        // detail card so the catalogue stays scrollable while the progress
        // is shown locally on the app's row/button.
        if (selectedApp !== null
                && String(selectedApp.appId) === String(app.appId))
            closeDetail()
    }

    //! Compact local label for an install button / catalogue row.
    function installLabel(app) {
        if (isInstalled(app))
            return tr("storeOpen")
        if (isBusy(app))
            return statusText(app) + "  " + percentFor(app) + "%"
        return tr("storeInstall")
    }

    //! Completion notification for a background installation.
    function notifyInstallFinished(appId, success, message) {
        if (!App.hasSystemLauncher())
            return
        const app = findApp(appId)
        const name = app !== null
                ? String(app.name || app.packageName || appId)
                : String(appId)
        const title = success ? tr("storeInstalledSuccess") : tr("storeFailed")
        const body = success ? name
                             : (message !== undefined && String(message).length > 0
                                ? String(message) : name)
        systemLauncher.pushNotification(
            "store", App.tr("appStore", App.languageCode), title, body)
    }

    function openApp(app) {
        if (!app || !App.hasSystemLauncher())
            return
        systemLauncher.launchWaydroidApp(String(app.packageName || ""))
    }

    function openInstalled(item) {
        if (!item || !App.hasSystemLauncher())
            return
        systemLauncher.launchWaydroidApp(String(item.packageName || ""))
    }

    function uninstallLabel() {
        return App.languageCode === "ru" ? "Удалить" : "Uninstall"
    }

    function clearInstallState(appId) {
        const next = Object.assign({}, installState)
        delete next[String(appId)]
        installState = next
    }

    function uninstallPackage(packageName, appId) {
        const packageId = String(packageName || "")
        if (packageId.length === 0 || !App.hasSystemLauncher())
            return false
        const removed = systemLauncher.uninstallApp(packageId)
        if (removed) {
            clearInstallState(appId !== undefined ? appId : packageId)
            refreshInstalled()
        }
        return removed
    }

    function uninstallInstalled(item) {
        if (!item)
            return false
        return uninstallPackage(item.packageName,
                                item.appId !== undefined ? item.appId : item.id)
    }

    function pinInstalled(item) {
        if (!item)
            return
        App.togglePin({
            "id": String(item.id),
            "name": String(item.name || item.packageName),
            "icon": "",
            "exec": String(item.packageName || ""),
            "kind": "android"
        })
    }

    function isPinned(item) {
        return item ? App.isPinned(String(item.id)) : false
    }

    function isMetroFriendly(item) {
        if (!item)
            return false
        var key = (String(item.appId || "") + " " + String(item.packageName || "") + " " + String(item.name || "")).toLowerCase()
        return key.indexOf("metro") !== -1 || key.indexOf("auxio") !== -1
               || key.indexOf("fossify") !== -1 || key.indexOf("feeder") !== -1
               || key.indexOf("nekogram") !== -1 || key.indexOf("unigram") !== -1
               || key.indexOf("tasks") !== -1 || key.indexOf("newpipe") !== -1
    }

    function handleBack() {
        if (detailOpen) {
            closeDetail()
            return true
        }
        if (currentIndex !== 0) {
            goToIndex(0)
            return true
        }
        return false
    }

    Component.onCompleted: refreshAll()
    onVisibleChanged: {
        if (visible) {
            refreshInstalled()
            if (appCatalog.length === 0)
                refreshCatalog()
        }
    }

    Connections {
        target: App.hasSystemLauncher() ? systemLauncher : null

        function onInstallProgress(appId, percent, status) {
            store.updateInstall(appId, percent, status, "")
        }

        function onInstallFinished(appId, success, message) {
            if (success) {
                store.updateInstall(appId, 100, "installed", "")
                store.refreshInstalled()
                // The backend persists the package in installed_apps.json
                // before emitting installFinished.  Notify the shared app
                // list immediately, even if the user never taps Open here.
                store.installedAppRegistered(String(appId))
            } else {
                store.updateInstall(appId, 0, "failed", message)
            }
            store.notifyInstallFinished(appId, success, message)
        }

        function onCatalogUpdated() {
            store.refreshCatalog()
        }

        function onInstalledAppsChanged() {
            store.refreshInstalled()
        }
    }

    // ------------------------------------------------------- featured page
    Component {
        id: featuredPage

        Item {
            id: featuredRoot
            anchors.fill: parent

            Flickable {
                anchors.fill: parent
                contentWidth: width
                contentHeight: featuredColumn.height + 32
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: featuredColumn
                    x: 16
                    y: 16
                    width: parent.width - 32
                    spacing: 12

                    Text {
                        width: parent.width
                        text: store.tr("storeFeaturedHint")
                        color: "#9A9A9A"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                    }

                    Repeater {
                        model: store.featuredList()

                        delegate: Rectangle {
                            id: featuredCard

                            required property var modelData

                            readonly property bool installed:
                                    store.isInstalled(featuredCard.modelData)

                            width: featuredColumn.width
                            height: 142
                            color: Qt.rgba(App.accentColor.r, App.accentColor.g,
                                           App.accentColor.b, 0.20)
                            border.width: 1
                            border.color: Qt.rgba(App.accentColor.r,
                                                  App.accentColor.g,
                                                  App.accentColor.b, 0.55)

                            Rectangle {
                                id: featuredIconBox
                                x: 14
                                y: 14
                                width: 64
                                height: 64
                                color: App.accentColor

                                Image {
                                    id: featuredIcon
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    source: featuredCard.modelData.icon || ""
                                    fillMode: Image.PreserveAspectFit
                                    sourceSize.width: 96
                                    sourceSize.height: 96
                                    visible: status === Image.Ready
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: featuredIcon.status !== Image.Ready
                                    text: String(featuredCard.modelData.name || "?")
                                          .trim().substring(0, 2).toUpperCase()
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamilyLight
                                    font.pixelSize: 24
                                }
                            }

                            Text {
                                anchors.left: featuredIconBox.right
                                anchors.leftMargin: 14
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                anchors.top: parent.top
                                anchors.topMargin: 12
                                text: String(featuredCard.modelData.name || "")
                                color: "#FFFFFF"
                                font.family: Theme.fontFamilyLight
                                font.pixelSize: 22
                                elide: Text.ElideRight
                            }

                            Text {
                                anchors.left: featuredIconBox.right
                                anchors.leftMargin: 14
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                anchors.top: parent.top
                                anchors.topMargin: 42
                                text: String(featuredCard.modelData.developer || "")
                                color: "#BFBFBF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }

                            Text {
                                anchors.left: featuredIconBox.right
                                anchors.leftMargin: 14
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                anchors.top: parent.top
                                anchors.topMargin: 62
                                text: String(featuredCard.modelData.description
                                             || featuredCard.modelData.summary || "")
                                color: "#E0E0E0"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 16
                                anchors.right: featuredAction.left
                                anchors.rightMargin: 10
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 12
                                text: featuredCard.installed
                                      ? store.tr("storeInstalledLabel")
                                      : (store.isBusy(featuredCard.modelData)
                                         ? store.installLabel(featuredCard.modelData)
                                         : store.metaLine(featuredCard.modelData))
                                color: featuredCard.installed ? App.accentColor
                                       : (store.isBusy(featuredCard.modelData)
                                          ? "#FFFFFF" : "#8C8C8C")
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }

                            // Local, non-blocking install action/progress.
                            Rectangle {
                                id: featuredAction
                                z: 1
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 10
                                width: 92
                                height: 30
                                color: store.isBusy(featuredCard.modelData)
                                       ? Qt.rgba(App.accentColor.r,
                                                 App.accentColor.g,
                                                 App.accentColor.b, 0.55)
                                       : App.accentColor

                                Text {
                                    anchors.centerIn: parent
                                    text: store.isInstalled(featuredCard.modelData)
                                          ? store.tr("storeOpen")
                                          : (store.isBusy(featuredCard.modelData)
                                             ? store.percentFor(
                                                   featuredCard.modelData) + "%"
                                             : store.tr("storeInstall"))
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        if (store.isInstalled(featuredCard.modelData))
                                            store.openApp(featuredCard.modelData)
                                        else if (!store.isBusy(featuredCard.modelData))
                                            store.installApp(featuredCard.modelData)
                                    }
                                }
                            }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 3
                                color: "#2A2A2A"
                                visible: store.isBusy(featuredCard.modelData)

                                Rectangle {
                                    width: parent.width
                                           * store.percentFor(featuredCard.modelData)
                                           / 100
                                    height: parent.height
                                    color: App.accentColor
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: store.openDetail(featuredCard.modelData)
                            }
                        }
                    }
                }
            }
        }
    }

    // -------------------------------------------------------- catalog page
    Component {
        id: catalogPage

        Item {
            id: catalogRoot
            anchors.fill: parent

            Rectangle {
                id: storeSearchBar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 14
                height: 42
                color: "#141414"
                border.width: 1
                border.color: "#2E2E2E"

                TextInput {
                    id: storeSearchInput
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    selectByMouse: true
                    clip: true
                    onTextChanged: store.query = text
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: store.tr("storeSearchApps")
                    color: "#808080"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    visible: storeSearchInput.text.length === 0
                }
            }

            Flickable {
                id: categoryStrip
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: storeSearchBar.bottom
                anchors.topMargin: 8
                height: 34
                contentWidth: categoryRow.width
                clip: true
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: categoryRow
                    spacing: 8

                    Repeater {
                        model: store.categoryList()

                        delegate: Rectangle {
                            id: categoryChip

                            required property var modelData

                            readonly property bool active:
                                    store.categoryFilter === modelData.key

                            width: categoryText.implicitWidth + 22
                            height: 30
                            color: categoryChip.active ? App.accentColor
                                                       : "#141414"
                            border.width: 1
                            border.color: categoryChip.active ? App.accentColor
                                                             : "#333333"

                            Text {
                                id: categoryText
                                anchors.centerIn: parent
                                text: String(categoryChip.modelData.label || "")
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: store.categoryFilter =
                                           String(categoryChip.modelData.key || "")
                            }
                        }
                    }
                }
            }

            ListView {
                id: catalogList
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: categoryStrip.bottom
                anchors.topMargin: 8
                anchors.bottom: parent.bottom
                clip: true
                model: store.filteredCatalog()
                spacing: 0

                delegate: Rectangle {
                    id: catalogRow

                    required property var modelData

                    readonly property bool installed:
                            store.isInstalled(catalogRow.modelData)
                    readonly property bool busy:
                            store.isBusy(catalogRow.modelData)

                    width: ListView.view.width
                    height: 84
                    color: "#000000"

                    Rectangle {
                        id: catalogIconBox
                        x: 16
                        width: 44
                        height: 44
                        anchors.verticalCenter: parent.verticalCenter
                        color: App.accentColor

                        Image {
                            id: catalogIcon
                            anchors.fill: parent
                            anchors.margins: 6
                            source: catalogRow.modelData.icon || ""
                            fillMode: Image.PreserveAspectFit
                            sourceSize.width: 64
                            sourceSize.height: 64
                            visible: status === Image.Ready
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: catalogIcon.status !== Image.Ready
                            text: String(catalogRow.modelData.name || "?")
                                  .trim().substring(0, 2).toUpperCase()
                            color: "#FFFFFF"
                            font.family: Theme.fontFamilyLight
                            font.pixelSize: 18
                        }
                    }

                    Column {
                        anchors.left: catalogIconBox.right
                        anchors.leftMargin: 14
                        anchors.right: catalogAction.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            width: parent.width
                            text: String(catalogRow.modelData.name || "")
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 16
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: String(catalogRow.modelData.summary
                                         || catalogRow.modelData.description || "")
                            visible: text.length > 0
                            color: "#B8B8B8"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        Text {
                            width: parent.width
                            text: catalogRow.busy
                                  ? store.installLabel(catalogRow.modelData)
                                  : (store.categoryLabel(
                                        String(catalogRow.modelData.category || "other"))
                                     + "  •  " + store.formatSize(
                                         catalogRow.modelData.size)
                                     + (store.isMetroFriendly(catalogRow.modelData) ? "  •  METRO UI" : "")
                                     + (catalogRow.installed ? "  •  "
                                        + store.tr("storeInstalledLabel") : ""))
                            color: catalogRow.busy || catalogRow.installed
                                   ? App.accentColor : "#8C8C8C"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    // Local install button/progress, independent of the rest
                    // of the catalogue: the row stays scrollable and other
                    // cards can be opened while the install runs.
                    Rectangle {
                        id: catalogAction
                        z: 1
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: 86
                        height: 32
                        color: catalogRow.busy
                               ? Qt.rgba(App.accentColor.r, App.accentColor.g,
                                          App.accentColor.b, 0.55)
                               : App.accentColor

                        Text {
                            anchors.centerIn: parent
                            text: catalogRow.installed
                                  ? store.tr("storeOpen")
                                  : (catalogRow.busy
                                     ? store.percentFor(catalogRow.modelData) + "%"
                                     : store.tr("storeInstall"))
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (catalogRow.installed)
                                    store.openApp(catalogRow.modelData)
                                else if (!catalogRow.busy)
                                    store.installApp(catalogRow.modelData)
                            }
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 2
                        color: "#2A2A2A"
                        visible: catalogRow.busy

                        Rectangle {
                            width: parent.width
                                   * store.percentFor(catalogRow.modelData) / 100
                            height: parent.height
                            color: App.accentColor
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: store.openDetail(catalogRow.modelData)
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                width: parent.width - 64
                horizontalAlignment: Text.AlignHCenter
                text: store.tr("storeNoResults")
                color: "#808080"
                font.family: Theme.fontFamily
                font.pixelSize: 14
                wrapMode: Text.WordWrap
                visible: catalogList.count === 0
            }
        }
    }

    // ------------------------------------------------------ installed page
    Component {
        id: installedPage

        Item {
            id: installedRoot
            anchors.fill: parent

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 14
                spacing: 4

                Text {
                    width: parent.width
                    text: store.tr("storeInstalledHint")
                    color: "#9A9A9A"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                }

                Text {
                    width: parent.width
                    text: store.installedApps.length
                    color: App.accentColor
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 26
                }
            }

            ListView {
                id: installedList
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: 78
                anchors.bottom: parent.bottom
                clip: true
                model: store.installedApps
                spacing: 0

                delegate: Rectangle {
                    id: installedRow

                    required property var modelData

                    width: ListView.view.width
                    height: 68
                    color: "#000000"

                    Rectangle {
                        id: installedIconBox
                        x: 16
                        width: 44
                        height: 44
                        anchors.verticalCenter: parent.verticalCenter
                        color: Qt.rgba(App.accentColor.r, App.accentColor.g,
                                       App.accentColor.b, 0.85)

                        Text {
                            anchors.centerIn: parent
                            text: String(installedRow.modelData.name || "?")
                                  .charAt(0).toUpperCase()
                            color: "#FFFFFF"
                            font.family: Theme.fontFamilyLight
                            font.pixelSize: 22
                        }
                    }

                    Column {
                        anchors.left: installedIconBox.right
                        anchors.leftMargin: 14
                        anchors.right: installedRemove.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3

                        Text {
                            width: parent.width
                            text: String(installedRow.modelData.name || "")
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 16
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: String(installedRow.modelData.packageName || "")
                            color: "#8C8C8C"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    Rectangle {
                        id: installedRemove
                        anchors.right: installedPin.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 74
                        height: 32
                        color: "#8E1B12"

                        Text {
                            anchors.centerIn: parent
                            text: store.uninstallLabel()
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: store.uninstallInstalled(
                                           installedRow.modelData)
                        }
                    }

                    Rectangle {
                        id: installedPin
                        anchors.right: installedOpen.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 30
                        height: 32
                        color: store.isPinned(installedRow.modelData)
                               ? App.accentColor : "transparent"
                        border.width: 1
                        border.color: store.isPinned(installedRow.modelData)
                                      ? App.accentColor : "#4DFFFFFF"

                        Text {
                            anchors.centerIn: parent
                            text: store.isPinned(installedRow.modelData)
                                  ? "\u2713" : "+"
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 17
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: store.pinInstalled(installedRow.modelData)
                        }
                    }

                    Rectangle {
                        id: installedOpen
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 68
                        height: 34
                        color: App.accentColor

                        Text {
                            anchors.centerIn: parent
                            text: store.tr("storeOpen")
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: store.openInstalled(installedRow.modelData)
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                width: parent.width - 64
                horizontalAlignment: Text.AlignHCenter
                text: store.tr("storeNoInstalled")
                color: "#808080"
                font.family: Theme.fontFamily
                font.pixelSize: 14
                wrapMode: Text.WordWrap
                visible: installedList.count === 0
            }
        }
    }

    // -------------------------------------------------------- detail card
    MetroSubpage {
        id: detailCard

        anchors.fill: parent
        z: 50
        onClosed: store.selectedApp = null

        readonly property var app: store.selectedApp

        Rectangle {
            anchors.fill: parent
            color: "#000000"
        }

        Rectangle {
            id: detailHeader
            anchors.top: parent.top
            anchors.topMargin: 36
            width: parent.width
            height: 52
            color: "#000000"
            z: 20

            Rectangle {
                id: detailBack
                x: 4
                anchors.verticalCenter: parent.verticalCenter
                width: 48
                height: 48
                color: "transparent"
                z: 20

                Text {
                    anchors.centerIn: parent
                    text: "\u2190"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 24
                }

                MouseArea {
                    anchors.fill: parent
                    z: 20
                    onClicked: store.closeDetail()
                }
            }

            Text {
                anchors.left: detailBack.right
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: store.tr("storeTitle")
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Bold
            }
        }

        Flickable {
            id: detailScroll
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: detailHeader.bottom
            anchors.bottom: detailActions.top
            contentWidth: width
            contentHeight: detailColumn.height + 32
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: detailColumn
                x: 16
                y: 8
                width: parent.width - 32
                spacing: 12

                Row {
                    width: parent.width
                    spacing: 14

                    Rectangle {
                        id: detailIconBox
                        width: 82
                        height: 82
                        color: App.accentColor

                        Image {
                            id: detailIcon
                            anchors.fill: parent
                            anchors.margins: 9
                            source: detailCard.app ? (detailCard.app.icon || "") : ""
                            fillMode: Image.PreserveAspectFit
                            sourceSize.width: 128
                            sourceSize.height: 128
                            visible: status === Image.Ready
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: detailIcon.status !== Image.Ready
                            text: detailCard.app
                                  ? String(detailCard.app.name || "?")
                                    .trim().substring(0, 2).toUpperCase()
                                  : ""
                            color: "#FFFFFF"
                            font.family: Theme.fontFamilyLight
                            font.pixelSize: 30
                        }
                    }

                    Column {
                        width: parent.width - detailIconBox.width - 14
                        anchors.verticalCenter: detailIconBox.verticalCenter
                        spacing: 4

                        Text {
                            width: parent.width
                            text: detailCard.app ? String(detailCard.app.name || "") : ""
                            color: "#FFFFFF"
                            font.family: Theme.fontFamilyLight
                            font.pixelSize: 26
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: detailCard.app
                                  ? String(detailCard.app.developer || "") : ""
                            color: "#BFBFBF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            width: badgeText.implicitWidth + 16
                            height: 22
                            color: "#1A1A1A"
                            border.width: 1
                            border.color: App.accentColor

                            Text {
                                id: badgeText
                                anchors.centerIn: parent
                                text: store.tr("storeBadge")
                                color: App.accentColor
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    text: detailCard.app ? store.metaLine(detailCard.app) : ""
                    color: "#8C8C8C"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                }

                Text {
                    width: parent.width
                    text: detailCard.app
                          ? String(detailCard.app.description
                                   || detailCard.app.summary || "") : ""
                    color: "#E6E6E6"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    lineHeight: 1.25
                    wrapMode: Text.WordWrap
                }

                Text {
                    width: parent.width
                    text: store.tr("storeSource")
                    color: "#666666"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                }

                Text {
                    width: parent.width
                    text: store.tr("storeLaunchHint")
                    color: "#666666"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                }
            }
        }

        Rectangle {
            id: detailActions
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 96
            color: "#0A0A0A"

            Text {
                id: detailStatus
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 8
                text: store.statusText(detailCard.app)
                color: {
                    const state = store.stateFor(detailCard.app)
                    if (state && state.status === "failed")
                        return "#FF6B6B"
                    return "#BFBFBF"
                }
                font.family: Theme.fontFamily
                font.pixelSize: 12
                elide: Text.ElideRight
                visible: text.length > 0
            }

            Rectangle {
                id: detailProgressTrack
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.top: parent.top
                anchors.topMargin: 30
                height: 3
                color: "#2A2A2A"
                visible: store.isBusy(detailCard.app)

                Rectangle {
                    width: detailProgressTrack.width
                           * store.percentFor(detailCard.app) / 100
                    height: parent.height
                    color: App.accentColor
                }
            }

            Rectangle {
                id: detailActionButton
                anchors.left: parent.left
                anchors.right: store.isInstalled(detailCard.app)
                                 ? detailUninstallButton.left : parent.right
                anchors.leftMargin: 16
                anchors.rightMargin: store.isInstalled(detailCard.app) ? 8 : 16
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 12
                height: 46
                color: store.isInstalled(detailCard.app)
                       ? App.accentColor
                       : Qt.rgba(App.accentColor.r, App.accentColor.g,
                                  App.accentColor.b, store.isBusy(detailCard.app)
                                  ? 0.45 : 1.0)

                Text {
                    anchors.centerIn: parent
                    text: store.installLabel(detailCard.app)
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 16
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (store.isInstalled(detailCard.app))
                            store.openApp(detailCard.app)
                        else if (!store.isBusy(detailCard.app))
                            store.installApp(detailCard.app)
                    }
                }
            }

            Rectangle {
                id: detailUninstallButton
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 12
                width: 112
                height: 46
                visible: store.isInstalled(detailCard.app)
                color: "#8E1B12"

                Text {
                    anchors.centerIn: parent
                    text: store.uninstallLabel()
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: store.uninstallInstalled(detailCard.app)
                }
            }
        }
    }
}
