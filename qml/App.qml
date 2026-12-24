// Note: the linter does not associate a locally declared qmldir singleton
// with the singleton file itself when linting it directly (false positive);
// the runtime import through qmldir works, see qmldir.
pragma Singleton
import QtQuick
import QtMultimedia
// qmllint-disable import

/*!
  Shared state of the OWP OOBE wizard: accent colour, language,
  user account and Wi-Fi selection. Registered as the `App` singleton
  (see qmldir) so every screen reacts to changes immediately.
*/
QtObject {
    id: app

    // --- first-run setup / persisted state -------------------------------
    property bool oobeCompleted: false
    property bool stateLoaded: false
    property bool restoringState: false

    // --- theme ------------------------------------------------------------
    property color accentColor: "#0078D7"
    property int accentIndex: 0

    // --- system toggles ---------------------------------------------------
    // Shared by the action center and the settings app. A tap in either
    // place changes the same state, so both surfaces always agree.
    property bool wifiEnabled: true
    property bool bluetoothEnabled: false
    property bool airplaneMode: false
    property bool rotationLocked: false
    //! Current screen orientation in degrees: 0, 90 or 270.
    property int orientationAngle: 0
    property bool locationEnabled: false
    property bool quietHours: false
    property bool batterySaver: false
    property bool flashlightEnabled: false
    property bool nightLightEnabled: false

    // --- notification settings -------------------------------------------
    property bool notificationsOnLockScreen: true
    property bool showQuickWifi: true
    property bool showQuickBluetooth: true
    property bool showQuickAirplane: true
    property bool showQuickRotation: true

    // --- start screen background -----------------------------------------
    // Windows Phone 8.1 lets the same wallpaper show through every tile
    // while the area around the tiles stays pure black.
    property bool startBackgroundEnabled: false
    property real tileOpacity: 0.85
    property int startWallpaperPreset: 0
    property string startWallpaperPath: ""
    //! Allow resizing Start tiles beyond the classic 1x1/2x2/4x2 set.
    property bool allowCustomTileSizes: true
    property bool lowSpecMode: false
    property var tileNotifications: ({})
    property int tileNotificationsSeq: 0

    function recordTileNotification(appId, appName, title, body) {
        var map = Object.assign({}, tileNotifications)
        var keys = []
        var aid = String(appId || "").trim().toLowerCase()
        var aname = String(appName || "").trim().toLowerCase()
        if (aid.length > 0) {
            keys.push(aid)
            if (aid.indexOf("waydroid:") !== 0)
                keys.push("waydroid:" + aid)
        }
        if (aname.length > 0 && keys.indexOf(aname) === -1)
            keys.push(aname)
        for (var i = 0; i < keys.length; ++i) {
            var k = keys[i]
            var prev = map[k]
            var nextCount = (prev && prev.count ? prev.count : 0) + 1
            map[k] = {
                "count": nextCount,
                "title": String(title || appName || ""),
                "body": String(body || "")
            }
        }
        tileNotifications = map
        tileNotificationsSeq += 1
    }

    function clearTileNotification(tileId, tileName) {
        var map = Object.assign({}, tileNotifications)
        var changed = false
        var keys = [
            String(tileId || "").trim().toLowerCase(),
            String(tileName || "").trim().toLowerCase()
        ]
        if (keys[0].indexOf("waydroid:") === 0)
            keys.push(keys[0].slice(9))
        for (var i = 0; i < keys.length; ++i) {
            if (keys[i].length > 0 && map[keys[i]] !== undefined) {
                delete map[keys[i]]
                changed = true
            }
        }
        if (changed) {
            tileNotifications = map
            tileNotificationsSeq += 1
        }
    }

    function tileNotificationFor(info) {
        var _seq = tileNotificationsSeq
        if (!info)
            return null
        var idKey = String(info.id || "").trim().toLowerCase()
        if (idKey.length > 0 && tileNotifications[idKey] !== undefined)
            return tileNotifications[idKey]
        if (idKey.indexOf("waydroid:") === 0) {
            var rawPkg = idKey.slice(9)
            if (tileNotifications[rawPkg] !== undefined)
                return tileNotifications[rawPkg]
        }
        var execKey = String(info.exec || "").trim().toLowerCase()
        if (execKey.length > 0 && tileNotifications[execKey] !== undefined)
            return tileNotifications[execKey]
        var nameKey = String(info.name || "").trim().toLowerCase()
        if (nameKey.length > 0 && tileNotifications[nameKey] !== undefined)
            return tileNotifications[nameKey]
        return null
    }

    // --- form factor / adaptive layout ------------------------------------
    //! Manual override: "auto", "phone", "tablet", "fold", "flip".
    property string formFactor: "auto"
    //! Updated by the shell so the singleton can resolve the active mode.
    property real deviceWidth: 0
    property real deviceHeight: 0
    readonly property var formFactorOptions: [
        { "id": "auto",   "en": "Auto",    "ru": "Авто" },
        { "id": "phone",  "en": "Phone",   "ru": "Смартфон" },
        { "id": "tablet", "en": "Tablet",  "ru": "Планшет" },
        { "id": "fold",   "en": "Fold",    "ru": "Fold (развёрнутый)" },
        { "id": "flip",   "en": "Flip",    "ru": "Flip (внешний экран)" }
    ]
    readonly property string activeFormFactor:
        resolvedFormFactor(deviceWidth, deviceHeight, formFactor)

    // --- lock screen ------------------------------------------------------
    property int lockScreenWallpaperPreset: 0
    property string lockScreenWallpaperPath: ""
    //! Idle timeout in seconds; 0 means "never".
    property int lockTimeout: 60

    // --- lock screen security --------------------------------------------
    //! Unlock method: "none", "pin", "pattern" or "password".
    property string lockSecurity: "none"
    property string lockPin: "1234"
    property string lockPassword: ""
    property var lockPattern: [0, 1, 2, 4, 6, 7, 8]

    // --- on-screen keyboard ----------------------------------------------
    //! Codes of the enabled WP8.1 layouts, in switching order.
    property var keyboardLayouts: ["ru", "en"]

    // --- weather ----------------------------------------------------------
    // Last successful Open-Meteo reading. WeatherApp writes these values and
    // the pinned Start screen tile reads them, so the tile stays live.
    property string weatherCity: ""
    property string weatherRegion: ""
    property real weatherLatitude: 0
    property real weatherLongitude: 0
    property real weatherTemperature: 0
    property int weatherCode: -1
    property string weatherCondition: ""
    property double weatherUpdatedAt: 0
    property bool weatherDataValid: false

    // --- alarms -----------------------------------------------------------
    // Alarms & Clock keeps its alarm list here so it survives closing the app
    // and, through saveState(), the whole shell restart.
    property var clockAlarms: [
        { "hour": 7, "minute": 30, "enabled": true },
        { "hour": 9, "minute": 0, "enabled": false }
    ]

    // --- language ---------------------------------------------------------
    property string languageName: "English"
    property string languageCode: "en"

    // --- i18n -------------------------------------------------------------
    readonly property var translationsTable: {
        "en": {
            "welcomeTitle": "Welcome to <font color='{accent}'>OWP</font>",
            "connectToWifi": "Connect to Wi-Fi",
            "skip": "Skip",
            "skipWifiMessage": "Are you sure you want to skip Wi-Fi setup?",
            "yes": "Yes",
            "no": "No",
            "userTitle": "User",
            "usernameLabel": "Username",
            "passwordLabel": "Password",
            "usernameRequired": "Enter a username to continue",
            "skipPasswordMessage": "Are you sure you want to continue without a password?",
            "chooseTheme": "Choose theme",
            "themeHint": "Tap a colour — every accent in OWP changes instantly",
            "setupComplete": "Setup complete",
            "setupCompleteHint": "Tap the checkmark to go to the desktop",
            "desktopTitle": "OWP",
            "desktopSubtitle": "Temporary desktop placeholder",
            "detailLanguage": "Language",
            "detailAccent": "Accent",
            "detailWifi": "Wi-Fi",
            "detailUser": "User",
            "wifiSkipped": "Skipped",
            "wifiNotSetUp": "Not set up",
            "userFallback": "User",
            "restartOobe": "Restart OOBE",
            "desktopPhone": "Phone",
            "desktopWaydroid": "Waydroid",
            "desktopSettings": "Settings",
            "desktopFirefox": "Firefox",
            "desktopCellular": "Cellular",
            "desktopWifi": "Wi-Fi",
            "desktopBluetooth": "Bluetooth",
            "desktopFiles": "Files",
            "desktopCamera": "Camera",
            "desktopMusic": "Music",
            "widgetsPlayer": "Player",
            "widgetsCalendar": "Calendar",
            "widgetsWeather": "Weather",
            "appListSearch": "Search",
            "actionCenterWifi": "Wi-Fi",
            "actionCenterBluetooth": "Bluetooth",
            "actionCenterAirplane": "Airplane mode",
            "actionCenterRotation": "Rotation lock",
            "actionCenterSettings": "All settings",
            "actionCenterExpand": "Expand",
            "actionCenterCollapse": "Collapse",
            "actionCenterClearAll": "Clear all",
            "actionCenterLocation": "Location",
            "actionCenterFocus": "Focus assist",
            "actionCenterNightLight": "Night light",
            "actionCenterScreenshot": "Screen snip",
            "actionCenterPower": "Power",
            "notifGroupStore": "Store",
            "notifGroupAlarm": "Alarm",
            "notifGroupSystem": "System",
            "notifGroupScreenshots": "Screenshots",
            "notifStoreText": "3 apps have updates",
            "notifAlarmText": "Alarm 07:30 enabled",
            "notifSystemText": "Storage is almost full",
            "screenshotSaved": "Screenshot saved",
            "flashlightHint": "Tap anywhere to turn off",
            "runningApps": "Open apps",
            "closeAll": "close all",
            "closeApp": "close",
            "noRunningApps": "No open apps",
            "navBack": "Back",
            "navStart": "Start",
            "navSearch": "Search",
            "appStubTitle": "App: {name}",
            "pinToStart": "Pin to Start",
            "pinnedToStart": "Pinned",
            "quickActions": "Quick actions",
            "notifications": "New notifications",
            "nowPlaying": "Now playing",
            "notificationSample": "New notification",
            "toggleAirplane": "Airplane mode",
            "toggleFlashlight": "Flashlight",
            "toggleBatterySaver": "Battery saver",
            "toggleLocation": "Location",
            "openApp": "Open",
            "commandLabel": "Command",
            "yesterday": "Yesterday",
            "appAlarms": "Alarms & Clock",
            "appCalculator": "Calculator",
            "appCamera": "Camera",
            "appFiles": "Files",
            "appBrowser": "Browser",
            "appMail": "Mail",
            "appMaps": "Maps",
            "appClock": "Clock",
            "clockTabAlarm": "alarm",
            "clockTabWorld": "world clock",
            "clockTabTimer": "timer",
            "clockTabStopwatch": "stopwatch",
            "clockAlarm": "alarm",
            "clockNewAlarm": "new alarm",
            "clockNoAlarms": "No alarms",
            "clockAlarmLabel": "label",
            "clockAlarmLabelPlaceholder": "Alarm name",
            "clockAlarmSnooze": "Snooze 5 min",
            "clockAlarmDismiss": "Dismiss",
            "calculatorError": "Error",
            "clockStart": "start",
            "clockPause": "pause",
            "clockReset": "reset",
            "clockLap": "lap",
            "clockTimerDone": "Time's up!",
            "clockHours": "hours",
            "clockMinutes": "minutes",
            "clockSeconds": "seconds",
            "clockSameTime": "same time",
            "clockCityMoscow": "Moscow",
            "clockCityLondon": "London",
            "clockCityNewYork": "New York",
            "clockCityTokyo": "Tokyo",
            "clockCityBeijing": "Beijing",
            "mapsSearchPlaceholder": "Search place or city",
            "mapsSearch": "search",
            "mapsMyLocation": "my location",
            "mapsSearching": "Searching…",
            "mapsNoResults": "Nothing found",
            "mapsGeoError": "Could not determine location",
            "mapsDefaultPlace": "Lobnya, Moscow region",
            "mapsAttribution": "© OpenStreetMap © CARTO",
            "appMicrosoftEdge": "Browser",
            "appPhone": "Phone",
            "appPhotos": "Photos",
            "appSettings": "Settings",
            "photosTitle": "PHOTOS",
            "photosTabAll": "all photos",
            "photosTabAlbums": "albums",
            "photosEmpty": "No photos yet",
            "photosItems": "photos",
            "photosSetLock": "set as lock screen",
            "photosSetStart": "set as start background",
            "photosApplied": "Done",
            "cameraTitle": "CAMERA",
            "cameraSimulated": "SIMULATED VIEWFINDER",
            "cameraSimulatedHint": "No camera detected — tap to focus",
            "cameraOpenGallery": "gallery",
            "cameraLastPhoto": "last photo",
            "cameraSaved": "Saved to Camera Roll",
            "cameraError": "Camera error",
            "appStore": "Store",
            "appTerminal": "Terminal",
            "terminalTitle": "TERMINAL",
            "terminalExternal": "external",
            "terminalHint": "Type a command and press Enter.",
            "terminalUnavailable": "Terminal backend is not available",
            "storeTitle": "STORE",
            "storeTabFeatured": "featured",
            "storeTabApps": "apps",
            "storeTabInstalled": "installed",
            "storeBadge": "Waydroid Native",
            "storeInstall": "install",
            "storeOpen": "open",
            "storeInstalledLabel": "installed",
            "storeDeveloper": "developer",
            "storeVersion": "version",
            "storeCategory": "category",
            "storeSize": "size",
            "storeSearchApps": "search apps",
            "storeAllCategories": "all",
            "storeNoResults": "No apps found",
            "storeNoInstalled": "No Android apps installed yet",
            "storeFeaturedHint": "Picked for your phone",
            "storeCatalogHint": "Free and open source apps from F-Droid",
            "storeInstalledHint": "Installed in Waydroid",
            "storePreparing": "Preparing…",
            "storeConnecting": "Connecting…",
            "storeDownloading": "Downloading…",
            "storeInstalling": "Installing…",
            "storeInstalledSuccess": "Installed",
            "storeFailed": "Installation failed",
            "storeWaydroidMissing": "Waydroid is not available",
            "storeRefresh": "refresh",
            "storePin": "Pin to Start",
            "storePinned": "Pinned",
            "storeSource": "Source: F-Droid",
            "storeLaunchHint": "Opens in its own native window",
            "appWeather": "Weather",
            "appMusic": "Music",
            "musicTitle": "MUSIC",
            "musicTabNow": "now",
            "musicTabSongs": "songs",
            "musicTabAlbums": "albums",
            "musicRefresh": "refresh library",
            "musicEmpty": "No music found",
            "musicUnknownArtist": "Unknown artist",
            "musicUnknownAlbum": "Unknown album",
            "appWaydroid": "Waydroid",
            "settingsTitle": "SETTINGS",
            "settingsTabSystem": "system",
            "settingsTabApplications": "applications",
            "settingsTheme": "start+theme",
            "settingsNotifications": "notifications+actions",
            "settingsNotificationsSubtitle": "manage action center",
            "settingsWifi": "Wi-Fi",
            "settingsAirplane": "airplane mode",
            "settingsBluetooth": "Bluetooth",
            "settingsAbout": "about",
            "settingsAboutDevice": "device information",
            "settingsAboutOs": "operating system",
            "settingsAboutBuild": "build",
            "settingsAboutModel": "model",
            "settingsAboutProcessor": "processor",
            "settingsAboutGraphics": "graphics",
            "settingsAboutRam": "RAM",
            "settingsAboutResolution": "screen resolution",
            "settingsLockScreen": "lock screen",
            "settingsLockScreenSubtitle": "screen timeout: 1 minute",
            "settingsLockScreenHint": "Screen timeout and lock screen settings arrive in the next stage.",
            "settingsLanguage": "language + region",
            "settingsLanguageSubtitle": "interface language",
            "settingsLanguagePage": "language & region",
            "settingsLanguageInterface": "interface language",
            "settingsLanguageHint": "The interface changes instantly, without restarting the shell.",
            "settingsKeyboard": "keyboard",
            "settingsKeyboardSubtitle": "active layouts",
            "settingsKeyboardPage": "keyboard",
            "settingsKeyboardLayouts": "active layouts",
            "settingsKeyboardHint": "Enable two or more layouts and switch with the globe key or by swiping the space bar.",
            "settingsSecurity": "unlock method",
            "settingsSecuritySubtitle": "PIN, pattern or password",
            "settingsSecurityNone": "No password",
            "settingsSecurityPin": "PIN code",
            "settingsSecurityPattern": "Pattern",
            "settingsSecurityPassword": "Password",
            "settingsSecurityPinField": "New PIN (4–6 digits)",
            "settingsSecurityPasswordField": "New password",
            "settingsSecurityPatternPad": "Draw an unlock pattern",
            "settingsSecurityInvalidPin": "PIN must contain 4–6 digits",
            "settingsSecurityInvalidPassword": "Password cannot be empty",
            "settingsSecurityInvalidPattern": "Connect at least 4 dots",
            "settingsSecuritySaved": "Saved",
            "lockEnterPin": "Enter PIN",
            "lockEnterPattern": "Draw your pattern",
            "lockEnterPassword": "Enter password",
            "lockWrongPin": "Wrong PIN",
            "lockWrongPattern": "Wrong pattern",
            "lockWrongPassword": "Wrong password",
            "lockTryAgain": "Try again",
            "lockUnlock": "unlock",
            "keyboardLayoutRussian": "Russian",
            "keyboardLayoutEnglish": "English",
            "keyboardLayoutGerman": "German",
            "keyboardLayoutFrench": "French",
            "keyboardLayoutSpanish": "Spanish",
            "keyboardLayoutChinese": "Chinese",
            "settingsNotificationsLockScreen": "show notifications on lock screen",
            "settingsNotificationsLockScreenSubtitle": "notifications appear on the lock screen",
            "settingsNotificationsQuickActions": "quick actions in the action center",
            "settingsWifiAvailable": "available networks",
            "settingsWifiSaved": "saved networks",
            "settingsBluetoothDevices": "devices",
            "settingsBluetoothPaired": "paired",
            "settingsBluetoothNotPaired": "ready to pair",
            "settingsAirplaneDescription": "Airplane mode turns off wireless radios. You can still use your phone for games, music and other offline activities.",
            "settingsOn": "on",
            "settingsOff": "off",
            "settingsPhotos": "photos",
            "settingsPhotosSubtitle": "camera roll and albums",
            "settingsMusic": "music",
            "settingsMusicSubtitle": "collection",
            "settingsStore": "store",
            "settingsStoreSubtitle": "download more apps",
            "settingsMaps": "maps",
            "settingsMapsSubtitle": "places and directions",
            "settingsThemePage": "theme",
            "settingsAboutPage": "about",
            "phoneTitle": "PHONE",
            "phoneTabHistory": "history",
            "phoneTabDialpad": "dialpad",
            "phoneTabContacts": "contacts",
            "phoneEnterNumber": "enter number",
            "phoneCall": "call",
            "phoneEndCall": "end call",
            "phoneCalling": "calling...",
            "phoneOutgoing": "outgoing",
            "phoneMissed": "missed",
            "phoneIncoming": "incoming",
            "accentLime": "lime",
            "accentGreen": "green",
            "accentEmerald": "emerald",
            "accentTeal": "teal",
            "accentCyan": "cyan",
            "accentCobalt": "cobalt",
            "accentIndigo": "indigo",
            "accentViolet": "violet",
            "accentPink": "pink",
            "accentMagenta": "magenta",
            "accentCrimson": "crimson",
            "accentRed": "red",
            "accentOrange": "orange",
            "accentAmber": "amber",
            "accentYellow": "yellow",
            "accentBrown": "brown",
            "accentOlive": "olive",
            "accentSteel": "steel",
            "accentMauve": "mauve",
            "accentTaupe": "taupe",
            "settingsStartBackground": "background image",
            "settingsStartBackgroundSubtitle": "show one wallpaper behind the tiles",
            "settingsTileOpacity": "tile transparency",
            "settingsWallpaper": "wallpaper",
            "settingsChoosePhoto": "choose photo",
            "settingsCustomPhoto": "custom photo",
            "settingsLockWallpaper": "lock screen wallpaper",
            "settingsLockTimeout": "screen timeout",
            "settingsLockNow": "lock now",
            "settingsLockTimeoutNever": "never",
            "settingsLockTimeout30s": "30 seconds",
            "settingsLockTimeout1m": "1 minute",
            "settingsLockTimeout3m": "3 minutes",
            "settingsLockTimeout5m": "5 minutes",
            "settingsLockTimeout10m": "10 minutes",
            "lockScreenSwipeUp": "slide up to unlock",
            "lockScreenNotifications": "notifications",
            "lockScreenBattery": "battery",
            "actionCenterLock": "lock",
            "wallpaperAurora": "Aurora",
            "wallpaperDusk": "Dusk",
            "wallpaperTide": "Tide",
            "wallpaperPrism": "Prism",
            "wallpaperEmber": "Ember",
            "wallpaperMono": "Monochrome",
            "weatherTitle": "WEATHER",
            "weatherTabNow": "now",
            "weatherTabForecast": "forecast",
            "weatherFeelsLike": "feels like",
            "weatherHumidity": "humidity",
            "weatherWind": "wind",
            "weatherPressure": "pressure",
            "weatherRefresh": "refresh",
            "weatherUpdated": "updated",
            "weatherChangeCity": "change city",
            "weatherMyLocation": "my location",
            "weatherSearchCity": "find a city",
            "weatherCityPlaceholder": "city name",
            "weatherNoResults": "No cities found",
            "weatherLoading": "Loading…",
            "weatherError": "Could not load weather data",
            "weatherDefaultCity": "Lobnya",
            "weatherToday": "Today",
            "weatherWindUnit": "km/h",
            "weatherPressureUnit": "hPa",
            "weatherClear": "Clear",
            "weatherPartlyCloudy": "Partly cloudy",
            "weatherOvercast": "Overcast",
            "weatherFog": "Fog",
            "weatherDrizzle": "Drizzle",
            "weatherRain": "Rain",
            "weatherFreezingRain": "Freezing rain",
            "weatherSnow": "Snow",
            "weatherShowers": "Showers",
            "weatherThunderstorm": "Thunderstorm",
            "weatherUnknown": "Unknown",
            "edit": "edit",
            "crop": "crop",
            "draw": "draw",
            "delete": "delete",
            "save": "save",
            "cancel": "cancel",
            "slideDownToPowerOff": "slide down to power off",
            "reboot": "reboot",
            "powerOff": "power off",
            "goodbye": "Goodbye…",
            "clear": "clear",
            "free": "free",
            "photosEditSaved": "Edited photo saved",
            "photosDeleted": "Photo deleted",
            "photosSaveFailed": "Could not save changes",
            "filesTitle": "FILES",
            "filesTabDevice": "device",
            "filesTabRecent": "recent",
            "filesHome": "Home folder",
            "filesDownloads": "Downloads",
            "filesMusic": "Music",
            "filesPictures": "Pictures",
            "filesDocuments": "Documents",
            "filesNewFolder": "New folder",
            "filesFolderName": "Folder name",
            "filesCreate": "create",
            "filesEmpty": "No files here",
            "filesRecentEmpty": "No recent files",
            "filesPreviewUnavailable": "Preview is not available",
            "filesDeleteTitle": "Delete",
            "filesDeleteMessage": "Delete “{name}”?",
            "filesDeleted": "Deleted",
            "filesDeleteFailed": "Could not delete",
            "filesFolderCreated": "Folder created",
            "filesFolderFailed": "Could not create folder",
            "mailTitle": "MAIL",
            "mailTabAll": "all",
            "mailTabUnread": "unread",
            "mailEmpty": "No messages",
            "mailUnreadEmpty": "No unread messages",
            "mailCompose": "new message",
            "mailTo": "to",
            "mailSubject": "subject",
            "mailBody": "message",
            "mailSend": "send",
            "mailMe": "Me",
            "mailSent": "Message sent",
            "mailNoSubject": "(no subject)",
            "mailNoRecipient": "Enter a recipient",
            "securitySetupTitle": "Protect your device",
            "securitySetupSubtitle": "Choose how you want to unlock your phone",
            "securityPinCard": "PIN",
            "securityPinCardHint": "4–6 digits",
            "securityPatternCard": "Pattern",
            "securityPatternCardHint": "connect 3×3 dots",
            "securityPasswordCard": "Password",
            "securityPasswordCardHint": "letters and numbers",
            "securitySkipCard": "Skip",
            "securitySkipCardHint": "no password",
            "securityChooseHint": "You can change this later in Settings",
            "securityEnterPin": "Enter a PIN",
            "securityConfirmPin": "Confirm your PIN",
            "securityEnterPattern": "Draw a pattern",
            "securityConfirmPattern": "Draw the pattern again",
            "securityEnterPassword": "Enter a password",
            "securityConfirmPassword": "Confirm your password",
            "securityPinTooShort": "PIN must contain 4–6 digits",
            "securityPasswordTooShort": "Password must contain at least 4 characters",
            "securityPatternTooShort": "Connect at least 4 dots",
            "securityMismatch": "The entries do not match. Try again",
            "securityTryAgain": "Try again",
            "securitySkipHint": "Your phone will not be protected",
            "securitySaved": "Device protection is set",
            "settingsCustomTileSizes": "Advanced tile sizes (up to 4×4)",
            "settingsCustomTileSizesSubtitle": "drag the corner of a tile on Start to resize it"
        },
        "ru": {
            "welcomeTitle": "Добро пожаловать в <font color='{accent}'>OWP</font>",
            "connectToWifi": "Подключение к Wi-Fi",
            "skip": "Пропустить",
            "skipWifiMessage": "Вы действительно хотите пропустить настройку Wi-Fi?",
            "yes": "Да",
            "no": "Нет",
            "userTitle": "Пользователь",
            "usernameLabel": "Имя пользователя",
            "passwordLabel": "Пароль",
            "usernameRequired": "Введите имя пользователя, чтобы продолжить",
            "skipPasswordMessage": "Вы действительно хотите продолжить без пароля?",
            "chooseTheme": "Выбор темы",
            "themeHint": "Нажмите на цвет — любой акцент в OWP изменится мгновенно",
            "setupComplete": "Настройка завершена",
            "setupCompleteHint": "Нажмите галочку, чтобы перейти к рабочему столу",
            "desktopTitle": "OWP",
            "desktopSubtitle": "Временная заглушка рабочего стола",
            "detailLanguage": "Язык",
            "detailAccent": "Акцент",
            "detailWifi": "Wi-Fi",
            "detailUser": "Пользователь",
            "wifiSkipped": "Пропущено",
            "wifiNotSetUp": "Не настроено",
            "userFallback": "Пользователь",
            "restartOobe": "Перезапустить OOBE",
            "desktopPhone": "Телефон",
            "desktopWaydroid": "Waydroid",
            "desktopSettings": "Настройки",
            "desktopFirefox": "Firefox",
            "desktopCellular": "Сотовая связь",
            "desktopWifi": "Wi-Fi",
            "desktopBluetooth": "Bluetooth",
            "desktopFiles": "Файлы",
            "desktopCamera": "Камера",
            "desktopMusic": "Музыка",
            "widgetsPlayer": "Плеер",
            "widgetsCalendar": "Календарь",
            "widgetsWeather": "Погода",
            "appListSearch": "Поиск",
            "actionCenterWifi": "Wi-Fi",
            "actionCenterBluetooth": "Bluetooth",
            "actionCenterAirplane": "Режим полёта",
            "actionCenterRotation": "Блокировка поворота",
            "actionCenterSettings": "Все параметры",
            "actionCenterExpand": "Развернуть",
            "actionCenterCollapse": "Свернуть",
            "actionCenterClearAll": "Очистить все",
            "actionCenterLocation": "Геолокация",
            "actionCenterFocus": "Не беспокоить",
            "actionCenterNightLight": "Ночной свет",
            "actionCenterScreenshot": "Скриншот",
            "actionCenterPower": "Питание",
            "notifGroupStore": "Магазин",
            "notifGroupAlarm": "Будильник",
            "notifGroupSystem": "Система",
            "notifGroupScreenshots": "Скриншоты",
            "notifStoreText": "Доступны обновления для 3 приложений",
            "notifAlarmText": "Будильник 07:30 включён",
            "notifSystemText": "Хранилище почти заполнено",
            "screenshotSaved": "Скриншот сохранён",
            "flashlightHint": "Нажмите, чтобы выключить",
            "runningApps": "Открытые приложения",
            "closeAll": "закрыть всё",
            "closeApp": "закрыть",
            "noRunningApps": "Нет открытых приложений",
            "navBack": "Назад",
            "navStart": "Пуск",
            "navSearch": "Поиск",
            "appStubTitle": "Приложение: {name}",
            "quickActions": "Быстрые действия",
            "notifications": "Новые уведомления",
            "nowPlaying": "Сейчас играет",
            "notificationSample": "Новое уведомление",
            "toggleAirplane": "Режим полёта",
            "toggleFlashlight": "Фонарик",
            "toggleBatterySaver": "Экономия заряда",
            "toggleLocation": "Геолокация",
            "openApp": "Открыть",
            "commandLabel": "Команда",
            "yesterday": "Вчера",
            "appAlarms": "Будильник и часы",
            "appCalculator": "Калькулятор",
            "appCamera": "Камера",
            "appFiles": "Файлы",
            "appBrowser": "Браузер",
            "appMail": "Почта",
            "appMaps": "Карты",
            "appClock": "Часы",
            "clockTabAlarm": "будильник",
            "clockTabWorld": "мировое время",
            "clockTabTimer": "таймер",
            "clockTabStopwatch": "секундомер",
            "clockAlarm": "будильник",
            "clockNewAlarm": "новый будильник",
            "clockNoAlarms": "Нет будильников",
            "clockAlarmLabel": "метка",
            "clockAlarmLabelPlaceholder": "Название будильника",
            "clockAlarmSnooze": "Отложить на 5 минут",
            "clockAlarmDismiss": "Выключить",
            "calculatorError": "Ошибка",
            "clockStart": "старт",
            "clockPause": "пауза",
            "clockReset": "сброс",
            "clockLap": "круг",
            "clockTimerDone": "Время вышло!",
            "clockHours": "часы",
            "clockMinutes": "минуты",
            "clockSeconds": "секунды",
            "clockSameTime": "то же время",
            "clockCityMoscow": "Москва",
            "clockCityLondon": "Лондон",
            "clockCityNewYork": "Нью-Йорк",
            "clockCityTokyo": "Токио",
            "clockCityBeijing": "Пекин",
            "mapsSearchPlaceholder": "Поиск места или города",
            "mapsSearch": "поиск",
            "mapsMyLocation": "моё местоположение",
            "mapsSearching": "Поиск…",
            "mapsNoResults": "Ничего не найдено",
            "mapsGeoError": "Не удалось определить местоположение",
            "mapsDefaultPlace": "Лобня, Московская область",
            "mapsAttribution": "© OpenStreetMap © CARTO",
            "appMicrosoftEdge": "Браузер",
            "appPhone": "Телефон",
            "appPhotos": "Фотографии",
            "appSettings": "Настройки",
            "photosTitle": "ФОТОГРАФИИ",
            "photosTabAll": "все фото",
            "photosTabAlbums": "альбомы",
            "photosEmpty": "Пока нет фотографий",
            "photosItems": "снимков",
            "photosSetLock": "на экран блокировки",
            "photosSetStart": "на фон плиток",
            "photosApplied": "Готово",
            "cameraTitle": "КАМЕРА",
            "cameraSimulated": "СИМУЛИРУЕМЫЙ ВИДОИСКАТЕЛЬ",
            "cameraSimulatedHint": "Камера не найдена — нажмите для фокуса",
            "cameraOpenGallery": "галерея",
            "cameraLastPhoto": "последний снимок",
            "cameraSaved": "Сохранено в Camera Roll",
            "cameraError": "Ошибка камеры",
            "appStore": "Магазин",
            "appTerminal": "Терминал",
            "terminalTitle": "ТЕРМИНАЛ",
            "terminalExternal": "внешний",
            "terminalHint": "Введите команду и нажмите Enter.",
            "terminalUnavailable": "Терминал недоступен",
            "storeTitle": "МАГАЗИН",
            "storeTabFeatured": "рекомендуемые",
            "storeTabApps": "каталог",
            "storeTabInstalled": "установленные",
            "storeBadge": "Waydroid Native",
            "storeInstall": "установить",
            "storeOpen": "открыть",
            "storeInstalledLabel": "установлено",
            "storeDeveloper": "разработчик",
            "storeVersion": "версия",
            "storeCategory": "категория",
            "storeSize": "размер",
            "storeSearchApps": "поиск приложений",
            "storeAllCategories": "все",
            "storeNoResults": "Приложения не найдены",
            "storeNoInstalled": "Приложения из магазина ещё не установлены",
            "storeFeaturedHint": "Подобрано для вашего телефона",
            "storeCatalogHint": "Свободные приложения из F-Droid",
            "storeInstalledHint": "Установлено в Waydroid",
            "storePreparing": "Подготовка…",
            "storeConnecting": "Подключение…",
            "storeDownloading": "Загрузка…",
            "storeInstalling": "Установка…",
            "storeInstalledSuccess": "Установлено",
            "storeFailed": "Не удалось установить",
            "storeWaydroidMissing": "Waydroid недоступен",
            "storeRefresh": "обновить",
            "storePin": "На плитку",
            "storePinned": "Закреплено",
            "storeSource": "Источник: F-Droid",
            "storeLaunchHint": "Откроется в собственном нативном окне",
            "appWeather": "Погода",
            "appMusic": "Музыка",
            "musicTitle": "МУЗЫКА",
            "musicTabNow": "сейчас",
            "musicTabSongs": "треки",
            "musicTabAlbums": "альбомы",
            "musicRefresh": "обновить медиатеку",
            "musicEmpty": "Музыка не найдена",
            "musicUnknownArtist": "Неизвестный исполнитель",
            "musicUnknownAlbum": "Неизвестный альбом",
            "appWaydroid": "Waydroid",
            "settingsTitle": "НАСТРОЙКИ",
            "settingsTabSystem": "система",
            "settingsTabApplications": "приложения",
            "settingsTheme": "начальный экран+тема",
            "settingsNotifications": "уведомления+действия",
            "settingsNotificationsSubtitle": "управление центром уведомлений",
            "settingsWifi": "Wi-Fi",
            "settingsAirplane": "режим полёта",
            "settingsBluetooth": "Bluetooth",
            "settingsAbout": "о программе",
            "settingsAboutDevice": "сведения об устройстве",
            "settingsAboutOs": "операционная система",
            "settingsAboutBuild": "версия сборки",
            "settingsAboutModel": "модель устройства",
            "settingsAboutProcessor": "процессор",
            "settingsAboutGraphics": "графика",
            "settingsAboutRam": "ОЗУ",
            "settingsAboutResolution": "разрешение экрана",
            "settingsLockScreen": "экран блокировки",
            "settingsLockScreenSubtitle": "таймаут экрана: 1 минута",
            "settingsLockScreenHint": "Настройки таймаута и экрана блокировки появятся на следующем этапе.",
            "settingsLanguage": "язык и регион",
            "settingsLanguageSubtitle": "язык интерфейса",
            "settingsLanguagePage": "язык и регион",
            "settingsLanguageInterface": "язык интерфейса",
            "settingsLanguageHint": "Интерфейс меняется сразу, без перезапуска оболочки.",
            "settingsKeyboard": "клавиатура",
            "settingsKeyboardSubtitle": "активные раскладки",
            "settingsKeyboardPage": "клавиатура",
            "settingsKeyboardLayouts": "активные раскладки",
            "settingsKeyboardHint": "Включите две и более раскладки и переключайтесь кнопкой с глобусом или свайпом по пробелу.",
            "settingsSecurity": "способ разблокировки",
            "settingsSecuritySubtitle": "PIN-код, графический ключ или пароль",
            "settingsSecurityNone": "Без пароля",
            "settingsSecurityPin": "PIN-код",
            "settingsSecurityPattern": "Графический ключ",
            "settingsSecurityPassword": "Пароль",
            "settingsSecurityPinField": "Новый PIN (4–6 цифр)",
            "settingsSecurityPasswordField": "Новый пароль",
            "settingsSecurityPatternPad": "Нарисуйте графический ключ",
            "settingsSecurityInvalidPin": "PIN должен содержать 4–6 цифр",
            "settingsSecurityInvalidPassword": "Пароль не может быть пустым",
            "settingsSecurityInvalidPattern": "Соедините не менее 4 точек",
            "settingsSecuritySaved": "Сохранено",
            "lockEnterPin": "Введите PIN-код",
            "lockEnterPattern": "Нарисуйте ключ",
            "lockEnterPassword": "Введите пароль",
            "lockWrongPin": "Неверный PIN-код",
            "lockWrongPattern": "Неверный ключ",
            "lockWrongPassword": "Неверный пароль",
            "lockTryAgain": "Попробуйте снова",
            "lockUnlock": "разблокировать",
            "keyboardLayoutRussian": "Русская",
            "keyboardLayoutEnglish": "Английская",
            "keyboardLayoutGerman": "Немецкая",
            "keyboardLayoutFrench": "Французская",
            "keyboardLayoutSpanish": "Испанская",
            "keyboardLayoutChinese": "Китайская",
            "settingsNotificationsLockScreen": "показывать уведомления на экране блокировки",
            "settingsNotificationsLockScreenSubtitle": "уведомления отображаются на экране блокировки",
            "settingsNotificationsQuickActions": "быстрые действия в центре уведомлений",
            "settingsWifiAvailable": "доступные сети",
            "settingsWifiSaved": "сохранённые сети",
            "settingsBluetoothDevices": "устройства",
            "settingsBluetoothPaired": "спарено",
            "settingsBluetoothNotPaired": "готово к сопряжению",
            "settingsAirplaneDescription": "Режим полёта отключает беспроводные модули. Телефон по-прежнему можно использовать для игр, музыки и других действий без подключения к сети.",
            "settingsOn": "вкл",
            "settingsOff": "выкл",
            "settingsPhotos": "фотографии",
            "settingsPhotosSubtitle": "снимки и альбомы",
            "settingsMusic": "музыка",
            "settingsMusicSubtitle": "коллекция",
            "settingsStore": "магазин",
            "settingsStoreSubtitle": "загрузить приложения",
            "settingsMaps": "карты",
            "settingsMapsSubtitle": "места и маршруты",
            "settingsThemePage": "тема",
            "settingsAboutPage": "о программе",
            "phoneTitle": "ТЕЛЕФОН",
            "phoneTabHistory": "журнал",
            "phoneTabDialpad": "клавиатура",
            "phoneTabContacts": "контакты",
            "phoneEnterNumber": "введите номер",
            "phoneCall": "вызов",
            "phoneEndCall": "завершить",
            "phoneCalling": "вызов...",
            "phoneOutgoing": "исходящий",
            "phoneMissed": "пропущенный",
            "phoneIncoming": "входящий",
            "accentLime": "лайм",
            "accentGreen": "зелёный",
            "accentEmerald": "изумрудный",
            "accentTeal": "бирюзовый",
            "accentCyan": "голубой",
            "accentCobalt": "кобальтовый",
            "accentIndigo": "индиго",
            "accentViolet": "фиолетовый",
            "accentPink": "розовый",
            "accentMagenta": "пурпурный",
            "accentCrimson": "малиновый",
            "accentRed": "красный",
            "accentOrange": "оранжевый",
            "accentAmber": "янтарный",
            "accentYellow": "жёлтый",
            "accentBrown": "коричневый",
            "accentOlive": "оливковый",
            "accentSteel": "стальной",
            "accentMauve": "лиловый",
            "accentTaupe": "серо-коричневый",
            "settingsStartBackground": "фоновое изображение",
            "settingsStartBackgroundSubtitle": "показывать одни обои под плитками",
            "settingsTileOpacity": "прозрачность плиток",
            "settingsWallpaper": "обои",
            "settingsChoosePhoto": "выбрать фото",
            "settingsCustomPhoto": "своё фото",
            "settingsLockWallpaper": "обои экрана блокировки",
            "settingsLockTimeout": "таймаут экрана",
            "settingsLockNow": "заблокировать сейчас",
            "settingsLockTimeoutNever": "никогда",
            "settingsLockTimeout30s": "30 секунд",
            "settingsLockTimeout1m": "1 минута",
            "settingsLockTimeout3m": "3 минуты",
            "settingsLockTimeout5m": "5 минут",
            "settingsLockTimeout10m": "10 минут",
            "lockScreenSwipeUp": "смахните вверх, чтобы разблокировать",
            "lockScreenNotifications": "уведомления",
            "lockScreenBattery": "батарея",
            "actionCenterLock": "блокировка",
            "wallpaperAurora": "Аврора",
            "wallpaperDusk": "Сумерки",
            "wallpaperTide": "Прилив",
            "wallpaperPrism": "Призма",
            "wallpaperEmber": "Угли",
            "wallpaperMono": "Монохром",
            "weatherTitle": "ПОГОДА",
            "weatherTabNow": "сейчас",
            "weatherTabForecast": "прогноз",
            "weatherFeelsLike": "ощущается как",
            "weatherHumidity": "влажность",
            "weatherWind": "ветер",
            "weatherPressure": "давление",
            "weatherRefresh": "обновить",
            "weatherUpdated": "обновлено",
            "weatherChangeCity": "сменить город",
            "weatherMyLocation": "моё местоположение",
            "weatherSearchCity": "поиск города",
            "weatherCityPlaceholder": "название города",
            "weatherNoResults": "Города не найдены",
            "weatherLoading": "Загрузка…",
            "weatherError": "Не удалось загрузить данные о погоде",
            "weatherDefaultCity": "Лобня",
            "weatherToday": "Сегодня",
            "weatherWindUnit": "км/ч",
            "weatherPressureUnit": "гПа",
            "weatherClear": "Ясно",
            "weatherPartlyCloudy": "Переменная облачность",
            "weatherOvercast": "Пасмурно",
            "weatherFog": "Туман",
            "weatherDrizzle": "Морось",
            "weatherRain": "Дождь",
            "weatherFreezingRain": "Ледяной дождь",
            "weatherSnow": "Снег",
            "weatherShowers": "Ливень",
            "weatherThunderstorm": "Гроза",
            "weatherUnknown": "Неизвестно",
            "edit": "редактировать",
            "crop": "кадрировать",
            "draw": "рисовать",
            "delete": "удалить",
            "save": "сохранить",
            "cancel": "отмена",
            "slideDownToPowerOff": "проведите вниз для выключения",
            "reboot": "перезагрузка",
            "powerOff": "выключение",
            "goodbye": "Завершение работы…",
            "clear": "очистить",
            "free": "свободно",
            "photosEditSaved": "Фото сохранено",
            "photosDeleted": "Фото удалено",
            "photosSaveFailed": "Не удалось сохранить изменения",
            "filesTitle": "ФАЙЛЫ",
            "filesTabDevice": "устройство",
            "filesTabRecent": "недавние",
            "filesHome": "Домашняя папка",
            "filesDownloads": "Загрузки",
            "filesMusic": "Музыка",
            "filesPictures": "Фотографии",
            "filesDocuments": "Документы",
            "filesNewFolder": "Новая папка",
            "filesFolderName": "Имя папки",
            "filesCreate": "создать",
            "filesEmpty": "Здесь нет файлов",
            "filesRecentEmpty": "Нет недавних файлов",
            "filesPreviewUnavailable": "Предпросмотр недоступен",
            "filesDeleteTitle": "Удаление",
            "filesDeleteMessage": "Удалить «{name}»?",
            "filesDeleted": "Удалено",
            "filesDeleteFailed": "Не удалось удалить",
            "filesFolderCreated": "Папка создана",
            "filesFolderFailed": "Не удалось создать папку",
            "mailTitle": "ПОЧТА",
            "mailTabAll": "все",
            "mailTabUnread": "непрочитанные",
            "mailEmpty": "Нет писем",
            "mailUnreadEmpty": "Нет непрочитанных писем",
            "mailCompose": "новое письмо",
            "mailTo": "кому",
            "mailSubject": "тема",
            "mailBody": "сообщение",
            "mailSend": "отправить",
            "mailMe": "Я",
            "mailSent": "Письмо отправлено",
            "mailNoSubject": "(без темы)",
            "mailNoRecipient": "Введите получателя",
            "securitySetupTitle": "Защита устройства",
            "securitySetupSubtitle": "Выберите способ разблокировки телефона",
            "securityPinCard": "PIN-код",
            "securityPinCardHint": "4–6 цифр",
            "securityPatternCard": "Графический ключ",
            "securityPatternCardHint": "соедините точки 3×3",
            "securityPasswordCard": "Пароль",
            "securityPasswordCardHint": "буквы и цифры",
            "securitySkipCard": "Пропустить",
            "securitySkipCardHint": "без пароля",
            "securityChooseHint": "Это можно изменить позже в настройках",
            "securityEnterPin": "Введите PIN-код",
            "securityConfirmPin": "Повторите PIN-код",
            "securityEnterPattern": "Нарисуйте графический ключ",
            "securityConfirmPattern": "Повторите графический ключ",
            "securityEnterPassword": "Введите пароль",
            "securityConfirmPassword": "Повторите пароль",
            "securityPinTooShort": "PIN должен содержать 4–6 цифр",
            "securityPasswordTooShort": "Пароль должен содержать не менее 4 символов",
            "securityPatternTooShort": "Соедините не менее 4 точек",
            "securityMismatch": "Значения не совпадают. Попробуйте снова",
            "securityTryAgain": "Попробуйте снова",
            "securitySkipHint": "Телефон не будет защищён",
            "securitySaved": "Защита устройства настроена",
            "settingsCustomTileSizes": "Расширенные размеры плиток (до 4×4)",
            "settingsCustomTileSizesSubtitle": "перетащите уголок плитки на Start, чтобы изменить размер"
        },
        "de": {
            "welcomeTitle": "Willkommen bei <font color='{accent}'>OWP</font>",
            "connectToWifi": "Verbindung zu Wi-Fi",
            "skip": "Überspringen",
            "skipWifiMessage": "Möchten Sie die WLAN-Einrichtung wirklich überspringen?",
            "yes": "Ja",
            "no": "Nein",
            "userTitle": "Benutzer",
            "usernameLabel": "Benutzername",
            "passwordLabel": "Passwort",
            "usernameRequired": "Geben Sie einen Benutzernamen ein, um fortzufahren",
            "skipPasswordMessage": "Möchten Sie wirklich ohne Passwort fortfahren?",
            "chooseTheme": "Design wählen",
            "themeHint": "Tippen Sie eine Farbe — jeder Akzent in OWP ändert sich sofort",
            "setupComplete": "Einrichtung abgeschlossen",
            "setupCompleteHint": "Tippen Sie auf das Häkchen, um zum Desktop zu gelangen",
            "desktopTitle": "OWP",
            "desktopSubtitle": "Temporärer Desktop-Platzhalter",
            "detailLanguage": "Sprache",
            "detailAccent": "Akzent",
            "detailWifi": "Wi-Fi",
            "detailUser": "Benutzer",
            "wifiSkipped": "Übersprungen",
            "wifiNotSetUp": "Nicht eingerichtet",
            "userFallback": "Benutzer",
            "restartOobe": "OOBE neu starten",
            "desktopPhone": "Telefon",
            "desktopWaydroid": "Waydroid",
            "desktopSettings": "Einstellungen",
            "desktopFirefox": "Firefox",
            "desktopCellular": "Mobilfunk",
            "desktopWifi": "Wi-Fi",
            "desktopBluetooth": "Bluetooth",
            "desktopFiles": "Dateien",
            "desktopCamera": "Kamera",
            "desktopMusic": "Musik",
            "widgetsPlayer": "Player",
            "widgetsCalendar": "Kalender",
            "widgetsWeather": "Wetter",
            "appListSearch": "Suchen",
            "actionCenterWifi": "Wi-Fi",
            "actionCenterBluetooth": "Bluetooth",
            "actionCenterAirplane": "Flugmodus",
            "actionCenterRotation": "Bildschirmdrehung",
            "actionCenterSettings": "Alle Einstellungen",
            "actionCenterExpand": "Erweitern",
            "actionCenterCollapse": "Einklappen",
            "actionCenterClearAll": "Alle löschen",
            "actionCenterLocation": "Standort",
            "actionCenterFocus": "Fokus-Assistent",
            "actionCenterNightLight": "Nachtlicht",
            "actionCenterScreenshot": "Bildschirmausschnitt",
            "actionCenterPower": "Energie",
            "notifGroupStore": "Store",
            "notifGroupAlarm": "Wecker",
            "notifGroupSystem": "System",
            "notifGroupScreenshots": "Screenshots",
            "notifStoreText": "Updates für 3 Apps verfügbar",
            "notifAlarmText": "Wecker 07:30 aktiviert",
            "notifSystemText": "Speicher ist fast voll",
            "screenshotSaved": "Screenshot gespeichert",
            "flashlightHint": "Zum Ausschalten tippen",
            "runningApps": "Geöffnete Apps",
            "closeAll": "alle schließen",
            "closeApp": "schließen",
            "noRunningApps": "Keine geöffneten Apps",
            "navBack": "Zurück",
            "navStart": "Start",
            "navSearch": "Suchen",
            "appStubTitle": "App: {name}",
            "quickActions": "Schnellaktionen",
            "notifications": "Neue Benachrichtigungen",
            "nowPlaying": "Wiedergabe",
            "notificationSample": "Neue Benachrichtigung",
            "toggleAirplane": "Flugmodus",
            "toggleFlashlight": "Taschenlampe",
            "toggleBatterySaver": "Akku sparen",
            "toggleLocation": "Standort",
            "openApp": "Öffnen",
            "commandLabel": "Befehl",
            "yesterday": "Gestern",
            "appAlarms": "Wecker und Uhr",
            "appCalculator": "Taschenrechner",
            "appCamera": "Kamera",
            "appFiles": "Dateien",
            "appBrowser": "Browser",
            "appMail": "E-Mail",
            "appMaps": "Karten",
            "appClock": "Uhr",
            "clockTabAlarm": "wecker",
            "clockTabWorld": "weltzeit",
            "clockTabTimer": "timer",
            "clockTabStopwatch": "stoppuhr",
            "clockAlarm": "Wecker",
            "clockNewAlarm": "neuer Wecker",
            "clockNoAlarms": "Keine Wecker",
            "clockAlarmLabel": "Bezeichnung",
            "clockAlarmLabelPlaceholder": "Weckername",
            "clockAlarmSnooze": "5 Minuten später",
            "clockAlarmDismiss": "Ausschalten",
            "calculatorError": "Fehler",
            "clockStart": "start",
            "clockPause": "pausieren",
            "clockReset": "zurücksetzen",
            "clockLap": "runde",
            "clockTimerDone": "Zeit abgelaufen!",
            "clockHours": "Stunden",
            "clockMinutes": "Minuten",
            "clockSeconds": "Sekunden",
            "clockSameTime": "gleiche Zeit",
            "clockCityMoscow": "Moskau",
            "clockCityLondon": "London",
            "clockCityNewYork": "New York",
            "clockCityTokyo": "Tokio",
            "clockCityBeijing": "Peking",
            "mapsSearchPlaceholder": "Ort oder Stadt suchen",
            "mapsSearch": "suchen",
            "mapsMyLocation": "mein Standort",
            "mapsSearching": "Suche…",
            "mapsNoResults": "Nichts gefunden",
            "mapsGeoError": "Standort nicht ermittelbar",
            "mapsDefaultPlace": "Lobnja, Oblast Moskau",
            "mapsAttribution": "© OpenStreetMap © CARTO",
            "appMicrosoftEdge": "Browser",
            "appPhone": "Telefon",
            "appPhotos": "Fotos",
            "appSettings": "Einstellungen",
            "photosTitle": "FOTOS",
            "photosTabAll": "alle fotos",
            "photosTabAlbums": "alben",
            "photosEmpty": "Noch keine Fotos",
            "photosItems": "Fotos",
            "photosSetLock": "als Sperrbildschirm",
            "photosSetStart": "als Start-Hintergrund",
            "photosApplied": "Fertig",
            "cameraTitle": "KAMERA",
            "cameraSimulated": "SIMULIERTER SUCHER",
            "cameraSimulatedHint": "Keine Kamera gefunden — zum Fokussieren tippen",
            "cameraOpenGallery": "galerie",
            "cameraLastPhoto": "letztes Foto",
            "cameraSaved": "In Camera Roll gespeichert",
            "cameraError": "Kamerafehler",
            "appStore": "Store",
            "appTerminal": "Terminal",
            "terminalTitle": "TERMINAL",
            "terminalExternal": "extern",
            "terminalHint": "Befehl eingeben und Enter drücken.",
            "terminalUnavailable": "Terminal-Backend ist nicht verfügbar",
            "appWeather": "Wetter",
            "appMusic": "Musik",
            "musicTitle": "MUSIK",
            "musicTabNow": "jetzt",
            "musicTabSongs": "titel",
            "musicTabAlbums": "alben",
            "musicRefresh": "mediathek aktualisieren",
            "musicEmpty": "Keine Musik gefunden",
            "musicUnknownArtist": "Unbekannter Interpret",
            "musicUnknownAlbum": "Unbekanntes Album",
            "appWaydroid": "Waydroid",
            "settingsTitle": "EINSTELLUNGEN",
            "settingsTabSystem": "system",
            "settingsTabApplications": "apps",
            "settingsTheme": "start+design",
            "settingsNotifications": "benachrichtigungen+aktionen",
            "settingsNotificationsSubtitle": "Aktionszentrum verwalten",
            "settingsWifi": "Wi-Fi",
            "settingsAirplane": "Flugmodus",
            "settingsBluetooth": "Bluetooth",
            "settingsAbout": "info",
            "settingsAboutDevice": "Geräteinformationen",
            "settingsAboutOs": "Betriebssystem",
            "settingsAboutBuild": "Build",
            "settingsAboutModel": "Modell",
            "settingsAboutProcessor": "Prozessor",
            "settingsAboutGraphics": "Grafik",
            "settingsAboutRam": "Arbeitsspeicher",
            "settingsAboutResolution": "Bildschirmauflösung",
            "settingsLockScreen": "Sperrbildschirm",
            "settingsLockScreenSubtitle": "Bildschirm-Timeout: 1 Minute",
            "settingsLockScreenHint": "Timeout- und Sperrbildschirm-Einstellungen folgen im nächsten Schritt.",
            "settingsLanguage": "sprache + region",
            "settingsLanguageSubtitle": "Sprache der Oberfläche",
            "settingsLanguagePage": "Sprache & Region",
            "settingsLanguageInterface": "Sprache der Oberfläche",
            "settingsLanguageHint": "Die Oberfläche ändert sich sofort, ohne Neustart der Shell.",
            "settingsKeyboard": "Tastatur",
            "settingsKeyboardSubtitle": "aktive Layouts",
            "settingsKeyboardPage": "Tastatur",
            "settingsKeyboardLayouts": "aktive Layouts",
            "settingsKeyboardHint": "Aktivieren Sie zwei oder mehr Layouts und wechseln Sie mit der Globus-Taste oder durch Wischen über die Leertaste.",
            "settingsSecurity": "Entsperrmethode",
            "settingsSecuritySubtitle": "PIN, Muster oder Passwort",
            "settingsSecurityNone": "Kein Passwort",
            "settingsSecurityPin": "PIN-Code",
            "settingsSecurityPattern": "Muster",
            "settingsSecurityPassword": "Passwort",
            "settingsSecurityPinField": "Neue PIN (4–6 Ziffern)",
            "settingsSecurityPasswordField": "Neues Passwort",
            "settingsSecurityPatternPad": "Entsperrmuster zeichnen",
            "settingsSecurityInvalidPin": "Die PIN muss 4–6 Ziffern enthalten",
            "settingsSecurityInvalidPassword": "Das Passwort darf nicht leer sein",
            "settingsSecurityInvalidPattern": "Verbinden Sie mindestens 4 Punkte",
            "settingsSecuritySaved": "Gespeichert",
            "lockEnterPin": "PIN eingeben",
            "lockEnterPattern": "Muster zeichnen",
            "lockEnterPassword": "Passwort eingeben",
            "lockWrongPin": "Falsche PIN",
            "lockWrongPattern": "Falsches Muster",
            "lockWrongPassword": "Falsches Passwort",
            "lockTryAgain": "Erneut versuchen",
            "lockUnlock": "entsperren",
            "keyboardLayoutRussian": "Russisch",
            "keyboardLayoutEnglish": "Englisch",
            "keyboardLayoutGerman": "Deutsch",
            "keyboardLayoutFrench": "Französisch",
            "keyboardLayoutSpanish": "Spanisch",
            "keyboardLayoutChinese": "Chinesisch",
            "settingsNotificationsLockScreen": "Benachrichtigungen auf dem Sperrbildschirm anzeigen",
            "settingsNotificationsLockScreenSubtitle": "Benachrichtigungen erscheinen auf dem Sperrbildschirm",
            "settingsNotificationsQuickActions": "Schnellaktionen im Aktionszentrum",
            "settingsWifiAvailable": "verfügbare Netzwerke",
            "settingsWifiSaved": "gespeicherte Netzwerke",
            "settingsBluetoothDevices": "Geräte",
            "settingsBluetoothPaired": "gekoppelt",
            "settingsBluetoothNotPaired": "bereit zum Koppeln",
            "settingsAirplaneDescription": "Der Flugmodus schaltet die Funkmodule aus. Spiele, Musik und andere Offline-Funktionen bleiben weiterhin verfügbar.",
            "settingsOn": "an",
            "settingsOff": "aus",
            "settingsPhotos": "fotos",
            "settingsPhotosSubtitle": "aufnahmen und alben",
            "settingsMusic": "musik",
            "settingsMusicSubtitle": "sammlung",
            "settingsStore": "store",
            "settingsStoreSubtitle": "weitere apps herunterladen",
            "settingsMaps": "karten",
            "settingsMapsSubtitle": "orte und routen",
            "settingsThemePage": "design",
            "settingsAboutPage": "info",
            "phoneTitle": "TELEFON",
            "phoneTabHistory": "anrufe",
            "phoneTabDialpad": "tastatur",
            "phoneTabContacts": "kontakte",
            "phoneEnterNumber": "nummer eingeben",
            "phoneCall": "anrufen",
            "phoneEndCall": "beenden",
            "phoneCalling": "anruf...",
            "phoneOutgoing": "ausgehend",
            "phoneMissed": "verpasst",
            "phoneIncoming": "eingehend",
            "accentLime": "Limette",
            "accentGreen": "Grün",
            "accentEmerald": "Smaragd",
            "accentTeal": "Türkis",
            "accentCyan": "Cyan",
            "accentCobalt": "Kobalt",
            "accentIndigo": "Indigo",
            "accentViolet": "Violett",
            "accentPink": "Rosa",
            "accentMagenta": "Magenta",
            "accentCrimson": "Karmesin",
            "accentRed": "Rot",
            "accentOrange": "Orange",
            "accentAmber": "Bernstein",
            "accentYellow": "Gelb",
            "accentBrown": "Braun",
            "accentOlive": "Oliv",
            "accentSteel": "Stahl",
            "accentMauve": "Malve",
            "accentTaupe": "Taupe",
            "settingsStartBackground": "Hintergrundbild",
            "settingsStartBackgroundSubtitle": "ein Hintergrundbild hinter den Kacheln anzeigen",
            "settingsTileOpacity": "Kacheltransparenz",
            "settingsWallpaper": "Hintergrundbild",
            "settingsChoosePhoto": "Foto wählen",
            "settingsCustomPhoto": "eigenes Foto",
            "settingsLockWallpaper": "Sperrbildschirm-Hintergrund",
            "settingsLockTimeout": "Bildschirm-Timeout",
            "settingsLockNow": "Jetzt sperren",
            "settingsLockTimeoutNever": "nie",
            "settingsLockTimeout30s": "30 Sekunden",
            "settingsLockTimeout1m": "1 Minute",
            "settingsLockTimeout3m": "3 Minuten",
            "settingsLockTimeout5m": "5 Minuten",
            "settingsLockTimeout10m": "10 Minuten",
            "lockScreenSwipeUp": "nach oben wischen zum Entsperren",
            "lockScreenNotifications": "Benachrichtigungen",
            "lockScreenBattery": "Akku",
            "actionCenterLock": "sperren",
            "wallpaperAurora": "Polarlicht",
            "wallpaperDusk": "Dämmerung",
            "wallpaperTide": "Gezeiten",
            "wallpaperPrism": "Prisma",
            "wallpaperEmber": "Glut",
            "wallpaperMono": "Monochrom",
            "weatherTitle": "WETTER",
            "weatherTabNow": "jetzt",
            "weatherTabForecast": "vorhersage",
            "weatherFeelsLike": "gefühlt",
            "weatherHumidity": "Luftfeuchtigkeit",
            "weatherWind": "Wind",
            "weatherPressure": "Luftdruck",
            "weatherRefresh": "aktualisieren",
            "weatherUpdated": "aktualisiert",
            "weatherChangeCity": "Stadt ändern",
            "weatherMyLocation": "mein Standort",
            "weatherSearchCity": "Stadt suchen",
            "weatherCityPlaceholder": "Stadtname",
            "weatherNoResults": "Keine Städte gefunden",
            "weatherLoading": "Wird geladen…",
            "weatherError": "Wetterdaten konnten nicht geladen werden",
            "weatherDefaultCity": "Lobnja",
            "weatherToday": "Heute",
            "weatherWindUnit": "km/h",
            "weatherPressureUnit": "hPa",
            "weatherClear": "Klar",
            "weatherPartlyCloudy": "Teilweise bewölkt",
            "weatherOvercast": "Bedeckt",
            "weatherFog": "Nebel",
            "weatherDrizzle": "Nieselregen",
            "weatherRain": "Regen",
            "weatherFreezingRain": "Gefrierender Regen",
            "weatherSnow": "Schnee",
            "weatherShowers": "Schauer",
            "weatherThunderstorm": "Gewitter",
            "weatherUnknown": "Unbekannt",
            "edit": "bearbeiten",
            "crop": "zuschneiden",
            "draw": "zeichnen",
            "delete": "löschen",
            "save": "speichern",
            "cancel": "abbrechen",
            "slideDownToPowerOff": "nach unten ziehen zum ausschalten",
            "reboot": "neu starten",
            "powerOff": "ausschalten",
            "goodbye": "Auf Wiedersehen…",
            "clear": "leeren",
            "free": "frei",
            "photosEditSaved": "Bearbeitetes Foto gespeichert",
            "photosDeleted": "Foto gelöscht",
            "photosSaveFailed": "Änderungen konnten nicht gespeichert werden",
            "filesTitle": "DATEIEN",
            "filesTabDevice": "gerät",
            "filesTabRecent": "zuletzt",
            "filesHome": "Benutzerordner",
            "filesDownloads": "Downloads",
            "filesMusic": "Musik",
            "filesPictures": "Bilder",
            "filesDocuments": "Dokumente",
            "filesNewFolder": "Neuer Ordner",
            "filesFolderName": "Ordnername",
            "filesCreate": "erstellen",
            "filesEmpty": "Keine Dateien vorhanden",
            "filesRecentEmpty": "Keine zuletzt verwendeten Dateien",
            "filesPreviewUnavailable": "Vorschau nicht verfügbar",
            "filesDeleteTitle": "Löschen",
            "filesDeleteMessage": "„{name}“ löschen?",
            "filesDeleted": "Gelöscht",
            "filesDeleteFailed": "Löschen nicht möglich",
            "filesFolderCreated": "Ordner erstellt",
            "filesFolderFailed": "Ordner konnte nicht erstellt werden",
            "mailTitle": "E-MAIL",
            "mailTabAll": "alle",
            "mailTabUnread": "ungelesen",
            "mailEmpty": "Keine Nachrichten",
            "mailUnreadEmpty": "Keine ungelesenen Nachrichten",
            "mailCompose": "neue Nachricht",
            "mailTo": "an",
            "mailSubject": "betreff",
            "mailBody": "nachricht",
            "mailSend": "senden",
            "mailMe": "Ich",
            "mailSent": "Nachricht gesendet",
            "mailNoSubject": "(kein Betreff)",
            "mailNoRecipient": "Empfänger eingeben",
            "securitySetupTitle": "Gerät schützen",
            "securitySetupSubtitle": "Wählen Sie, wie Sie Ihr Telefon entsperren möchten",
            "securityPinCard": "PIN",
            "securityPinCardHint": "4–6 Ziffern",
            "securityPatternCard": "Muster",
            "securityPatternCardHint": "3×3 Punkte verbinden",
            "securityPasswordCard": "Passwort",
            "securityPasswordCardHint": "Buchstaben und Ziffern",
            "securitySkipCard": "Überspringen",
            "securitySkipCardHint": "ohne Passwort",
            "securityChooseHint": "Sie können dies später in den Einstellungen ändern",
            "securityEnterPin": "PIN eingeben",
            "securityConfirmPin": "PIN bestätigen",
            "securityEnterPattern": "Muster zeichnen",
            "securityConfirmPattern": "Muster erneut zeichnen",
            "securityEnterPassword": "Passwort eingeben",
            "securityConfirmPassword": "Passwort bestätigen",
            "securityPinTooShort": "Die PIN muss 4–6 Ziffern enthalten",
            "securityPasswordTooShort": "Das Passwort muss mindestens 4 Zeichen enthalten",
            "securityPatternTooShort": "Verbinden Sie mindestens 4 Punkte",
            "securityMismatch": "Die Eingaben stimmen nicht überein. Versuchen Sie es erneut",
            "securityTryAgain": "Erneut versuchen",
            "securitySkipHint": "Ihr Telefon wird nicht geschützt",
            "securitySaved": "Geräteschutz ist eingerichtet",
            "settingsCustomTileSizes": "Erweiterte Kachelgrößen (bis 4×4)",
            "settingsCustomTileSizesSubtitle": "Ziehen Sie die Ecke einer Kachel auf Start, um sie zu skalieren"
        },
        "fr": {
            "welcomeTitle": "Bienvenue sur <font color='{accent}'>OWP</font>",
            "connectToWifi": "Connexion au Wi-Fi",
            "skip": "Ignorer",
            "skipWifiMessage": "Voulez-vous vraiment ignorer la configuration Wi-Fi ?",
            "yes": "Oui",
            "no": "Non",
            "userTitle": "Utilisateur",
            "usernameLabel": "Nom d'utilisateur",
            "passwordLabel": "Mot de passe",
            "usernameRequired": "Saisissez un nom d'utilisateur pour continuer",
            "skipPasswordMessage": "Voulez-vous vraiment continuer sans mot de passe ?",
            "chooseTheme": "Choisir le thème",
            "themeHint": "Appuyez sur une couleur — chaque accent dans OWP change instantanément",
            "setupComplete": "Configuration terminée",
            "setupCompleteHint": "Appuyez sur la coche pour accéder au bureau",
            "desktopTitle": "OWP",
            "desktopSubtitle": "Emplacement temporaire du bureau",
            "detailLanguage": "Langue",
            "detailAccent": "Accent",
            "detailWifi": "Wi-Fi",
            "detailUser": "Utilisateur",
            "wifiSkipped": "Ignoré",
            "wifiNotSetUp": "Non configuré",
            "userFallback": "Utilisateur",
            "restartOobe": "Redémarrer OOBE",
            "desktopPhone": "Téléphone",
            "desktopWaydroid": "Waydroid",
            "desktopSettings": "Paramètres",
            "desktopFirefox": "Firefox",
            "desktopCellular": "Cellulaire",
            "desktopWifi": "Wi-Fi",
            "desktopBluetooth": "Bluetooth",
            "desktopFiles": "Fichiers",
            "desktopCamera": "Appareil photo",
            "desktopMusic": "Musique",
            "widgetsPlayer": "Lecteur",
            "widgetsCalendar": "Calendrier",
            "widgetsWeather": "Météo",
            "appListSearch": "Rechercher",
            "actionCenterWifi": "Wi-Fi",
            "actionCenterBluetooth": "Bluetooth",
            "actionCenterAirplane": "Mode avion",
            "actionCenterRotation": "Verrouillage rotation",
            "actionCenterSettings": "Tous les paramètres",
            "actionCenterExpand": "Développer",
            "actionCenterCollapse": "Réduire",
            "actionCenterClearAll": "Tout effacer",
            "actionCenterLocation": "Localisation",
            "actionCenterFocus": "Assistance concentration",
            "actionCenterNightLight": "Lumière nocturne",
            "actionCenterScreenshot": "Capture d'écran",
            "actionCenterPower": "Alimentation",
            "notifGroupStore": "Store",
            "notifGroupAlarm": "Alarme",
            "notifGroupSystem": "Système",
            "notifGroupScreenshots": "Captures d'écran",
            "notifStoreText": "Mises à jour pour 3 applis",
            "notifAlarmText": "Alarme 07:30 activée",
            "notifSystemText": "Stockage presque plein",
            "screenshotSaved": "Capture enregistrée",
            "flashlightHint": "Touchez pour éteindre",
            "runningApps": "Applications ouvertes",
            "closeAll": "tout fermer",
            "closeApp": "fermer",
            "noRunningApps": "Aucune application ouverte",
            "navBack": "Retour",
            "navStart": "Démarrer",
            "navSearch": "Rechercher",
            "appStubTitle": "App : {name}",
            "quickActions": "Actions rapides",
            "notifications": "Nouvelles notifications",
            "nowPlaying": "Lecture en cours",
            "notificationSample": "Nouvelle notification",
            "toggleAirplane": "Mode avion",
            "toggleFlashlight": "Lampe de poche",
            "toggleBatterySaver": "Économie de batterie",
            "toggleLocation": "Localisation",
            "openApp": "Ouvrir",
            "commandLabel": "Commande",
            "yesterday": "Hier",
            "appAlarms": "Alarmes et horloge",
            "appCalculator": "Calculatrice",
            "appCamera": "Appareil photo",
            "appFiles": "Fichiers",
            "appBrowser": "Navigateur",
            "appMail": "Messagerie",
            "appMaps": "Cartes",
            "appClock": "Horloge",
            "clockTabAlarm": "alarme",
            "clockTabWorld": "heure mondiale",
            "clockTabTimer": "minuteur",
            "clockTabStopwatch": "chronomètre",
            "clockAlarm": "alarme",
            "clockNewAlarm": "nouvelle alarme",
            "clockNoAlarms": "Aucune alarme",
            "clockAlarmLabel": "libellé",
            "clockAlarmLabelPlaceholder": "Nom de l'alarme",
            "clockAlarmSnooze": "Reporter 5 min",
            "clockAlarmDismiss": "Arrêter",
            "calculatorError": "Erreur",
            "clockStart": "démarrer",
            "clockPause": "pause",
            "clockReset": "réinitialiser",
            "clockLap": "tour",
            "clockTimerDone": "Temps écoulé !",
            "clockHours": "heures",
            "clockMinutes": "minutes",
            "clockSeconds": "secondes",
            "clockSameTime": "même heure",
            "clockCityMoscow": "Moscou",
            "clockCityLondon": "Londres",
            "clockCityNewYork": "New York",
            "clockCityTokyo": "Tokyo",
            "clockCityBeijing": "Pékin",
            "mapsSearchPlaceholder": "Rechercher un lieu ou une ville",
            "mapsSearch": "rechercher",
            "mapsMyLocation": "ma position",
            "mapsSearching": "Recherche…",
            "mapsNoResults": "Rien trouvé",
            "mapsGeoError": "Position introuvable",
            "mapsDefaultPlace": "Lobnia, oblast de Moscou",
            "mapsAttribution": "© OpenStreetMap © CARTO",
            "appMicrosoftEdge": "Navigateur",
            "appPhone": "Téléphone",
            "appPhotos": "Photos",
            "appSettings": "Paramètres",
            "photosTitle": "PHOTOS",
            "photosTabAll": "toutes les photos",
            "photosTabAlbums": "albums",
            "photosEmpty": "Aucune photo pour l'instant",
            "photosItems": "photos",
            "photosSetLock": "sur l'écran de verrouillage",
            "photosSetStart": "comme fond d'accueil",
            "photosApplied": "Terminé",
            "cameraTitle": "APPAREIL PHOTO",
            "cameraSimulated": "VISEUR SIMULÉ",
            "cameraSimulatedHint": "Aucun appareil photo détecté — touchez pour faire le point",
            "cameraOpenGallery": "galerie",
            "cameraLastPhoto": "dernière photo",
            "cameraSaved": "Enregistré dans Pellicule",
            "cameraError": "Erreur de l'appareil photo",
            "appStore": "Store",
            "appTerminal": "Terminal",
            "terminalTitle": "TERMINAL",
            "terminalExternal": "externe",
            "terminalHint": "Saisissez une commande et appuyez sur Entrée.",
            "terminalUnavailable": "Le terminal n'est pas disponible",
            "appWeather": "Météo",
            "appMusic": "Musique",
            "musicTitle": "MUSIQUE",
            "musicTabNow": "lecture",
            "musicTabSongs": "titres",
            "musicTabAlbums": "albums",
            "musicRefresh": "actualiser la bibliothèque",
            "musicEmpty": "Aucune musique trouvée",
            "musicUnknownArtist": "Artiste inconnu",
            "musicUnknownAlbum": "Album inconnu",
            "appWaydroid": "Waydroid",
            "settingsTitle": "PARAMÈTRES",
            "settingsTabSystem": "système",
            "settingsTabApplications": "applications",
            "settingsTheme": "écran d'accueil+thème",
            "settingsNotifications": "notifications+actions",
            "settingsNotificationsSubtitle": "gérer le centre d'actions",
            "settingsWifi": "Wi-Fi",
            "settingsAirplane": "mode avion",
            "settingsBluetooth": "Bluetooth",
            "settingsAbout": "à propos",
            "settingsAboutDevice": "informations sur l'appareil",
            "settingsAboutOs": "système d'exploitation",
            "settingsAboutBuild": "version",
            "settingsAboutModel": "modèle",
            "settingsAboutProcessor": "processeur",
            "settingsAboutGraphics": "carte graphique",
            "settingsAboutRam": "mémoire vive",
            "settingsAboutResolution": "résolution d'écran",
            "settingsLockScreen": "écran de verrouillage",
            "settingsLockScreenSubtitle": "délai d'extinction : 1 minute",
            "settingsLockScreenHint": "Les réglages du délai et de l'écran de verrouillage arriveront à l'étape suivante.",
            "settingsLanguage": "langue + région",
            "settingsLanguageSubtitle": "langue de l'interface",
            "settingsLanguagePage": "langue et région",
            "settingsLanguageInterface": "langue de l'interface",
            "settingsLanguageHint": "L'interface change immédiatement, sans redémarrer la coque.",
            "settingsKeyboard": "clavier",
            "settingsKeyboardSubtitle": "dispositions actives",
            "settingsKeyboardPage": "clavier",
            "settingsKeyboardLayouts": "dispositions actives",
            "settingsKeyboardHint": "Activez au moins deux dispositions et changez avec la touche globe ou en balayant la barre d'espace.",
            "settingsSecurity": "mode de déverrouillage",
            "settingsSecuritySubtitle": "PIN, schéma ou mot de passe",
            "settingsSecurityNone": "Sans mot de passe",
            "settingsSecurityPin": "Code PIN",
            "settingsSecurityPattern": "Schéma",
            "settingsSecurityPassword": "Mot de passe",
            "settingsSecurityPinField": "Nouveau PIN (4 à 6 chiffres)",
            "settingsSecurityPasswordField": "Nouveau mot de passe",
            "settingsSecurityPatternPad": "Dessinez un schéma de déverrouillage",
            "settingsSecurityInvalidPin": "Le PIN doit contenir 4 à 6 chiffres",
            "settingsSecurityInvalidPassword": "Le mot de passe ne peut pas être vide",
            "settingsSecurityInvalidPattern": "Reliez au moins 4 points",
            "settingsSecuritySaved": "Enregistré",
            "lockEnterPin": "Saisissez le PIN",
            "lockEnterPattern": "Dessinez votre schéma",
            "lockEnterPassword": "Saisissez le mot de passe",
            "lockWrongPin": "PIN incorrect",
            "lockWrongPattern": "Schéma incorrect",
            "lockWrongPassword": "Mot de passe incorrect",
            "lockTryAgain": "Réessayez",
            "lockUnlock": "déverrouiller",
            "keyboardLayoutRussian": "Russe",
            "keyboardLayoutEnglish": "Anglais",
            "keyboardLayoutGerman": "Allemand",
            "keyboardLayoutFrench": "Français",
            "keyboardLayoutSpanish": "Espagnol",
            "keyboardLayoutChinese": "Chinois",
            "settingsNotificationsLockScreen": "afficher les notifications sur l'écran de verrouillage",
            "settingsNotificationsLockScreenSubtitle": "les notifications apparaissent sur l'écran de verrouillage",
            "settingsNotificationsQuickActions": "actions rapides dans le centre d'actions",
            "settingsWifiAvailable": "réseaux disponibles",
            "settingsWifiSaved": "réseaux enregistrés",
            "settingsBluetoothDevices": "appareils",
            "settingsBluetoothPaired": "associé",
            "settingsBluetoothNotPaired": "prêt à associer",
            "settingsAirplaneDescription": "Le mode avion désactive les modules sans fil. Vous pouvez toujours utiliser votre téléphone pour les jeux, la musique et les autres activités hors ligne.",
            "settingsOn": "activé",
            "settingsOff": "désactivé",
            "settingsPhotos": "photos",
            "settingsPhotosSubtitle": "pellicule et albums",
            "settingsMusic": "musique",
            "settingsMusicSubtitle": "collection",
            "settingsStore": "store",
            "settingsStoreSubtitle": "télécharger des applications",
            "settingsMaps": "cartes",
            "settingsMapsSubtitle": "lieux et itinéraires",
            "settingsThemePage": "thème",
            "settingsAboutPage": "à propos",
            "phoneTitle": "TÉLÉPHONE",
            "phoneTabHistory": "historique",
            "phoneTabDialpad": "clavier",
            "phoneTabContacts": "contacts",
            "phoneEnterNumber": "saisir un numéro",
            "phoneCall": "appeler",
            "phoneEndCall": "terminer",
            "phoneCalling": "appel...",
            "phoneOutgoing": "sortant",
            "phoneMissed": "manqué",
            "phoneIncoming": "entrant",
            "accentLime": "Citron vert",
            "accentGreen": "Vert",
            "accentEmerald": "Émeraude",
            "accentTeal": "Turquoise",
            "accentCyan": "Cyan",
            "accentCobalt": "Cobalt",
            "accentIndigo": "Indigo",
            "accentViolet": "Violet",
            "accentPink": "Rose",
            "accentMagenta": "Magenta",
            "accentCrimson": "Cramoisi",
            "accentRed": "Rouge",
            "accentOrange": "Orange",
            "accentAmber": "Ambre",
            "accentYellow": "Jaune",
            "accentBrown": "Marron",
            "accentOlive": "Olive",
            "accentSteel": "Acier",
            "accentMauve": "Mauve",
            "accentTaupe": "Taupe",
            "settingsStartBackground": "image d'arrière-plan",
            "settingsStartBackgroundSubtitle": "afficher un fond unique derrière les tuiles",
            "settingsTileOpacity": "transparence des tuiles",
            "settingsWallpaper": "fond d'écran",
            "settingsChoosePhoto": "choisir une photo",
            "settingsCustomPhoto": "photo personnalisée",
            "settingsLockWallpaper": "fond de l'écran de verrouillage",
            "settingsLockTimeout": "délai d'extinction",
            "settingsLockNow": "verrouiller maintenant",
            "settingsLockTimeoutNever": "jamais",
            "settingsLockTimeout30s": "30 secondes",
            "settingsLockTimeout1m": "1 minute",
            "settingsLockTimeout3m": "3 minutes",
            "settingsLockTimeout5m": "5 minutes",
            "settingsLockTimeout10m": "10 minutes",
            "lockScreenSwipeUp": "faites glisser vers le haut pour déverrouiller",
            "lockScreenNotifications": "notifications",
            "lockScreenBattery": "batterie",
            "actionCenterLock": "verrouiller",
            "wallpaperAurora": "Aurore",
            "wallpaperDusk": "Crépuscule",
            "wallpaperTide": "Marée",
            "wallpaperPrism": "Prisme",
            "wallpaperEmber": "Braise",
            "wallpaperMono": "Monochrome",
            "weatherTitle": "MÉTÉO",
            "weatherTabNow": "maintenant",
            "weatherTabForecast": "prévisions",
            "weatherFeelsLike": "ressenti",
            "weatherHumidity": "humidité",
            "weatherWind": "vent",
            "weatherPressure": "pression",
            "weatherRefresh": "actualiser",
            "weatherUpdated": "mis à jour",
            "weatherChangeCity": "changer de ville",
            "weatherMyLocation": "ma position",
            "weatherSearchCity": "chercher une ville",
            "weatherCityPlaceholder": "nom de la ville",
            "weatherNoResults": "Aucune ville trouvée",
            "weatherLoading": "Chargement…",
            "weatherError": "Impossible de charger la météo",
            "weatherDefaultCity": "Lobnia",
            "weatherToday": "Aujourd'hui",
            "weatherWindUnit": "km/h",
            "weatherPressureUnit": "hPa",
            "weatherClear": "Dégagé",
            "weatherPartlyCloudy": "Partiellement nuageux",
            "weatherOvercast": "Couvert",
            "weatherFog": "Brouillard",
            "weatherDrizzle": "Bruine",
            "weatherRain": "Pluie",
            "weatherFreezingRain": "Pluie verglaçante",
            "weatherSnow": "Neige",
            "weatherShowers": "Averses",
            "weatherThunderstorm": "Orage",
            "weatherUnknown": "Inconnu",
            "edit": "modifier",
            "crop": "recadrer",
            "draw": "dessiner",
            "delete": "supprimer",
            "save": "enregistrer",
            "cancel": "annuler",
            "slideDownToPowerOff": "faites glisser vers le bas pour éteindre",
            "reboot": "redémarrer",
            "powerOff": "éteindre",
            "goodbye": "Au revoir…",
            "clear": "effacer",
            "free": "libre",
            "photosEditSaved": "Photo modifiée enregistrée",
            "photosDeleted": "Photo supprimée",
            "photosSaveFailed": "Impossible d'enregistrer les modifications",
            "filesTitle": "FICHIERS",
            "filesTabDevice": "appareil",
            "filesTabRecent": "récents",
            "filesHome": "Dossier personnel",
            "filesDownloads": "Téléchargements",
            "filesMusic": "Musique",
            "filesPictures": "Images",
            "filesDocuments": "Documents",
            "filesNewFolder": "Nouveau dossier",
            "filesFolderName": "Nom du dossier",
            "filesCreate": "créer",
            "filesEmpty": "Aucun fichier ici",
            "filesRecentEmpty": "Aucun fichier récent",
            "filesPreviewUnavailable": "Aperçu indisponible",
            "filesDeleteTitle": "Supprimer",
            "filesDeleteMessage": "Supprimer « {name} » ?",
            "filesDeleted": "Supprimé",
            "filesDeleteFailed": "Suppression impossible",
            "filesFolderCreated": "Dossier créé",
            "filesFolderFailed": "Impossible de créer le dossier",
            "mailTitle": "COURRIER",
            "mailTabAll": "tout",
            "mailTabUnread": "non lus",
            "mailEmpty": "Aucun message",
            "mailUnreadEmpty": "Aucun message non lu",
            "mailCompose": "nouveau message",
            "mailTo": "à",
            "mailSubject": "objet",
            "mailBody": "message",
            "mailSend": "envoyer",
            "mailMe": "Moi",
            "mailSent": "Message envoyé",
            "mailNoSubject": "(sans objet)",
            "mailNoRecipient": "Saisissez un destinataire",
            "securitySetupTitle": "Protégez votre appareil",
            "securitySetupSubtitle": "Choisissez comment déverrouiller votre téléphone",
            "securityPinCard": "Code PIN",
            "securityPinCardHint": "4 à 6 chiffres",
            "securityPatternCard": "Schéma",
            "securityPatternCardHint": "reliez les points 3×3",
            "securityPasswordCard": "Mot de passe",
            "securityPasswordCardHint": "lettres et chiffres",
            "securitySkipCard": "Ignorer",
            "securitySkipCardHint": "sans mot de passe",
            "securityChooseHint": "Vous pourrez modifier ceci plus tard dans les paramètres",
            "securityEnterPin": "Saisissez un code PIN",
            "securityConfirmPin": "Confirmez le code PIN",
            "securityEnterPattern": "Dessinez un schéma",
            "securityConfirmPattern": "Dessinez à nouveau le schéma",
            "securityEnterPassword": "Saisissez un mot de passe",
            "securityConfirmPassword": "Confirmez le mot de passe",
            "securityPinTooShort": "Le PIN doit contenir 4 à 6 chiffres",
            "securityPasswordTooShort": "Le mot de passe doit contenir au moins 4 caractères",
            "securityPatternTooShort": "Reliez au moins 4 points",
            "securityMismatch": "Les saisies ne correspondent pas. Réessayez",
            "securityTryAgain": "Réessayer",
            "securitySkipHint": "Votre téléphone ne sera pas protégé",
            "securitySaved": "La protection de l'appareil est configurée",
            "settingsCustomTileSizes": "Tailles de tuiles avancées (jusqu'à 4×4)",
            "settingsCustomTileSizesSubtitle": "faites glisser le coin d'une tuile sur Start pour la redimensionner"
        },
        "es": {
            "welcomeTitle": "Bienvenido a <font color='{accent}'>OWP</font>",
            "connectToWifi": "Conectar a Wi-Fi",
            "skip": "Omitir",
            "skipWifiMessage": "¿Estás seguro de que quieres omitir la configuración de Wi-Fi?",
            "yes": "Sí",
            "no": "No",
            "userTitle": "Usuario",
            "usernameLabel": "Nombre de usuario",
            "passwordLabel": "Contraseña",
            "usernameRequired": "Introduce un nombre de usuario para continuar",
            "skipPasswordMessage": "¿Estás seguro de que quieres continuar sin contraseña?",
            "chooseTheme": "Elegir tema",
            "themeHint": "Toca un color — cada acento en OWP cambia al instante",
            "setupComplete": "Configuración completa",
            "setupCompleteHint": "Toca la marca de verificación para ir al escritorio",
            "desktopTitle": "OWP",
            "desktopSubtitle": "Marcador de posición temporal del escritorio",
            "detailLanguage": "Idioma",
            "detailAccent": "Acento",
            "detailWifi": "Wi-Fi",
            "detailUser": "Usuario",
            "wifiSkipped": "Omitido",
            "wifiNotSetUp": "No configurado",
            "userFallback": "Usuario",
            "restartOobe": "Reiniciar OOBE",
            "desktopPhone": "Teléfono",
            "desktopWaydroid": "Waydroid",
            "desktopSettings": "Configuración",
            "desktopFirefox": "Firefox",
            "desktopCellular": "Celular",
            "desktopWifi": "Wi-Fi",
            "desktopBluetooth": "Bluetooth",
            "desktopFiles": "Archivos",
            "desktopCamera": "Cámara",
            "desktopMusic": "Música",
            "widgetsPlayer": "Reproductor",
            "widgetsCalendar": "Calendario",
            "widgetsWeather": "Clima",
            "appListSearch": "Buscar",
            "actionCenterWifi": "Wi-Fi",
            "actionCenterBluetooth": "Bluetooth",
            "actionCenterAirplane": "Modo avión",
            "actionCenterRotation": "Bloqueo de rotación",
            "actionCenterSettings": "Toda la configuración",
            "actionCenterExpand": "Expandir",
            "actionCenterCollapse": "Contraer",
            "actionCenterClearAll": "Borrar todo",
            "actionCenterLocation": "Ubicación",
            "actionCenterFocus": "Asistencia de concentración",
            "actionCenterNightLight": "Luz nocturna",
            "actionCenterScreenshot": "Captura de pantalla",
            "actionCenterPower": "Energía",
            "notifGroupStore": "Tienda",
            "notifGroupAlarm": "Alarma",
            "notifGroupSystem": "Sistema",
            "notifGroupScreenshots": "Capturas",
            "notifStoreText": "Actualizaciones para 3 aplicaciones",
            "notifAlarmText": "Alarma 07:30 activada",
            "notifSystemText": "Almacenamiento casi lleno",
            "screenshotSaved": "Captura guardada",
            "flashlightHint": "Toca para apagar",
            "runningApps": "Aplicaciones abiertas",
            "closeAll": "cerrar todo",
            "closeApp": "cerrar",
            "noRunningApps": "No hay aplicaciones abiertas",
            "navBack": "Atrás",
            "navStart": "Inicio",
            "navSearch": "Buscar",
            "appStubTitle": "App: {name}",
            "quickActions": "Acciones rápidas",
            "notifications": "Nuevas notificaciones",
            "nowPlaying": "Reproduciendo",
            "notificationSample": "Nueva notificación",
            "toggleAirplane": "Modo avión",
            "toggleFlashlight": "Linterna",
            "toggleBatterySaver": "Ahorro de batería",
            "toggleLocation": "Ubicación",
            "openApp": "Abrir",
            "commandLabel": "Comando",
            "yesterday": "Ayer",
            "appAlarms": "Alarmas y reloj",
            "appCalculator": "Calculadora",
            "appCamera": "Cámara",
            "appFiles": "Archivos",
            "appBrowser": "Navegador",
            "appMail": "Correo",
            "appMaps": "Mapas",
            "appClock": "Reloj",
            "clockTabAlarm": "alarma",
            "clockTabWorld": "hora mundial",
            "clockTabTimer": "temporizador",
            "clockTabStopwatch": "cronómetro",
            "clockAlarm": "alarma",
            "clockNewAlarm": "nueva alarma",
            "clockNoAlarms": "Sin alarmas",
            "clockAlarmLabel": "etiqueta",
            "clockAlarmLabelPlaceholder": "Nombre de la alarma",
            "clockAlarmSnooze": "Posponer 5 min",
            "clockAlarmDismiss": "Descartar",
            "calculatorError": "Error",
            "clockStart": "iniciar",
            "clockPause": "pausa",
            "clockReset": "restablecer",
            "clockLap": "vuelta",
            "clockTimerDone": "¡Tiempo agotado!",
            "clockHours": "horas",
            "clockMinutes": "minutos",
            "clockSeconds": "segundos",
            "clockSameTime": "misma hora",
            "clockCityMoscow": "Moscú",
            "clockCityLondon": "Londres",
            "clockCityNewYork": "Nueva York",
            "clockCityTokyo": "Tokio",
            "clockCityBeijing": "Pekín",
            "mapsSearchPlaceholder": "Buscar lugar o ciudad",
            "mapsSearch": "buscar",
            "mapsMyLocation": "mi ubicación",
            "mapsSearching": "Buscando…",
            "mapsNoResults": "Nada encontrado",
            "mapsGeoError": "No se pudo determinar la ubicación",
            "mapsDefaultPlace": "Lóbnia, óblast de Moscú",
            "mapsAttribution": "© OpenStreetMap © CARTO",
            "appMicrosoftEdge": "Navegador",
            "appPhone": "Teléfono",
            "appPhotos": "Fotos",
            "appSettings": "Configuración",
            "photosTitle": "FOTOS",
            "photosTabAll": "todas las fotos",
            "photosTabAlbums": "álbumes",
            "photosEmpty": "Aún no hay fotos",
            "photosItems": "fotos",
            "photosSetLock": "en la pantalla de bloqueo",
            "photosSetStart": "como fondo de inicio",
            "photosApplied": "Hecho",
            "cameraTitle": "CÁMARA",
            "cameraSimulated": "VISOR SIMULADO",
            "cameraSimulatedHint": "No se detectó cámara — toca para enfocar",
            "cameraOpenGallery": "galería",
            "cameraLastPhoto": "última foto",
            "cameraSaved": "Guardado en Camera Roll",
            "cameraError": "Error de cámara",
            "appStore": "Tienda",
            "appTerminal": "Terminal",
            "terminalTitle": "TERMINAL",
            "terminalExternal": "externa",
            "terminalHint": "Escribe un comando y pulsa Intro.",
            "terminalUnavailable": "El terminal no está disponible",
            "appWeather": "Clima",
            "appMusic": "Música",
            "musicTitle": "MÚSICA",
            "musicTabNow": "ahora",
            "musicTabSongs": "canciones",
            "musicTabAlbums": "álbumes",
            "musicRefresh": "actualizar biblioteca",
            "musicEmpty": "No se encontró música",
            "musicUnknownArtist": "Artista desconocido",
            "musicUnknownAlbum": "Álbum desconocido",
            "appWaydroid": "Waydroid",
            "settingsTitle": "CONFIGURACIÓN",
            "settingsTabSystem": "sistema",
            "settingsTabApplications": "aplicaciones",
            "settingsTheme": "inicio+tema",
            "settingsNotifications": "notificaciones+acciones",
            "settingsNotificationsSubtitle": "gestionar el centro de acciones",
            "settingsWifi": "Wi-Fi",
            "settingsAirplane": "modo avión",
            "settingsBluetooth": "Bluetooth",
            "settingsAbout": "acerca de",
            "settingsAboutDevice": "información del dispositivo",
            "settingsAboutOs": "sistema operativo",
            "settingsAboutBuild": "versión",
            "settingsAboutModel": "modelo",
            "settingsAboutProcessor": "procesador",
            "settingsAboutGraphics": "gráficos",
            "settingsAboutRam": "memoria RAM",
            "settingsAboutResolution": "resolución de pantalla",
            "settingsLockScreen": "pantalla de bloqueo",
            "settingsLockScreenSubtitle": "tiempo de espera: 1 minuto",
            "settingsLockScreenHint": "Los ajustes de tiempo de espera y pantalla de bloqueo llegarán en la siguiente etapa.",
            "settingsLanguage": "idioma + región",
            "settingsLanguageSubtitle": "idioma de la interfaz",
            "settingsLanguagePage": "idioma y región",
            "settingsLanguageInterface": "idioma de la interfaz",
            "settingsLanguageHint": "La interfaz cambia al instante, sin reiniciar el shell.",
            "settingsKeyboard": "teclado",
            "settingsKeyboardSubtitle": "distribuciones activas",
            "settingsKeyboardPage": "teclado",
            "settingsKeyboardLayouts": "distribuciones activas",
            "settingsKeyboardHint": "Activa dos o más distribuciones y cambia con la tecla del globo o deslizando la barra espaciadora.",
            "settingsSecurity": "método de desbloqueo",
            "settingsSecuritySubtitle": "PIN, patrón o contraseña",
            "settingsSecurityNone": "Sin contraseña",
            "settingsSecurityPin": "Código PIN",
            "settingsSecurityPattern": "Patrón",
            "settingsSecurityPassword": "Contraseña",
            "settingsSecurityPinField": "Nuevo PIN (4–6 dígitos)",
            "settingsSecurityPasswordField": "Nueva contraseña",
            "settingsSecurityPatternPad": "Dibuja un patrón de desbloqueo",
            "settingsSecurityInvalidPin": "El PIN debe contener 4–6 dígitos",
            "settingsSecurityInvalidPassword": "La contraseña no puede estar vacía",
            "settingsSecurityInvalidPattern": "Conecta al menos 4 puntos",
            "settingsSecuritySaved": "Guardado",
            "lockEnterPin": "Introduce el PIN",
            "lockEnterPattern": "Dibuja tu patrón",
            "lockEnterPassword": "Introduce la contraseña",
            "lockWrongPin": "PIN incorrecto",
            "lockWrongPattern": "Patrón incorrecto",
            "lockWrongPassword": "Contraseña incorrecta",
            "lockTryAgain": "Inténtalo de nuevo",
            "lockUnlock": "desbloquear",
            "keyboardLayoutRussian": "Ruso",
            "keyboardLayoutEnglish": "Inglés",
            "keyboardLayoutGerman": "Alemán",
            "keyboardLayoutFrench": "Francés",
            "keyboardLayoutSpanish": "Español",
            "keyboardLayoutChinese": "Chino",
            "settingsNotificationsLockScreen": "mostrar notificaciones en la pantalla de bloqueo",
            "settingsNotificationsLockScreenSubtitle": "las notificaciones aparecen en la pantalla de bloqueo",
            "settingsNotificationsQuickActions": "acciones rápidas en el centro de acciones",
            "settingsWifiAvailable": "redes disponibles",
            "settingsWifiSaved": "redes guardadas",
            "settingsBluetoothDevices": "dispositivos",
            "settingsBluetoothPaired": "vinculado",
            "settingsBluetoothNotPaired": "listo para vincular",
            "settingsAirplaneDescription": "El modo avión desactiva los módulos inalámbricos. Aún puedes usar el teléfono para juegos, música y otras actividades sin conexión.",
            "settingsOn": "activado",
            "settingsOff": "desactivado",
            "settingsPhotos": "fotos",
            "settingsPhotosSubtitle": "cámara y álbumes",
            "settingsMusic": "música",
            "settingsMusicSubtitle": "colección",
            "settingsStore": "tienda",
            "settingsStoreSubtitle": "descargar más aplicaciones",
            "settingsMaps": "mapas",
            "settingsMapsSubtitle": "lugares y direcciones",
            "settingsThemePage": "tema",
            "settingsAboutPage": "acerca de",
            "phoneTitle": "TELÉFONO",
            "phoneTabHistory": "historial",
            "phoneTabDialpad": "teclado",
            "phoneTabContacts": "contactos",
            "phoneEnterNumber": "introducir número",
            "phoneCall": "llamar",
            "phoneEndCall": "finalizar",
            "phoneCalling": "llamando...",
            "phoneOutgoing": "saliente",
            "phoneMissed": "perdida",
            "phoneIncoming": "entrante",
            "accentLime": "Lima",
            "accentGreen": "Verde",
            "accentEmerald": "Esmeralda",
            "accentTeal": "Turquesa",
            "accentCyan": "Cian",
            "accentCobalt": "Cobalto",
            "accentIndigo": "Índigo",
            "accentViolet": "Violeta",
            "accentPink": "Rosa",
            "accentMagenta": "Magenta",
            "accentCrimson": "Carmesí",
            "accentRed": "Rojo",
            "accentOrange": "Naranja",
            "accentAmber": "Ámbar",
            "accentYellow": "Amarillo",
            "accentBrown": "Marrón",
            "accentOlive": "Oliva",
            "accentSteel": "Acero",
            "accentMauve": "Malva",
            "accentTaupe": "Topo",
            "settingsStartBackground": "imagen de fondo",
            "settingsStartBackgroundSubtitle": "mostrar un fondo único detrás de los mosaicos",
            "settingsTileOpacity": "transparencia de los mosaicos",
            "settingsWallpaper": "fondo de pantalla",
            "settingsChoosePhoto": "elegir foto",
            "settingsCustomPhoto": "foto personalizada",
            "settingsLockWallpaper": "fondo de la pantalla de bloqueo",
            "settingsLockTimeout": "tiempo de espera",
            "settingsLockNow": "bloquear ahora",
            "settingsLockTimeoutNever": "nunca",
            "settingsLockTimeout30s": "30 segundos",
            "settingsLockTimeout1m": "1 minuto",
            "settingsLockTimeout3m": "3 minutos",
            "settingsLockTimeout5m": "5 minutos",
            "settingsLockTimeout10m": "10 minutos",
            "lockScreenSwipeUp": "desliza hacia arriba para desbloquear",
            "lockScreenNotifications": "notificaciones",
            "lockScreenBattery": "batería",
            "actionCenterLock": "bloquear",
            "wallpaperAurora": "Aurora",
            "wallpaperDusk": "Ocaso",
            "wallpaperTide": "Marea",
            "wallpaperPrism": "Prisma",
            "wallpaperEmber": "Brasa",
            "wallpaperMono": "Monocromo",
            "weatherTitle": "CLIMA",
            "weatherTabNow": "ahora",
            "weatherTabForecast": "pronóstico",
            "weatherFeelsLike": "sensación",
            "weatherHumidity": "humedad",
            "weatherWind": "viento",
            "weatherPressure": "presión",
            "weatherRefresh": "actualizar",
            "weatherUpdated": "actualizado",
            "weatherChangeCity": "cambiar ciudad",
            "weatherMyLocation": "mi ubicación",
            "weatherSearchCity": "buscar ciudad",
            "weatherCityPlaceholder": "nombre de la ciudad",
            "weatherNoResults": "No se encontraron ciudades",
            "weatherLoading": "Cargando…",
            "weatherError": "No se pudieron cargar los datos del clima",
            "weatherDefaultCity": "Lobnia",
            "weatherToday": "Hoy",
            "weatherWindUnit": "km/h",
            "weatherPressureUnit": "hPa",
            "weatherClear": "Despejado",
            "weatherPartlyCloudy": "Parcialmente nublado",
            "weatherOvercast": "Cubierto",
            "weatherFog": "Niebla",
            "weatherDrizzle": "Llovizna",
            "weatherRain": "Lluvia",
            "weatherFreezingRain": "Lluvia helada",
            "weatherSnow": "Nieve",
            "weatherShowers": "Chubascos",
            "weatherThunderstorm": "Tormenta",
            "weatherUnknown": "Desconocido",
            "edit": "editar",
            "crop": "recortar",
            "draw": "dibujar",
            "delete": "eliminar",
            "save": "guardar",
            "cancel": "cancelar",
            "slideDownToPowerOff": "desliza hacia abajo para apagar",
            "reboot": "reiniciar",
            "powerOff": "apagar",
            "goodbye": "Adiós…",
            "clear": "borrar",
            "free": "libre",
            "photosEditSaved": "Foto editada guardada",
            "photosDeleted": "Foto eliminada",
            "photosSaveFailed": "No se pudieron guardar los cambios",
            "filesTitle": "ARCHIVOS",
            "filesTabDevice": "dispositivo",
            "filesTabRecent": "recientes",
            "filesHome": "Carpeta personal",
            "filesDownloads": "Descargas",
            "filesMusic": "Música",
            "filesPictures": "Imágenes",
            "filesDocuments": "Documentos",
            "filesNewFolder": "Nueva carpeta",
            "filesFolderName": "Nombre de la carpeta",
            "filesCreate": "crear",
            "filesEmpty": "No hay archivos aquí",
            "filesRecentEmpty": "No hay archivos recientes",
            "filesPreviewUnavailable": "Vista previa no disponible",
            "filesDeleteTitle": "Eliminar",
            "filesDeleteMessage": "¿Eliminar «{name}»?",
            "filesDeleted": "Eliminado",
            "filesDeleteFailed": "No se pudo eliminar",
            "filesFolderCreated": "Carpeta creada",
            "filesFolderFailed": "No se pudo crear la carpeta",
            "mailTitle": "CORREO",
            "mailTabAll": "todo",
            "mailTabUnread": "no leídos",
            "mailEmpty": "No hay mensajes",
            "mailUnreadEmpty": "No hay mensajes sin leer",
            "mailCompose": "nuevo mensaje",
            "mailTo": "para",
            "mailSubject": "asunto",
            "mailBody": "mensaje",
            "mailSend": "enviar",
            "mailMe": "Yo",
            "mailSent": "Mensaje enviado",
            "mailNoSubject": "(sin asunto)",
            "mailNoRecipient": "Introduce un destinatario",
            "securitySetupTitle": "Protege tu dispositivo",
            "securitySetupSubtitle": "Elige cómo quieres desbloquear el teléfono",
            "securityPinCard": "Código PIN",
            "securityPinCardHint": "4–6 dígitos",
            "securityPatternCard": "Patrón",
            "securityPatternCardHint": "conecta puntos 3×3",
            "securityPasswordCard": "Contraseña",
            "securityPasswordCardHint": "letras y números",
            "securitySkipCard": "Omitir",
            "securitySkipCardHint": "sin contraseña",
            "securityChooseHint": "Puedes cambiarlo más tarde en Ajustes",
            "securityEnterPin": "Introduce un PIN",
            "securityConfirmPin": "Confirma el PIN",
            "securityEnterPattern": "Dibuja un patrón",
            "securityConfirmPattern": "Dibuja el patrón de nuevo",
            "securityEnterPassword": "Introduce una contraseña",
            "securityConfirmPassword": "Confirma la contraseña",
            "securityPinTooShort": "El PIN debe contener 4–6 dígitos",
            "securityPasswordTooShort": "La contraseña debe tener al menos 4 caracteres",
            "securityPatternTooShort": "Conecta al menos 4 puntos",
            "securityMismatch": "Las entradas no coinciden. Inténtalo de nuevo",
            "securityTryAgain": "Inténtalo de nuevo",
            "securitySkipHint": "Tu teléfono no estará protegido",
            "securitySaved": "La protección del dispositivo está configurada",
            "settingsCustomTileSizes": "Tamaños de mosaico avanzados (hasta 4×4)",
            "settingsCustomTileSizesSubtitle": "arrastra la esquina de un mosaico en Inicio para cambiar su tamaño"
        },
        "zh": {
            "welcomeTitle": "欢迎使用 <font color='{accent}'>OWP</font>",
            "connectToWifi": "连接到 Wi-Fi",
            "skip": "跳过",
            "skipWifiMessage": "确定要跳过 Wi-Fi 设置吗？",
            "yes": "是",
            "no": "否",
            "userTitle": "用户",
            "usernameLabel": "用户名",
            "passwordLabel": "密码",
            "usernameRequired": "请输入用户名以继续",
            "skipPasswordMessage": "确定要在没有密码的情况下继续吗？",
            "chooseTheme": "选择主题",
            "themeHint": "点击颜色 — OWP 中的每个强调色会立即更改",
            "setupComplete": "设置完成",
            "setupCompleteHint": "点击对勾进入桌面",
            "desktopTitle": "OWP",
            "desktopSubtitle": "临时桌面占位符",
            "detailLanguage": "语言",
            "detailAccent": "强调色",
            "detailWifi": "Wi-Fi",
            "detailUser": "用户",
            "wifiSkipped": "已跳过",
            "wifiNotSetUp": "未设置",
            "userFallback": "用户",
            "restartOobe": "重新启动 OOBE",
            "desktopPhone": "电话",
            "desktopWaydroid": "Waydroid",
            "desktopSettings": "设置",
            "desktopFirefox": "Firefox",
            "desktopCellular": "移动数据",
            "desktopWifi": "Wi-Fi",
            "desktopBluetooth": "蓝牙",
            "desktopFiles": "文件",
            "desktopCamera": "相机",
            "desktopMusic": "音乐",
            "widgetsPlayer": "播放器",
            "widgetsCalendar": "日历",
            "widgetsWeather": "天气",
            "appListSearch": "搜索",
            "actionCenterWifi": "Wi-Fi",
            "actionCenterBluetooth": "蓝牙",
            "actionCenterAirplane": "飞行模式",
            "actionCenterRotation": "旋转锁定",
            "actionCenterSettings": "所有设置",
            "actionCenterExpand": "展开",
            "actionCenterCollapse": "折叠",
            "actionCenterClearAll": "全部清除",
            "actionCenterLocation": "位置",
            "actionCenterFocus": "专注助手",
            "actionCenterNightLight": "夜间模式",
            "actionCenterScreenshot": "屏幕截图",
            "actionCenterPower": "电源",
            "notifGroupStore": "商店",
            "notifGroupAlarm": "闹钟",
            "notifGroupSystem": "系统",
            "notifGroupScreenshots": "截图",
            "notifStoreText": "3 个应用有更新",
            "notifAlarmText": "闹钟 07:30 已启用",
            "notifSystemText": "存储空间即将用尽",
            "screenshotSaved": "截图已保存",
            "flashlightHint": "点击任意位置关闭",
            "runningApps": "打开的应用程序",
            "closeAll": "全部关闭",
            "closeApp": "关闭",
            "noRunningApps": "没有打开的应用",
            "navBack": "返回",
            "navStart": "开始",
            "navSearch": "搜索",
            "appStubTitle": "应用: {name}",
            "quickActions": "快速操作",
            "notifications": "新通知",
            "nowPlaying": "正在播放",
            "notificationSample": "新通知",
            "toggleAirplane": "飞行模式",
            "toggleFlashlight": "手电筒",
            "toggleBatterySaver": "节电模式",
            "toggleLocation": "位置",
            "openApp": "打开",
            "commandLabel": "命令",
            "yesterday": "昨天",
            "appAlarms": "闹钟和时钟",
            "appCalculator": "计算器",
            "appCamera": "相机",
            "appFiles": "文件",
            "appBrowser": "浏览器",
            "appMail": "邮件",
            "appMaps": "地图",
            "appClock": "时钟",
            "clockTabAlarm": "闹钟",
            "clockTabWorld": "世界时间",
            "clockTabTimer": "计时器",
            "clockTabStopwatch": "秒表",
            "clockAlarm": "闹钟",
            "clockNewAlarm": "新建闹钟",
            "clockNoAlarms": "没有闹钟",
            "clockAlarmLabel": "标签",
            "clockAlarmLabelPlaceholder": "闹钟名称",
            "clockAlarmSnooze": "稍后 5 分钟",
            "clockAlarmDismiss": "关闭",
            "calculatorError": "错误",
            "clockStart": "开始",
            "clockPause": "暂停",
            "clockReset": "重置",
            "clockLap": "计次",
            "clockTimerDone": "时间到！",
            "clockHours": "小时",
            "clockMinutes": "分钟",
            "clockSeconds": "秒",
            "clockSameTime": "相同时间",
            "clockCityMoscow": "莫斯科",
            "clockCityLondon": "伦敦",
            "clockCityNewYork": "纽约",
            "clockCityTokyo": "东京",
            "clockCityBeijing": "北京",
            "mapsSearchPlaceholder": "搜索地点或城市",
            "mapsSearch": "搜索",
            "mapsMyLocation": "我的位置",
            "mapsSearching": "搜索中…",
            "mapsNoResults": "未找到",
            "mapsGeoError": "无法确定位置",
            "mapsDefaultPlace": "洛布尼亚，莫斯科州",
            "mapsAttribution": "© OpenStreetMap © CARTO",
            "appMicrosoftEdge": "浏览器",
            "appPhone": "电话",
            "appPhotos": "照片",
            "appSettings": "设置",
            "photosTitle": "照片",
            "photosTabAll": "所有照片",
            "photosTabAlbums": "相册",
            "photosEmpty": "还没有照片",
            "photosItems": "张照片",
            "photosSetLock": "设为锁屏",
            "photosSetStart": "设为开始背景",
            "photosApplied": "完成",
            "cameraTitle": "相机",
            "cameraSimulated": "模拟取景器",
            "cameraSimulatedHint": "未检测到相机 — 点击对焦",
            "cameraOpenGallery": "图库",
            "cameraLastPhoto": "最近照片",
            "cameraSaved": "已保存到相机胶卷",
            "cameraError": "相机错误",
            "appStore": "商店",
            "appTerminal": "终端",
            "terminalTitle": "终端",
            "terminalExternal": "外部",
            "terminalHint": "输入命令并按回车。",
            "terminalUnavailable": "终端后端不可用",
            "appWeather": "天气",
            "appMusic": "音乐",
            "musicTitle": "音乐",
            "musicTabNow": "正在播放",
            "musicTabSongs": "歌曲",
            "musicTabAlbums": "专辑",
            "musicRefresh": "刷新媒体库",
            "musicEmpty": "未找到音乐",
            "musicUnknownArtist": "未知艺术家",
            "musicUnknownAlbum": "未知专辑",
            "appWaydroid": "Waydroid",
            "settingsTitle": "设置",
            "settingsTabSystem": "系统",
            "settingsTabApplications": "应用",
            "settingsTheme": "开始+主题",
            "settingsNotifications": "通知+操作",
            "settingsNotificationsSubtitle": "管理操作中心",
            "settingsWifi": "Wi-Fi",
            "settingsAirplane": "飞行模式",
            "settingsBluetooth": "蓝牙",
            "settingsAbout": "关于",
            "settingsAboutDevice": "设备信息",
            "settingsAboutOs": "操作系统",
            "settingsAboutBuild": "版本号",
            "settingsAboutModel": "设备型号",
            "settingsAboutProcessor": "处理器",
            "settingsAboutGraphics": "显卡",
            "settingsAboutRam": "内存",
            "settingsAboutResolution": "屏幕分辨率",
            "settingsLockScreen": "锁屏",
            "settingsLockScreenSubtitle": "屏幕超时：1 分钟",
            "settingsLockScreenHint": "屏幕超时和锁屏设置将在下一阶段提供。",
            "settingsLanguage": "语言和区域",
            "settingsLanguageSubtitle": "界面语言",
            "settingsLanguagePage": "语言和区域",
            "settingsLanguageInterface": "界面语言",
            "settingsLanguageHint": "界面会立即切换，无需重新启动外壳。",
            "settingsKeyboard": "键盘",
            "settingsKeyboardSubtitle": "已启用的布局",
            "settingsKeyboardPage": "键盘",
            "settingsKeyboardLayouts": "已启用的布局",
            "settingsKeyboardHint": "启用两种或更多布局，然后使用地球键或在空格键上滑动进行切换。",
            "settingsSecurity": "解锁方式",
            "settingsSecuritySubtitle": "PIN、图案或密码",
            "settingsSecurityNone": "无密码",
            "settingsSecurityPin": "PIN 码",
            "settingsSecurityPattern": "图案",
            "settingsSecurityPassword": "密码",
            "settingsSecurityPinField": "新 PIN（4–6 位数字）",
            "settingsSecurityPasswordField": "新密码",
            "settingsSecurityPatternPad": "绘制解锁图案",
            "settingsSecurityInvalidPin": "PIN 必须包含 4–6 位数字",
            "settingsSecurityInvalidPassword": "密码不能为空",
            "settingsSecurityInvalidPattern": "至少连接 4 个点",
            "settingsSecuritySaved": "已保存",
            "lockEnterPin": "输入 PIN",
            "lockEnterPattern": "绘制图案",
            "lockEnterPassword": "输入密码",
            "lockWrongPin": "PIN 错误",
            "lockWrongPattern": "图案错误",
            "lockWrongPassword": "密码错误",
            "lockTryAgain": "重试",
            "lockUnlock": "解锁",
            "keyboardLayoutRussian": "俄语",
            "keyboardLayoutEnglish": "英语",
            "keyboardLayoutGerman": "德语",
            "keyboardLayoutFrench": "法语",
            "keyboardLayoutSpanish": "西班牙语",
            "keyboardLayoutChinese": "中文",
            "settingsNotificationsLockScreen": "在锁屏上显示通知",
            "settingsNotificationsLockScreenSubtitle": "通知会显示在锁屏上",
            "settingsNotificationsQuickActions": "操作中心中的快速操作",
            "settingsWifiAvailable": "可用网络",
            "settingsWifiSaved": "已保存的网络",
            "settingsBluetoothDevices": "设备",
            "settingsBluetoothPaired": "已配对",
            "settingsBluetoothNotPaired": "准备配对",
            "settingsAirplaneDescription": "飞行模式会关闭无线模块。你仍然可以使用手机玩游戏、听音乐以及进行其他离线活动。",
            "settingsOn": "开",
            "settingsOff": "关",
            "settingsPhotos": "照片",
            "settingsPhotosSubtitle": "相机胶卷和相册",
            "settingsMusic": "音乐",
            "settingsMusicSubtitle": "收藏",
            "settingsStore": "商店",
            "settingsStoreSubtitle": "下载更多应用",
            "settingsMaps": "地图",
            "settingsMapsSubtitle": "地点和路线",
            "settingsThemePage": "主题",
            "settingsAboutPage": "关于",
            "phoneTitle": "电话",
            "phoneTabHistory": "通话记录",
            "phoneTabDialpad": "拨号键盘",
            "phoneTabContacts": "联系人",
            "phoneEnterNumber": "输入号码",
            "phoneCall": "呼叫",
            "phoneEndCall": "结束通话",
            "phoneCalling": "正在呼叫...",
            "phoneOutgoing": "呼出",
            "phoneMissed": "未接",
            "phoneIncoming": "呼入",
            "accentLime": "青柠",
            "accentGreen": "绿色",
            "accentEmerald": "翡翠",
            "accentTeal": "青色",
            "accentCyan": "蓝绿",
            "accentCobalt": "钴蓝",
            "accentIndigo": "靛蓝",
            "accentViolet": "紫罗兰",
            "accentPink": "粉色",
            "accentMagenta": "品红",
            "accentCrimson": "深红",
            "accentRed": "红色",
            "accentOrange": "橙色",
            "accentAmber": "琥珀",
            "accentYellow": "黄色",
            "accentBrown": "棕色",
            "accentOlive": "橄榄",
            "accentSteel": "钢色",
            "accentMauve": "淡紫",
            "accentTaupe": "灰褐",
            "settingsStartBackground": "背景图像",
            "settingsStartBackgroundSubtitle": "在磁贴后面显示一张壁纸",
            "settingsTileOpacity": "磁贴透明度",
            "settingsWallpaper": "壁纸",
            "settingsChoosePhoto": "选择照片",
            "settingsCustomPhoto": "自定义照片",
            "settingsLockWallpaper": "锁屏壁纸",
            "settingsLockTimeout": "屏幕超时",
            "settingsLockNow": "立即锁定",
            "settingsLockTimeoutNever": "从不",
            "settingsLockTimeout30s": "30 秒",
            "settingsLockTimeout1m": "1 分钟",
            "settingsLockTimeout3m": "3 分钟",
            "settingsLockTimeout5m": "5 分钟",
            "settingsLockTimeout10m": "10 分钟",
            "lockScreenSwipeUp": "向上滑动以解锁",
            "lockScreenNotifications": "通知",
            "lockScreenBattery": "电池",
            "actionCenterLock": "锁定",
            "wallpaperAurora": "极光",
            "wallpaperDusk": "暮色",
            "wallpaperTide": "潮汐",
            "wallpaperPrism": "棱镜",
            "wallpaperEmber": "余烬",
            "wallpaperMono": "单色",
            "weatherTitle": "天气",
            "weatherTabNow": "现在",
            "weatherTabForecast": "预报",
            "weatherFeelsLike": "体感温度",
            "weatherHumidity": "湿度",
            "weatherWind": "风速",
            "weatherPressure": "气压",
            "weatherRefresh": "刷新",
            "weatherUpdated": "已更新",
            "weatherChangeCity": "更换城市",
            "weatherMyLocation": "我的位置",
            "weatherSearchCity": "搜索城市",
            "weatherCityPlaceholder": "城市名称",
            "weatherNoResults": "未找到城市",
            "weatherLoading": "正在加载…",
            "weatherError": "无法加载天气数据",
            "weatherDefaultCity": "洛布尼亚",
            "weatherToday": "今天",
            "weatherWindUnit": "公里/小时",
            "weatherPressureUnit": "百帕",
            "weatherClear": "晴",
            "weatherPartlyCloudy": "局部多云",
            "weatherOvercast": "阴",
            "weatherFog": "雾",
            "weatherDrizzle": "毛毛雨",
            "weatherRain": "雨",
            "weatherFreezingRain": "冻雨",
            "weatherSnow": "雪",
            "weatherShowers": "阵雨",
            "weatherThunderstorm": "雷暴",
            "weatherUnknown": "未知",
            "edit": "编辑",
            "crop": "裁剪",
            "draw": "绘制",
            "delete": "删除",
            "save": "保存",
            "cancel": "取消",
            "slideDownToPowerOff": "向下滑动关机",
            "reboot": "重新启动",
            "powerOff": "关机",
            "goodbye": "再见…",
            "clear": "清除",
            "free": "自由",
            "photosEditSaved": "已保存编辑后的照片",
            "photosDeleted": "照片已删除",
            "photosSaveFailed": "无法保存更改",
            "filesTitle": "文件",
            "filesTabDevice": "设备",
            "filesTabRecent": "最近",
            "filesHome": "主文件夹",
            "filesDownloads": "下载",
            "filesMusic": "音乐",
            "filesPictures": "图片",
            "filesDocuments": "文档",
            "filesNewFolder": "新建文件夹",
            "filesFolderName": "文件夹名称",
            "filesCreate": "创建",
            "filesEmpty": "此处没有文件",
            "filesRecentEmpty": "没有最近的文件",
            "filesPreviewUnavailable": "无法预览",
            "filesDeleteTitle": "删除",
            "filesDeleteMessage": "删除“{name}”？",
            "filesDeleted": "已删除",
            "filesDeleteFailed": "无法删除",
            "filesFolderCreated": "文件夹已创建",
            "filesFolderFailed": "无法创建文件夹",
            "mailTitle": "邮件",
            "mailTabAll": "全部",
            "mailTabUnread": "未读",
            "mailEmpty": "没有邮件",
            "mailUnreadEmpty": "没有未读邮件",
            "mailCompose": "新邮件",
            "mailTo": "收件人",
            "mailSubject": "主题",
            "mailBody": "正文",
            "mailSend": "发送",
            "mailMe": "我",
            "mailSent": "邮件已发送",
            "mailNoSubject": "（无主题）",
            "mailNoRecipient": "请输入收件人",
            "securitySetupTitle": "保护你的设备",
            "securitySetupSubtitle": "选择解锁手机的方式",
            "securityPinCard": "PIN 码",
            "securityPinCardHint": "4–6 位数字",
            "securityPatternCard": "图案",
            "securityPatternCardHint": "连接 3×3 个点",
            "securityPasswordCard": "密码",
            "securityPasswordCardHint": "字母和数字",
            "securitySkipCard": "跳过",
            "securitySkipCardHint": "不设密码",
            "securityChooseHint": "以后可以在设置中更改",
            "securityEnterPin": "输入 PIN 码",
            "securityConfirmPin": "确认 PIN 码",
            "securityEnterPattern": "绘制图案",
            "securityConfirmPattern": "再次绘制图案",
            "securityEnterPassword": "输入密码",
            "securityConfirmPassword": "确认密码",
            "securityPinTooShort": "PIN 码必须包含 4–6 位数字",
            "securityPasswordTooShort": "密码至少需要 4 个字符",
            "securityPatternTooShort": "至少连接 4 个点",
            "securityMismatch": "两次输入不一致，请重试",
            "securityTryAgain": "重试",
            "securitySkipHint": "你的手机将不受保护",
            "securitySaved": "设备保护已设置",
            "settingsCustomTileSizes": "高级磁贴尺寸（最大 4×4）",
            "settingsCustomTileSizesSubtitle": "在“开始”屏幕上拖动磁贴的边角以调整大小",
        }
    }

    function tr(key, lang) {
        var code = lang !== undefined ? lang : languageCode;
        var dict = translationsTable[code];
        if (dict !== undefined && dict[key] !== undefined)
            return dict[key];
        var en = translationsTable["en"];
        if (en !== undefined && en[key] !== undefined)
            return en[key];
        return key;
    }

    // --- music player -----------------------------------------------------
    // The singleton owns the only MediaPlayer in the shell, so playback
    // continues while MusicApp is closed and the Start screen widget can
    // control the very same queue.
    property var musicPlaylist: []
    property int currentTrackIndex: -1
    property string currentTrackTitle: ""
    property string currentTrackArtist: ""
    property string currentTrackAlbum: ""
    readonly property bool isPlaying: musicPlayer.playbackState === MediaPlayer.PlayingState
    readonly property real trackPosition: musicPlayer.position
    readonly property real trackDuration: musicPlayer.duration
    //! Output gain shared with the system volume overlay (0.0–1.0).
    property real playerVolume: 0.5

    function refreshMusicLibrary() {
        if (!hasSystemLauncher()) {
            musicPlaylist = []
            return
        }
        var tracks = systemLauncher.scanMusicLibrary() || []
        musicPlaylist = tracks
        if (tracks.length === 0) {
            currentTrackIndex = -1
            currentTrackTitle = ""
            currentTrackArtist = ""
            currentTrackAlbum = ""
            musicPlayer.stop()
            musicPlayer.source = ""
            return
        }
        if (currentTrackIndex < 0 || currentTrackIndex >= tracks.length)
            selectTrack(0, false)
    }

    function selectTrack(index, autoplay) {
        var playlist = musicPlaylist || []
        if (index < 0 || index >= playlist.length)
            return
        var track = playlist[index]
        currentTrackIndex = index
        currentTrackTitle = String(track.title || "")
        currentTrackArtist = String(track.artist || "")
        currentTrackAlbum = String(track.album || "")
        musicPlayer.source = String(track.url || "")
        if (autoplay !== false)
            musicPlayer.play()
        else
            musicPlayer.pause()
    }

    function playTrack(index) {
        selectTrack(index, true)
    }

    function togglePlayPause() {
        if (musicPlaylist.length === 0)
            return
        if (currentTrackIndex < 0) {
            selectTrack(0, true)
            return
        }
        if (musicPlayer.playbackState === MediaPlayer.PlayingState)
            musicPlayer.pause()
        else
            musicPlayer.play()
    }

    function nextTrack() {
        var count = musicPlaylist.length
        if (count === 0)
            return
        playTrack((Math.max(0, currentTrackIndex) + 1) % count)
    }

    function prevTrack() {
        var count = musicPlaylist.length
        if (count === 0)
            return
        if (currentTrackIndex <= 0)
            playTrack(count - 1)
        else
            playTrack(currentTrackIndex - 1)
    }

    function seekTo(milliseconds) {
        var duration = musicPlayer.duration
        if (duration <= 0)
            return
        var target = Number(milliseconds) || 0
        musicPlayer.position = Math.max(0, Math.min(duration, target))
    }

    property MediaPlayer player: MediaPlayer {
        id: musicPlayer
        audioOutput: AudioOutput {
            volume: app.playerVolume
        }

        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.EndOfMedia)
                app.nextTrack()
        }
        onErrorOccurred: function(error, errorString) {
            console.warn("music player:", errorString)
        }
    }

    // Keep the built-in player in sync with the real system volume, no matter
    // whether the change came from the overlay or from another process.
    property Connections volumeSync: Connections {
        target: typeof systemLauncher !== "undefined" ? systemLauncher : null

        function onVolumeLevelChanged() {
            if (app.hasSystemLauncher())
                app.playerVolume = app.systemVolumeGain()
        }

        function onVolumeMutedChanged() {
            if (app.hasSystemLauncher())
                app.playerVolume = app.systemVolumeGain()
        }
    }

    function systemVolumeGain() {
        if (!app.hasSystemLauncher())
            return app.playerVolume
        return app.systemVolumeMuted() ? 0 : systemLauncher.volumeLevel / 100
    }

    function systemVolumeMuted() {
        return app.hasSystemLauncher() && systemLauncher.volumeMuted
    }

    // --- application registry --------------------------------------------
    // Single source of truth for built-in apps. StartScreen, AppListPage and
    // ActionCenter all resolve names/icons/ids through this list, so a name
    // can never drift between screens.
    readonly property var applications: [
        { "id": "phone",         "nameKey": "appPhone",         "icon": "../assets/icons/phone.svg" },
        { "id": "settings",      "nameKey": "appSettings",      "icon": "../assets/icons/settings.svg" },
        { "id": "files",         "nameKey": "appFiles",         "icon": "../assets/icons/files.svg" },
        { "id": "weather",       "nameKey": "appWeather",       "icon": "../assets/icons/weather.svg" },
        { "id": "browser",       "nameKey": "appBrowser",       "icon": "../assets/icons/browser.svg", "command": "https://duckduckgo.com" },
        { "id": "clock",         "nameKey": "appClock",        "icon": "../assets/icons/clock.svg" },
        { "id": "calculator",    "nameKey": "appCalculator",    "icon": "../assets/icons/calculator.svg" },
        { "id": "camera",        "nameKey": "appCamera",        "icon": "../assets/icons/camera.svg" },
        { "id": "mail",          "nameKey": "appMail",          "icon": "../assets/icons/mail.svg" },
        { "id": "maps",          "nameKey": "appMaps",          "icon": "../assets/icons/location.svg" },
        { "id": "microsoftEdge", "nameKey": "appMicrosoftEdge", "icon": "../assets/icons/browser.svg", "command": "https://duckduckgo.com" },
        { "id": "photos",        "nameKey": "appPhotos",        "icon": "../assets/icons/photos.svg" },
        { "id": "store",         "nameKey": "appStore",         "icon": "../assets/icons/store.svg" },
        { "id": "music",         "nameKey": "appMusic",         "icon": "../assets/icons/music.svg" },
        { "id": "terminal",      "nameKey": "appTerminal",      "icon": "../assets/icons/terminal.svg" },
        { "id": "waydroid",      "nameKey": "appWaydroid",      "icon": "../assets/icons/waydroid.svg" }
    ]

    function appById(appId) {
        for (let i = 0; i < applications.length; ++i) {
            if (applications[i].id === appId)
                return applications[i];
        }
        return null;
    }

    function appName(appId) {
        var entry = appById(appId);
        return entry !== null ? tr(entry.nameKey) : appId;
    }

    // Alphabetical app list for AppListPage with letter section markers that
    // follow the current language.
    function applicationSections() {
        const items = [];
        for (let i = 0; i < applications.length; ++i) {
            const entry = applications[i];
            items.push({
                "id": entry.id,
                "name": tr(entry.nameKey),
                "icon": entry.icon
            });
        }
        items.sort(function(a, b) { return a.name.localeCompare(b.name); });

        const result = [];
        let letter = "";
        for (let j = 0; j < items.length; ++j) {
            const item = items[j];
            const first = item.name.length > 0
                    ? item.name.charAt(0).toUpperCase() : "#";
            if (first !== letter) {
                letter = first;
                result.push({ "section": letter });
            }
            result.push(item);
        }
        return result;
    }

    // --- native launcher / system applications ---------------------------
    // systemLauncher is registered by main.py. When the QML shell is opened
    // directly with qml6 the identifier does not exist, so all callers must
    // use these helpers and fall back to AppStub.
    function hasSystemLauncher() {
        return typeof systemLauncher !== "undefined" && systemLauncher !== null;
    }

    // --- screen orientation ------------------------------------------------
    function normalizeOrientation(angle) {
        const value = Math.round(Number(angle))
        if (!isFinite(value))
            return 0
        if (value === 90 || value === -270)
            return 90
        if (value === 270 || value === -90)
            return 270
        return 0
    }

    function setOrientationAngle(angle) {
        if (rotationLocked)
            return false
        const next = normalizeOrientation(angle)
        if (next === orientationAngle)
            return false
        orientationAngle = next
        return true
    }

    //! Cycles the panel through 0 -> 90 -> 270 -> 0.  Ctrl+R uses this.
    function rotateScreen() {
        if (rotationLocked)
            return false
        return setOrientationAngle(orientationAngle === 0 ? 90
                                   : (orientationAngle === 90 ? 270 : 0))
    }

    // User-installed Android applications exposed by Waydroid.  System
    // packages from the AOSP/LineageOS image are filtered in main.py.
    function installedAndroidApps() {
        if (!hasSystemLauncher())
            return [];
        return systemLauncher.getInstalledWaydroidPackages() || [];
    }

    // --- start screen pins -----------------------------------------------
    property var pinnedApps: []
    //! Alias kept for the Start screen editing code, which historically used
    //! the name `pinnedTiles` for the same ordered list of pinned entries.
    readonly property var pinnedTiles: pinnedApps
    //! Tiles (built-in, pinned or widgets) removed from Start by the user.
    property var hiddenTiles: []
    //! Explicit display order for Start tiles. Empty means natural order.
    property var tileOrder: []
    //! Built-in tiles that always exist unless the user removes them.
    readonly property var builtinTileIds: ["phone", "settings", "browser",
        "store", "waydroid", "files", "mail", "weather", "photos", "camera",
        "clock", "calculator", "maps", "terminal"]

    // --- start screen tile sizes -----------------------------------------
    // Every Start tile (built-in and pinned) may have its own grid size.
    // The map stores objects like { "cols": 2, "rows": 1 } keyed by app id.
    property var tileSizes: ({})

    readonly property var defaultTileSizes: ({
        "phone": { "cols": 2, "rows": 1 },
        "settings": { "cols": 2, "rows": 1 },
        "browser": { "cols": 4, "rows": 1 },
        "store": { "cols": 4, "rows": 1 },
        "waydroid": { "cols": 2, "rows": 1 },
        "files": { "cols": 2, "rows": 1 },
        "mail": { "cols": 2, "rows": 1 },
        "weather": { "cols": 2, "rows": 1 },
        "photos": { "cols": 2, "rows": 1 },
        "camera": { "cols": 2, "rows": 1 },
        "clock": { "cols": 2, "rows": 1 },
        "calculator": { "cols": 2, "rows": 1 },
        "maps": { "cols": 4, "rows": 1 }
    })

    //! Snap a requested size to the grid and to the allowed size set.
    function snappedTileSize(cols, rows) {
        var c = Math.round(Number(cols))
        var r = Math.round(Number(rows))
        if (!isFinite(c) || c < 1)
            c = 1
        if (!isFinite(r) || r < 1)
            r = 1
        c = Math.min(4, c)
        r = Math.min(4, r)
        if (!allowCustomTileSizes) {
            const allowed = [[1, 1], [2, 2], [4, 2]]
            let best = allowed[0]
            let bestDistance = Number.MAX_VALUE
            for (let i = 0; i < allowed.length; ++i) {
                const dc = c - allowed[i][0]
                const dr = r - allowed[i][1]
                const distance = dc * dc + dr * dr
                if (distance < bestDistance) {
                    bestDistance = distance
                    best = allowed[i]
                }
            }
            c = best[0]
            r = best[1]
        }
        return { "cols": c, "rows": r }
    }

    function tileSizeFor(appId) {
        var id = String(appId)
        var stored = tileSizes[id]
        if (stored !== undefined && stored !== null
                && typeof stored.cols === "number"
                && typeof stored.rows === "number")
            return { "cols": stored.cols, "rows": stored.rows }
        for (let i = 0; i < pinnedApps.length; ++i) {
            const pin = pinnedApps[i]
            if (String(pin.id) === id && typeof pin.cols === "number"
                    && typeof pin.rows === "number")
                return { "cols": pin.cols, "rows": pin.rows }
        }
        var fallback = defaultTileSizes[id]
        if (fallback !== undefined)
            return fallback
        return { "cols": 2, "rows": 1 }
    }

    function tileCols(appId) {
        return tileSizeFor(appId).cols
    }

    function tileRows(appId) {
        return tileSizeFor(appId).rows
    }

    function setTileSize(appId, cols, rows) {
        var id = String(appId)
        var size = snappedTileSize(cols, rows)
        const next = {}
        for (const key in tileSizes)
            next[key] = tileSizes[key]
        next[id] = size
        tileSizes = next

        // Keep the pinned record in sync so a re-pinned tile keeps its size.
        const pins = []
        let pinsChanged = false
        for (let i = 0; i < pinnedApps.length; ++i) {
            const pin = pinnedApps[i]
            if (String(pin.id) === id) {
                const copy = {}
                for (const field in pin)
                    copy[field] = pin[field]
                copy.cols = size.cols
                copy.rows = size.rows
                pins.push(copy)
                pinsChanged = true
            } else {
                pins.push(pin)
            }
        }
        if (pinsChanged)
            pinnedApps = pins
    }

    function isPinned(appId) {
        const id = String(appId);
        for (let i = 0; i < pinnedApps.length; ++i) {
            if (String(pinnedApps[i].id) === id)
                return true;
        }
        return false;
    }

    //! Public spelling used by AppListPage / StartScreen. Always compares the
    //! exact string form, so numeric and string ids can never create clones.
    function isAppPinned(appId) {
        return isPinned(String(appId))
    }

    function isTileHidden(appId) {
        const id = String(appId)
        for (let i = 0; i < hiddenTiles.length; ++i) {
            if (String(hiddenTiles[i]) === id)
                return true
        }
        return false
    }

    function isBuiltinTile(appId) {
        const id = String(appId)
        for (let i = 0; i < builtinTileIds.length; ++i) {
            if (String(builtinTileIds[i]) === id)
                return true
        }
        return false
    }

    //! True when the app already occupies a real tile on Start, either as a
    //! built-in tile or as a user pin, and has not been removed.
    function isStartTile(appId) {
        const id = String(appId)
        if (isTileHidden(id))
            return false
        return isBuiltinTile(id) || isPinned(id)
    }

    function removeTile(appId) {
        const id = String(appId)
        unpinApp(id)
        if (!isTileHidden(id)) {
            const next = hiddenTiles.slice()
            next.push(id)
            hiddenTiles = next
        }
    }

    function restoreTile(appId) {
        const id = String(appId)
        const next = []
        for (let i = 0; i < hiddenTiles.length; ++i) {
            if (String(hiddenTiles[i]) !== id)
                next.push(hiddenTiles[i])
        }
        if (next.length !== hiddenTiles.length)
            hiddenTiles = next
    }

    //! Default Start order: built-in tiles (in their classic order) followed
    //! by user-pinned applications. Hidden tiles are excluded.
    function currentTileIds() {
        const ids = []
        const seen = ({})
        const source = tileOrder.length > 0 ? tileOrder : []
        const natural = builtinTileIds.concat(pinnedApps.map(function(pin) {
            return String(pin.id)
        }))
        for (let i = 0; i < source.length; ++i) {
            const id = String(source[i])
            if (seen[id] || isTileHidden(id))
                continue
            seen[id] = true
            ids.push(id)
        }
        for (let j = 0; j < natural.length; ++j) {
            const id = String(natural[j])
            if (seen[id] || isTileHidden(id))
                continue
            seen[id] = true
            ids.push(id)
        }
        return ids
    }

    function setTileOrder(ids) {
        if (!Array.isArray(ids))
            return
        const next = []
        for (let i = 0; i < ids.length; ++i)
            next.push(String(ids[i]))
        tileOrder = next
    }

    //! Reorder pinnedApps to match an explicit id order, keeping any pinned
    //! entries whose ids are absent from the list at the end.
    function reorderPinned(ids) {
        if (!Array.isArray(ids))
            return
        const ordered = []
        const used = ({})
        for (let i = 0; i < ids.length; ++i) {
            const id = String(ids[i])
            for (let p = 0; p < pinnedApps.length; ++p) {
                if (String(pinnedApps[p].id) === id && !used[id]) {
                    ordered.push(pinnedApps[p])
                    used[id] = true
                    break
                }
            }
        }
        for (let p = 0; p < pinnedApps.length; ++p) {
            const id = String(pinnedApps[p].id)
            if (!used[id]) {
                ordered.push(pinnedApps[p])
                used[id] = true
            }
        }
        pinnedApps = ordered
    }

    //! Move a tile one slot up (delta < 0) or down (delta > 0) in the grid
    //! order and persist that order for both built-in and pinned tiles.
    function moveTile(appId, delta) {
        const id = String(appId)
        const ids = currentTileIds()
        const index = ids.indexOf(id)
        if (index < 0)
            return false
        const target = index + Number(delta)
        if (target < 0 || target >= ids.length)
            return false
        const tmp = ids[index]
        ids[index] = ids[target]
        ids[target] = tmp
        setTileOrder(ids)
        reorderPinned(ids)
        return true
    }

    function pinApp(entry) {
        if (entry === null || entry === undefined)
            return false;
        const id = String(entry.id !== undefined ? entry.id : entry);
        // A built-in tile always represents itself on Start; adding a second
        // pinned record for it is exactly the clone bug we must avoid.
        if (isBuiltinTile(id)) {
            if (isTileHidden(id))
                restoreTile(id);
            return false;
        }
        if (isPinned(id))
            return false;
        if (isTileHidden(id))
            restoreTile(id);
        const record = {
            "id": id,
            "name": entry.name !== undefined ? entry.name : appName(id),
            "icon": entry.icon !== undefined ? entry.icon : "",
            "exec": entry.exec !== undefined ? entry.exec : "",
            "kind": entry.kind !== undefined ? entry.kind
                    : (entry.exec ? "desktop" : "builtin"),
            "cols": entry.cols !== undefined ? entry.cols : 2,
            "rows": entry.rows !== undefined ? entry.rows : 1
        };
        const next = pinnedApps.slice();
        next.push(record);
        pinnedApps = next;
        return true;
    }

    function unpinApp(appId) {
        const id = String(appId);
        const next = [];
        for (let i = 0; i < pinnedApps.length; ++i) {
            if (String(pinnedApps[i].id) !== id)
                next.push(pinnedApps[i]);
        }
        pinnedApps = next;
    }

    function togglePin(entry) {
        const id = String(entry.id !== undefined ? entry.id : entry);
        if (isPinned(id)) {
            unpinApp(id);
            return false;
        }
        return pinApp(entry);
    }

    // --- multitasking -----------------------------------------------------
    // Applications that stay alive in the background after the user taps
    // the Start key. Entries are plain objects so the task manager can
    // render a preview without reaching into the shell component directly.
    property var runningApps: []

    function runningAppIndex(appId) {
        const id = String(appId);
        for (let i = 0; i < runningApps.length; ++i) {
            if (String(runningApps[i].id) === id)
                return i;
        }
        return -1;
    }

    function registerRunningApp(entry) {
        if (entry === null || entry === undefined)
            return;
        const id = String(entry.id !== undefined ? entry.id : "");
        if (id.length === 0)
            return;
        const record = {
            "id": id,
            "name": entry.name !== undefined ? String(entry.name) : appName(id),
            "icon": entry.icon !== undefined ? String(entry.icon) : "",
            "command": entry.command !== undefined ? String(entry.command) : ""
        };
        const next = runningApps.slice();
        const index = runningAppIndex(id);
        if (index >= 0)
            next[index] = record;
        else
            next.push(record);
        runningApps = next;
    }

    function removeRunningApp(appId) {
        const id = String(appId);
        const next = [];
        for (let i = 0; i < runningApps.length; ++i) {
            if (String(runningApps[i].id) !== id)
                next.push(runningApps[i]);
        }
        runningApps = next;
    }

    function clearRunningApps() {
        runningApps = [];
    }

    // --- user -------------------------------------------------------------
    property string username: ""
    property string password: ""

    // --- wi-fi ------------------------------------------------------------
    property string wifiSsid: ""
    property bool wifiConnected: false
    property bool wifiSkipped: false

    readonly property var languages: [
        { "name": "English",  "code": "en" },
        { "name": "Русский", "code": "ru" },
        { "name": "Deutsch",  "code": "de" },
        { "name": "Français", "code": "fr" },
        { "name": "Español",  "code": "es" },
        { "name": "中文",     "code": "zh" }
    ]

    // The full Windows Phone 8.1 accent palette, in the same order as the
    // OOBE theme picker (4 columns x 5 rows).
    readonly property var accentPalette: [
        { "nameKey": "accentLime",    "color": "#A4C400" },
        { "nameKey": "accentGreen",   "color": "#60A917" },
        { "nameKey": "accentEmerald", "color": "#008A00" },
        { "nameKey": "accentTeal",    "color": "#00ABA9" },
        { "nameKey": "accentCyan",    "color": "#1BA1E2" },
        { "nameKey": "accentCobalt",  "color": "#0050EF" },
        { "nameKey": "accentIndigo",  "color": "#6A00FF" },
        { "nameKey": "accentViolet",  "color": "#AA00FF" },
        { "nameKey": "accentPink",    "color": "#F472D0" },
        { "nameKey": "accentMagenta", "color": "#D80073" },
        { "nameKey": "accentCrimson", "color": "#A20025" },
        { "nameKey": "accentRed",     "color": "#E51400" },
        { "nameKey": "accentOrange",  "color": "#FA6800" },
        { "nameKey": "accentAmber",   "color": "#F0A30A" },
        { "nameKey": "accentYellow",  "color": "#E3C800" },
        { "nameKey": "accentBrown",   "color": "#825A2B" },
        { "nameKey": "accentOlive",   "color": "#6D8764" },
        { "nameKey": "accentSteel",   "color": "#647687" },
        { "nameKey": "accentMauve",   "color": "#76608A" },
        { "nameKey": "accentTaupe",   "color": "#87794E" }
    ]

    // Built-in abstract wallpapers. Wallpaper.qml paints these from QML
    // gradients and geometry, so no external image files are required.
    readonly property var wallpaperPresets: [
        { "nameKey": "wallpaperAurora", "c1": "#04121F", "c2": "#0B3C5D", "c3": "#0FA3B1", "glow": "#39D5C8" },
        { "nameKey": "wallpaperDusk",   "c1": "#1A0B2E", "c2": "#5B1E5C", "c3": "#B33951", "glow": "#F26B8A" },
        { "nameKey": "wallpaperTide",   "c1": "#021B2B", "c2": "#045C7A", "c3": "#12A5A5", "glow": "#5FE0D0" },
        { "nameKey": "wallpaperPrism",  "c1": "#101010", "c2": "#2A2A3A", "c3": "#4F5B93", "glow": "#8E7CC3" },
        { "nameKey": "wallpaperEmber",  "c1": "#200800", "c2": "#6E1B05", "c3": "#C1440E", "glow": "#FF9E3D" },
        { "nameKey": "wallpaperMono",   "c1": "#000000", "c2": "#2A2A2A", "c3": "#555555", "glow": "#9A9A9A" }
    ]

    readonly property var lockTimeoutOptions: [
        { "seconds": 60,  "nameKey": "settingsLockTimeout1m" },
        { "seconds": 300, "nameKey": "settingsLockTimeout5m" },
        { "seconds": 600, "nameKey": "settingsLockTimeout10m" },
        { "seconds": 0,   "nameKey": "settingsLockTimeoutNever" }
    ]

    readonly property var securityOptions: [
        { "id": "none",     "nameKey": "settingsSecurityNone" },
        { "id": "pin",      "nameKey": "settingsSecurityPin" },
        { "id": "pattern",  "nameKey": "settingsSecurityPattern" },
        { "id": "password", "nameKey": "settingsSecurityPassword" }
    ]

    readonly property var keyboardLayoutOptions: [
        { "code": "ru", "nameKey": "keyboardLayoutRussian" },
        { "code": "en", "nameKey": "keyboardLayoutEnglish" },
        { "code": "de", "nameKey": "keyboardLayoutGerman" },
        { "code": "fr", "nameKey": "keyboardLayoutFrench" },
        { "code": "es", "nameKey": "keyboardLayoutSpanish" },
        { "code": "zh", "nameKey": "keyboardLayoutChinese" }
    ]

    function accentName(index) {
        var palette = accentPalette
        if (index >= 0 && index < palette.length)
            return tr(palette[index].nameKey)
        return ""
    }

    function wallpaperName(index) {
        var presets = wallpaperPresets
        if (index >= 0 && index < presets.length)
            return tr(presets[index].nameKey)
        return ""
    }

    function lockTimeoutLabel() {
        var options = lockTimeoutOptions
        for (let i = 0; i < options.length; ++i) {
            if (options[i].seconds === lockTimeout)
                return tr(options[i].nameKey)
        }
        return tr("settingsLockTimeoutNever")
    }

    function selectLanguage(name, code) {
        languageName = name
        languageCode = code
    }

    function keyboardLayoutEnabled(code) {
        for (let i = 0; i < keyboardLayouts.length; ++i) {
            if (keyboardLayouts[i] === code)
                return true
        }
        return false
    }

    //! Turn a layout on/off while keeping at least one active layout.
    function toggleKeyboardLayout(code) {
        const next = keyboardLayouts.slice()
        const index = next.indexOf(code)
        if (index >= 0) {
            if (next.length <= 1)
                return
            next.splice(index, 1)
        } else {
            next.push(code)
        }
        keyboardLayouts = next
    }

    function keyboardLayoutName(code) {
        for (let i = 0; i < keyboardLayoutOptions.length; ++i) {
            if (keyboardLayoutOptions[i].code === code)
                return tr(keyboardLayoutOptions[i].nameKey)
        }
        return String(code).toUpperCase()
    }

    function formFactorLabel(id) {
        const code = String(id)
        for (let i = 0; i < formFactorOptions.length; ++i) {
            if (formFactorOptions[i].id === code)
                return languageCode === "ru" ? formFactorOptions[i].ru
                                             : formFactorOptions[i].en
        }
        return code
    }

    //! Resolves the effective form factor from size and manual override.
    function resolvedFormFactor(width, height, requested) {
        const choice = String(requested || "auto")
        if (choice === "phone" || choice === "tablet"
                || choice === "fold" || choice === "flip")
            return choice

        const w = Number(width || 0)
        const h = Number(height || 0)
        const compact = Math.min(w, h) < 500
        if (compact && h < 460)
            return "flip"
        if (w >= 900)
            return "tablet"
        if (w >= 600)
            return "fold"
        return "phone"
    }

    function selectAccent(index) {
        var entry = accentPalette[index]
        if (entry === undefined)
            return
        accentIndex = index
        accentColor = entry.color
    }

    function selectStartWallpaper(index) {
        startWallpaperPreset = index
        startWallpaperPath = ""
    }

    function selectLockScreenWallpaper(index) {
        lockScreenWallpaperPreset = index
        lockScreenWallpaperPath = ""
    }

    function connectWifi(ssid) {
        wifiSsid = ssid
        wifiConnected = true
        wifiSkipped = false
    }

    function skipWifi() {
        wifiSsid = ""
        wifiConnected = false
        wifiSkipped = true
    }

    // --- persistence ------------------------------------------------------
    function loadState() {
        if (stateLoaded)
            return
        restoringState = true
        if (hasSystemLauncher()) {
            var raw = systemLauncher.loadState()
            var data = null
            try {
                data = JSON.parse(raw)
            } catch (error) {
                data = null
            }
            if (data !== null && typeof data === "object") {
                oobeCompleted = data.oobeCompleted === true
                if (typeof data.languageName === "string")
                    languageName = data.languageName
                if (typeof data.languageCode === "string")
                    languageCode = data.languageCode
                if (typeof data.accentIndex === "number")
                    accentIndex = data.accentIndex
                if (typeof data.accentColor === "string")
                    accentColor = data.accentColor
                if (typeof data.username === "string")
                    username = data.username
                if (typeof data.wifiSsid === "string")
                    wifiSsid = data.wifiSsid
                if (typeof data.wifiConnected === "boolean")
                    wifiConnected = data.wifiConnected
                if (typeof data.wifiSkipped === "boolean")
                    wifiSkipped = data.wifiSkipped
                if (typeof data.startBackgroundEnabled === "boolean")
                    startBackgroundEnabled = data.startBackgroundEnabled
                if (typeof data.lowSpecMode === "boolean")
                    lowSpecMode = data.lowSpecMode
                if (typeof data.tileOpacity === "number")
                    tileOpacity = data.tileOpacity
                if (typeof data.startWallpaperPreset === "number")
                    startWallpaperPreset = data.startWallpaperPreset
                if (typeof data.startWallpaperPath === "string")
                    startWallpaperPath = data.startWallpaperPath
                if (typeof data.lockScreenWallpaperPreset === "number")
                    lockScreenWallpaperPreset = data.lockScreenWallpaperPreset
                if (typeof data.lockScreenWallpaperPath === "string")
                    lockScreenWallpaperPath = data.lockScreenWallpaperPath
                if (typeof data.lockTimeout === "number")
                    lockTimeout = data.lockTimeout
                if (typeof data.orientationAngle === "number")
                    orientationAngle = normalizeOrientation(data.orientationAngle)
                if (typeof data.lockSecurity === "string")
                    lockSecurity = data.lockSecurity
                if (typeof data.lockPin === "string")
                    lockPin = data.lockPin
                if (typeof data.lockPassword === "string")
                    lockPassword = data.lockPassword
                if (Array.isArray(data.lockPattern))
                    lockPattern = data.lockPattern
                if (typeof data.allowCustomTileSizes === "boolean")
                    allowCustomTileSizes = data.allowCustomTileSizes
                if (data.tileSizes !== null && typeof data.tileSizes === "object")
                    tileSizes = data.tileSizes
                if (Array.isArray(data.keyboardLayouts) && data.keyboardLayouts.length > 0)
                    keyboardLayouts = data.keyboardLayouts
                if (typeof data.weatherCity === "string")
                    weatherCity = data.weatherCity
                if (typeof data.weatherRegion === "string")
                    weatherRegion = data.weatherRegion
                if (typeof data.weatherLatitude === "number")
                    weatherLatitude = data.weatherLatitude
                if (typeof data.weatherLongitude === "number")
                    weatherLongitude = data.weatherLongitude
                if (typeof data.formFactor === "string")
                    formFactor = data.formFactor
                if (Array.isArray(data.pinnedApps))
                    pinnedApps = data.pinnedApps
                if (Array.isArray(data.hiddenTiles))
                    hiddenTiles = data.hiddenTiles
                if (Array.isArray(data.tileOrder))
                    tileOrder = data.tileOrder
                if (Array.isArray(data.clockAlarms))
                    clockAlarms = data.clockAlarms
            }
        }
        restoringState = false
        stateLoaded = true
    }

    function saveState() {
        if (!stateLoaded || restoringState || !hasSystemLauncher())
            return
        var payload = {
            "oobeCompleted": oobeCompleted,
            "languageName": languageName,
            "languageCode": languageCode,
            "accentIndex": accentIndex,
            "accentColor": String(accentColor),
            "username": username,
            "wifiSsid": wifiSsid,
            "wifiConnected": wifiConnected,
            "wifiSkipped": wifiSkipped,
            "startBackgroundEnabled": startBackgroundEnabled,
            "tileOpacity": tileOpacity,
            "startWallpaperPreset": startWallpaperPreset,
            "startWallpaperPath": startWallpaperPath,
            "allowCustomTileSizes": allowCustomTileSizes,
            "lowSpecMode": lowSpecMode,
            "tileSizes": tileSizes,
            "lockScreenWallpaperPreset": lockScreenWallpaperPreset,
            "lockScreenWallpaperPath": lockScreenWallpaperPath,
            "lockTimeout": lockTimeout,
            "orientationAngle": orientationAngle,
            "lockSecurity": lockSecurity,
            "lockPin": lockPin,
            "lockPassword": lockPassword,
            "lockPattern": lockPattern,
            "keyboardLayouts": keyboardLayouts,
            "weatherCity": weatherCity,
            "weatherRegion": weatherRegion,
            "weatherLatitude": weatherLatitude,
            "weatherLongitude": weatherLongitude,
            "formFactor": formFactor,
            "pinnedApps": pinnedApps,
            "hiddenTiles": hiddenTiles,
            "tileOrder": tileOrder,
            "clockAlarms": clockAlarms
        }
        systemLauncher.saveState(JSON.stringify(payload))
    }

    //! Mark the out-of-box experience as finished and persist the profile.
    function completeOobe() {
        oobeCompleted = true
        stateLoaded = true
        restoringState = false
        saveState()
    }

    Component.onCompleted: {
        loadState()
        refreshMusicLibrary()
    }

    onOobeCompletedChanged: saveState()
    onAccentIndexChanged: saveState()
    onLanguageCodeChanged: saveState()
    onStartBackgroundEnabledChanged: saveState()
    onTileOpacityChanged: saveState()
    onStartWallpaperPresetChanged: saveState()
    onStartWallpaperPathChanged: saveState()
    onAllowCustomTileSizesChanged: saveState()
    onTileSizesChanged: saveState()
    onLockScreenWallpaperPresetChanged: saveState()
    onLockScreenWallpaperPathChanged: saveState()
    onLockTimeoutChanged: saveState()
    onOrientationAngleChanged: saveState()
    onLockSecurityChanged: saveState()
    onLockPinChanged: saveState()
    onLockPasswordChanged: saveState()
    onLockPatternChanged: saveState()
    onKeyboardLayoutsChanged: saveState()
    onFormFactorChanged: saveState()
    onPinnedAppsChanged: saveState()
    onHiddenTilesChanged: saveState()
    onTileOrderChanged: saveState()
    onClockAlarmsChanged: saveState()

    function reset() {
        restoringState = true
        oobeCompleted = false
        formFactor = "auto"
        accentIndex = 0
        accentColor = "#0078D7"
        languageName = "English"
        languageCode = "en"
        username = ""
        password = ""
        wifiSsid = ""
        wifiConnected = false
        wifiSkipped = false
        wifiEnabled = true
        bluetoothEnabled = false
        airplaneMode = false
        rotationLocked = false
        orientationAngle = 0
        notificationsOnLockScreen = true
        showQuickWifi = true
        showQuickBluetooth = true
        showQuickAirplane = true
        showQuickRotation = true
        startBackgroundEnabled = false
        tileOpacity = 0.85
        startWallpaperPreset = 0
        startWallpaperPath = ""
        allowCustomTileSizes = true
        lowSpecMode = false
        tileSizes = ({})
        lockScreenWallpaperPreset = 0
        lockScreenWallpaperPath = ""
        lockTimeout = 60
        lockSecurity = "none"
        lockPin = "1234"
        lockPassword = ""
        lockPattern = [0, 1, 2, 4, 6, 7, 8]
        keyboardLayouts = ["ru", "en"]
        weatherCity = ""
        weatherRegion = ""
        weatherLatitude = 0
        weatherLongitude = 0
        weatherTemperature = 0
        weatherCode = -1
        weatherCondition = ""
        weatherUpdatedAt = 0
        weatherDataValid = false
        clockAlarms = [
            { "hour": 7, "minute": 30, "enabled": true },
            { "hour": 9, "minute": 0, "enabled": false }
        ]
        pinnedApps = []
        hiddenTiles = []
        tileOrder = []
        runningApps = []
        restoringState = false
        stateLoaded = true
        saveState()
    }
}
