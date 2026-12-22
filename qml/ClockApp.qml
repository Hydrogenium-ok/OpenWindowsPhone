pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

/*!
  Windows Phone 8.1 style Alarms & Clock, built on MetroPivotPage.

  The four classic pivot tabs are alarm, world clock, timer and stopwatch.
  All running state (timers, stopwatch, alarms) lives on this root object, so
  the five page copies used by the cyclic pivot share one source of truth.
*/
MetroPivotPage {
    id: clockApp
    clip: true

    appTitle: App.tr("appClock", App.languageCode).toUpperCase()
    tabs: [
        App.tr("clockTabAlarm", App.languageCode),
        App.tr("clockTabWorld", App.languageCode),
        App.tr("clockTabTimer", App.languageCode),
        App.tr("clockTabStopwatch", App.languageCode)
    ]
    pages: [alarmPage, worldPage, timerPage, stopwatchPage]

    readonly property bool wideMode: width >= 720
    readonly property real leftPaneWidth: wideMode ? Math.round(width * 0.45) : width

    // Shared clock tick: every binding that reads `currentEpoch` refreshes.
    property double currentEpoch: Date.now()

    // ------------------------------------------------------------------ timer
    property int timerHours: 0
    property int timerMinutes: 5
    property int timerSeconds: 0
    property double timerRemaining: 5 * 60 * 1000
    property bool timerRunning: false
    property bool timerFinished: false
    property double timerLastTick: 0

    // -------------------------------------------------------------- stopwatch
    property bool stopwatchRunning: false
    property double stopwatchElapsed: 0
    property double stopwatchBase: 0
    property double stopwatchStartedAt: 0
    property var stopwatchLaps: []

    readonly property var worldCities: [
        { "nameKey": "clockCityMoscow",  "offset": 3 },
        { "nameKey": "clockCityLondon",  "offset": 0 },
        { "nameKey": "clockCityNewYork", "offset": -5 },
        { "nameKey": "clockCityTokyo",   "offset": 9 },
        { "nameKey": "clockCityBeijing", "offset": 8 }
    ]

    // ---------------------------------------------------------------- helpers
    function pad2(value) {
        return value < 10 ? "0" + value : String(value)
    }

    function formatAlarm(hour, minute) {
        return clockApp.pad2(hour) + ":" + clockApp.pad2(minute)
    }

    function cityDate(offset) {
        const now = new Date(clockApp.currentEpoch)
        const localOffset = -now.getTimezoneOffset() / 60
        return new Date(now.getTime() + (offset - localOffset) * 3600000)
    }

    function cityTime(offset) {
        const date = clockApp.cityDate(offset)
        return clockApp.pad2(date.getHours()) + ":"
                + clockApp.pad2(date.getMinutes()) + ":"
                + clockApp.pad2(date.getSeconds())
    }

    function cityOffsetLabel(offset) {
        const localOffset = -new Date(clockApp.currentEpoch).getTimezoneOffset() / 60
        const difference = offset - localOffset
        if (Math.abs(difference) < 0.01)
            return App.tr("clockSameTime", App.languageCode)
        const sign = difference > 0 ? "+" : "−"
        return sign + Math.abs(difference) + " "
                + App.tr("clockHours", App.languageCode)
    }

    function formatDuration(milliseconds) {
        const total = Math.max(0, Math.floor(milliseconds / 1000))
        const hours = Math.floor(total / 3600)
        const minutes = Math.floor((total % 3600) / 60)
        const seconds = total % 60
        if (hours > 0)
            return clockApp.pad2(hours) + ":" + clockApp.pad2(minutes)
                    + ":" + clockApp.pad2(seconds)
        return clockApp.pad2(minutes) + ":" + clockApp.pad2(seconds)
    }

    function formatStopwatch(milliseconds) {
        const value = Math.max(0, Math.floor(milliseconds))
        const minutes = Math.floor(value / 60000)
        const seconds = Math.floor((value % 60000) / 1000)
        const centiseconds = Math.floor((value % 1000) / 10)
        return clockApp.pad2(minutes) + ":" + clockApp.pad2(seconds)
                + "." + clockApp.pad2(centiseconds)
    }

    // ----------------------------------------------------------------- alarms
    property bool alarmEditorOpen: false
    property int newAlarmHour: 7
    property int newAlarmMinute: 0
    property string newAlarmLabel: ""

    function addAlarm() {
        const next = App.clockAlarms.slice()
        next.push({
            "hour": clockApp.newAlarmHour,
            "minute": clockApp.newAlarmMinute,
            "enabled": true,
            "label": clockApp.newAlarmLabel.trim()
        })
        App.clockAlarms = next
        clockApp.alarmEditorOpen = false
    }

    function openAlarmEditor() {
        const now = new Date()
        clockApp.newAlarmHour = (now.getHours() + 1) % 24
        clockApp.newAlarmMinute = 0
        clockApp.newAlarmLabel = ""
        clockApp.alarmEditorOpen = true
    }

    function cancelAlarmEditor() {
        clockApp.alarmEditorOpen = false
    }

    function setAlarmPart(part, value) {
        if (part === 0)
            clockApp.newAlarmHour = value
        else
            clockApp.newAlarmMinute = value
    }

    function alarmLabel(alarm) {
        if (alarm !== null && alarm !== undefined
                && alarm.label !== undefined && alarm.label !== null
                && String(alarm.label).length > 0)
            return String(alarm.label)
        return App.tr("clockAlarm", App.languageCode)
    }

    function setAlarmEnabled(index, enabled) {
        const next = App.clockAlarms.slice()
        if (index < 0 || index >= next.length)
            return
        const old = next[index]
        next[index] = {
            "hour": old.hour,
            "minute": old.minute,
            "enabled": enabled,
            "label": old.label !== undefined ? old.label : ""
        }
        App.clockAlarms = next
    }

    function removeAlarm(index) {
        const next = App.clockAlarms.slice()
        if (index < 0 || index >= next.length)
            return
        next.splice(index, 1)
        App.clockAlarms = next
    }

    // ---------------------------------------------------------------- timer
    function timerPresetMilliseconds() {
        return (clockApp.timerHours * 3600
                + clockApp.timerMinutes * 60
                + clockApp.timerSeconds) * 1000
    }

    function setTimerPart(part, value) {
        if (clockApp.timerRunning)
            return
        if (part === 0)
            clockApp.timerHours = value
        else if (part === 1)
            clockApp.timerMinutes = value
        else
            clockApp.timerSeconds = value
        clockApp.timerRemaining = clockApp.timerPresetMilliseconds()
        clockApp.timerFinished = false
    }

    function startTimer() {
        if (clockApp.timerRemaining <= 0)
            clockApp.timerRemaining = clockApp.timerPresetMilliseconds()
        if (clockApp.timerRemaining <= 0)
            return
        clockApp.timerFinished = false
        clockApp.timerLastTick = Date.now()
        clockApp.timerRunning = true
    }

    function pauseTimer() {
        clockApp.timerRunning = false
    }

    function resetTimer() {
        clockApp.timerRunning = false
        clockApp.timerFinished = false
        clockApp.timerRemaining = clockApp.timerPresetMilliseconds()
    }

    function tickTimer() {
        const now = Date.now()
        const delta = now - clockApp.timerLastTick
        clockApp.timerLastTick = now
        if (!clockApp.timerRunning)
            return
        clockApp.timerRemaining = Math.max(0, clockApp.timerRemaining - delta)
        if (clockApp.timerRemaining <= 0) {
            clockApp.timerRunning = false
            clockApp.timerFinished = true
            if (App.hasSystemLauncher())
                systemLauncher.pushNotification(
                    "clock", App.tr("appClock", App.languageCode),
                    App.tr("clockTimerDone", App.languageCode), "")
        }
    }

    // ------------------------------------------------------------ stopwatch
    function startStopwatch() {
        if (clockApp.stopwatchRunning)
            return
        clockApp.stopwatchStartedAt = Date.now()
        clockApp.stopwatchRunning = true
    }

    function stopStopwatch() {
        if (!clockApp.stopwatchRunning)
            return
        clockApp.stopwatchElapsed = clockApp.stopwatchBase
                + (Date.now() - clockApp.stopwatchStartedAt)
        clockApp.stopwatchBase = clockApp.stopwatchElapsed
        clockApp.stopwatchRunning = false
    }

    function resetStopwatch() {
        clockApp.stopwatchRunning = false
        clockApp.stopwatchElapsed = 0
        clockApp.stopwatchBase = 0
        clockApp.stopwatchStartedAt = 0
        clockApp.stopwatchLaps = []
    }

    function lapStopwatch() {
        if (clockApp.stopwatchElapsed <= 0)
            return
        const previous = clockApp.stopwatchLaps.length > 0
                ? clockApp.stopwatchLaps[clockApp.stopwatchLaps.length - 1].total
                : 0
        const next = clockApp.stopwatchLaps.slice()
        next.push({
            "total": clockApp.stopwatchElapsed,
            "split": clockApp.stopwatchElapsed - previous
        })
        clockApp.stopwatchLaps = next
    }

    function updateStopwatch() {
        if (!clockApp.stopwatchRunning)
            return
        clockApp.stopwatchElapsed = clockApp.stopwatchBase
                + (Date.now() - clockApp.stopwatchStartedAt)
    }

    // ------------------------------------------------------------------ timers
    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: clockApp.currentEpoch = Date.now()
    }

    Timer {
        interval: 100
        repeat: true
        running: clockApp.timerRunning
        onTriggered: clockApp.tickTimer()
    }

    Timer {
        interval: 30
        repeat: true
        running: clockApp.stopwatchRunning
        onTriggered: clockApp.updateStopwatch()
    }

    // ================================================================ alarm tab
    Component {
        id: alarmPage

        Item {
            anchors.fill: parent
            clip: true

            Item {
                id: alarmLeftPane
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: clockApp.wideMode ? Math.round(parent.width * 0.45) : 0
                visible: clockApp.wideMode
                clip: true

                Column {
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: clockApp.cityTime(-new Date(clockApp.currentEpoch)
                                                .getTimezoneOffset() / 60)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamilyLight
                        font.pixelSize: 76
                        font.weight: Font.Light
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDateTime(new Date(clockApp.currentEpoch),
                                                "dddd, d MMMM")
                        color: "#A6A6A6"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                    }
                }
            }

            Item {
                id: alarmRightPane
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: clockApp.wideMode ? alarmLeftPane.right : parent.left
                anchors.right: parent.right
                clip: true

                Item {
                    id: alarmHeader
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.topMargin: 16
                    height: 44
                    clip: true

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: App.tr("clockTabAlarm", App.languageCode).toUpperCase()
                        color: "#A6A6A6"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }

                    Rectangle {
                        id: addAlarmButton
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 44
                        height: 44
                        color: addAlarmArea.pressed ? App.accentColor : "#1A1A1A"

                        Text {
                            anchors.centerIn: parent
                            text: "+"
                            color: "#FFFFFF"
                            font.family: Theme.fontFamilyLight
                            font.pixelSize: 28
                        }

                        MouseArea {
                            id: addAlarmArea
                            anchors.fill: parent
                            onClicked: clockApp.openAlarmEditor()
                        }
                    }
                }

                ListView {
                    id: alarmList
                    anchors.top: alarmHeader.bottom
                    anchors.topMargin: 4
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 16
                    clip: true
                    model: App.clockAlarms
                    spacing: 2

                    delegate: Rectangle {
                        id: alarmRow
                        required property int index
                        required property var modelData

                        width: ListView.view.width
                        height: 78
                        color: alarmRow.index % 2 === 0 ? "#0A0A0A" : "#141414"

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: clockApp.formatAlarm(alarmRow.modelData.hour,
                                                       alarmRow.modelData.minute)
                            color: alarmRow.modelData.enabled ? "#FFFFFF" : "#666666"
                            font.family: Theme.fontFamilyLight
                            font.pixelSize: 42
                            font.weight: Font.Light
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 14
                            anchors.top: parent.top
                            anchors.topMargin: 8
                            text: clockApp.alarmLabel(alarmRow.modelData)
                            color: "#808080"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                        }

                        MetroIcon {
                            anchors.right: alarmSwitch.left
                            anchors.rightMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            name: "close"
                            color: removeArea.pressed ? App.accentColor : "#666666"
                            size: 18

                            MouseArea {
                                id: removeArea
                                anchors.fill: parent
                                anchors.margins: -10
                                onClicked: clockApp.removeAlarm(alarmRow.index)
                            }
                        }

                        Switch {
                            id: alarmSwitch
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            checked: alarmRow.modelData.enabled
                            onToggled: clockApp.setAlarmEnabled(alarmRow.index, checked)

                            indicator: Rectangle {
                                implicitWidth: 44
                                implicitHeight: 20
                                radius: 10
                                color: alarmSwitch.checked ? App.accentColor
                                                           : "transparent"
                                border.width: 2
                                border.color: alarmSwitch.checked ? App.accentColor
                                                                  : "#FFFFFF"

                                Rectangle {
                                    width: 14
                                    height: 14
                                    radius: 7
                                    y: 1
                                    x: alarmSwitch.checked ? 25 : 1
                                    color: "#FFFFFF"
                                    Behavior on x {
                                        NumberAnimation { duration: 120 }
                                    }
                                }
                            }

                            contentItem: Item {
                                implicitWidth: 0
                                implicitHeight: 0
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: App.tr("clockNoAlarms", App.languageCode)
                        color: "#666666"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        visible: alarmList.count === 0
                    }
                }
            }
        }
    }

    // =============================================================== world tab
    Component {
        id: worldPage

        Item {
            anchors.fill: parent
            clip: true

            Item {
                id: worldLeftPane
                anchors.left: parent.left
                anchors.top: parent.top
                width: clockApp.wideMode ? Math.round(parent.width * 0.45)
                                         : parent.width
                height: clockApp.wideMode ? parent.height : 120
                clip: true

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Text {
                        width: parent.width
                        clip: true
                        maximumLineCount: 1
                        elide: Text.ElideRight
                        text: clockApp.cityTime(-new Date(clockApp.currentEpoch)
                                                .getTimezoneOffset() / 60)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamilyLight
                        font.pixelSize: clockApp.wideMode ? 76 : 62
                        font.weight: Font.Light
                    }

                    Text {
                        width: parent.width
                        clip: true
                        maximumLineCount: 1
                        elide: Text.ElideRight
                        text: Qt.formatDateTime(new Date(clockApp.currentEpoch),
                                                "dddd, d MMMM")
                        color: "#A6A6A6"
                        font.family: Theme.fontFamily
                        font.pixelSize: clockApp.wideMode ? 15 : 13
                    }
                }
            }

            ListView {
                id: cityList
                anchors.top: clockApp.wideMode ? parent.top : worldLeftPane.bottom
                anchors.topMargin: 16
                anchors.left: clockApp.wideMode ? worldLeftPane.right : parent.left
                anchors.leftMargin: 20
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 16
                clip: true
                model: clockApp.worldCities
                spacing: 2

                delegate: Rectangle {
                    id: cityRow
                    required property int index
                    required property var modelData

                    width: cityList.width
                    height: 52
                    color: cityRow.index % 2 === 0 ? "#0A0A0A" : "#141414"

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: App.tr(cityRow.modelData.nameKey, App.languageCode)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: clockApp.cityTime(cityRow.modelData.offset)
                        color: App.accentColor
                        font.family: Theme.fontFamilyLight
                        font.pixelSize: 24
                        font.weight: Font.Light
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.top: parent.top
                        anchors.topMargin: 5
                        text: clockApp.cityOffsetLabel(cityRow.modelData.offset)
                        color: "#808080"
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                    }
                }
            }
        }
    }

    // =============================================================== timer tab
    Component {
        id: timerPage

        Item {
            anchors.fill: parent
            clip: true

            Item {
                id: timerDisplayPane
                anchors.left: parent.left
                anchors.top: parent.top
                width: clockApp.wideMode ? Math.round(parent.width * 0.45)
                                         : parent.width
                height: clockApp.wideMode ? parent.height : 150
                clip: true

                Text {
                    anchors.centerIn: parent
                    width: Math.max(0, parent.width - 32)
                    horizontalAlignment: Text.AlignHCenter
                    clip: true
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    text: clockApp.formatDuration(clockApp.timerRemaining)
                    color: clockApp.timerRunning ? App.accentColor : "#FFFFFF"
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: clockApp.wideMode ? 82 : 72
                    font.weight: Font.Light
                }
            }

            Item {
                id: timerControlsPane
                anchors.top: clockApp.wideMode ? parent.top : timerDisplayPane.bottom
                anchors.bottom: parent.bottom
                anchors.left: clockApp.wideMode ? timerDisplayPane.right : parent.left
                anchors.right: parent.right
                clip: true

                Column {
                    width: Math.max(0, parent.width - 36)
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Row {
                        id: timerSpinners
                        width: parent.width
                        spacing: 8

                        TimeSpinner {
                            width: (timerSpinners.width - 16) / 3
                            value: clockApp.timerHours
                            maximum: 23
                            caption: App.tr("clockHours", App.languageCode)
                            onChanged: function(value) { clockApp.setTimerPart(0, value) }
                        }

                        TimeSpinner {
                            width: (timerSpinners.width - 16) / 3
                            value: clockApp.timerMinutes
                            maximum: 59
                            caption: App.tr("clockMinutes", App.languageCode)
                            onChanged: function(value) { clockApp.setTimerPart(1, value) }
                        }

                        TimeSpinner {
                            width: (timerSpinners.width - 16) / 3
                            value: clockApp.timerSeconds
                            maximum: 59
                            caption: App.tr("clockSeconds", App.languageCode)
                            onChanged: function(value) { clockApp.setTimerPart(2, value) }
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 8

                        Rectangle {
                            width: (parent.width - 16) / 3
                            height: 44
                            color: startTimerArea.pressed ? App.accentColor
                                                          : Qt.rgba(App.accentColor.r,
                                                                    App.accentColor.g,
                                                                    App.accentColor.b,
                                                                    0.75)

                            Text {
                                anchors.centerIn: parent
                                text: App.tr("clockStart", App.languageCode)
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: startTimerArea
                                anchors.fill: parent
                                enabled: !clockApp.timerRunning
                                onClicked: clockApp.startTimer()
                            }
                        }

                        Rectangle {
                            width: (parent.width - 16) / 3
                            height: 44
                            color: pauseTimerArea.pressed ? "#33FFFFFF" : "#1A1A1A"
                            opacity: clockApp.timerRunning ? 1 : 0.5

                            Text {
                                anchors.centerIn: parent
                                text: App.tr("clockPause", App.languageCode)
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: pauseTimerArea
                                anchors.fill: parent
                                enabled: clockApp.timerRunning
                                onClicked: clockApp.pauseTimer()
                            }
                        }

                        Rectangle {
                            width: (parent.width - 16) / 3
                            height: 44
                            color: resetTimerArea.pressed ? "#33FFFFFF" : "#1A1A1A"

                            Text {
                                anchors.centerIn: parent
                                text: App.tr("clockReset", App.languageCode)
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: resetTimerArea
                                anchors.fill: parent
                                onClicked: clockApp.resetTimer()
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================== stopwatch tab
    Component {
        id: stopwatchPage

        Item {
            anchors.fill: parent
            clip: true

            Item {
                id: stopwatchDisplayPane
                anchors.left: parent.left
                anchors.top: parent.top
                width: clockApp.wideMode ? Math.round(parent.width * 0.45)
                                         : parent.width
                height: clockApp.wideMode ? parent.height : 130
                clip: true

                Text {
                    anchors.centerIn: parent
                    width: Math.max(0, parent.width - 32)
                    horizontalAlignment: Text.AlignHCenter
                    clip: true
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    text: clockApp.formatStopwatch(clockApp.stopwatchElapsed)
                    color: clockApp.stopwatchRunning ? App.accentColor : "#FFFFFF"
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: clockApp.wideMode ? 76 : 64
                    font.weight: Font.Light
                }
            }

            Item {
                id: stopwatchControlsPane
                anchors.top: clockApp.wideMode ? parent.top : stopwatchDisplayPane.bottom
                anchors.bottom: parent.bottom
                anchors.left: clockApp.wideMode ? stopwatchDisplayPane.right : parent.left
                anchors.right: parent.right
                clip: true

                Column {
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 16
                    anchors.topMargin: 16
                    anchors.bottomMargin: 16
                    spacing: 10

                    Row {
                        width: parent.width
                        spacing: 8

                        Rectangle {
                            width: (parent.width - 16) / 3
                            height: 44
                            color: clockApp.stopwatchRunning
                                   ? "#1A1A1A" : App.accentColor

                            Text {
                                anchors.centerIn: parent
                                text: clockApp.stopwatchRunning
                                      ? App.tr("clockPause", App.languageCode)
                                      : App.tr("clockStart", App.languageCode)
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: clockApp.stopwatchRunning
                                           ? clockApp.stopStopwatch()
                                           : clockApp.startStopwatch()
                            }
                        }

                        Rectangle {
                            width: (parent.width - 16) / 3
                            height: 44
                            color: lapArea.pressed ? "#33FFFFFF" : "#1A1A1A"

                            Text {
                                anchors.centerIn: parent
                                text: App.tr("clockLap", App.languageCode)
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: lapArea
                                anchors.fill: parent
                                onClicked: clockApp.lapStopwatch()
                            }
                        }

                        Rectangle {
                            width: (parent.width - 16) / 3
                            height: 44
                            color: stopwatchResetArea.pressed ? "#33FFFFFF" : "#1A1A1A"

                            Text {
                                anchors.centerIn: parent
                                text: App.tr("clockReset", App.languageCode)
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: stopwatchResetArea
                                anchors.fill: parent
                                onClicked: clockApp.resetStopwatch()
                            }
                        }
                    }

                    ListView {
                        id: stopwatchList
                        width: parent.width
                        height: Math.max(0, parent.height - 54)
                        clip: true
                        model: clockApp.stopwatchLaps
                        spacing: 1

                        delegate: Rectangle {
                            id: lapRow
                            required property int index
                            required property var modelData

                            width: stopwatchList.width
                            height: 36
                            color: lapRow.index % 2 === 0 ? "#0A0A0A" : "#141414"

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: "#" + (lapRow.index + 1)
                                color: "#808080"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: clockApp.formatStopwatch(lapRow.modelData.split)
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.verticalCenter: parent.verticalCenter
                                text: clockApp.formatStopwatch(lapRow.modelData.total)
                                color: App.accentColor
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                            }
                        }
                    }
                }
            }
        }
    }

    // ========================================================= new alarm editor
    Rectangle {
        id: alarmEditor
        anchors.fill: parent
        z: 100
        color: "#E6000000"
        opacity: clockApp.alarmEditorOpen ? 1.0 : 0.0
        visible: opacity > 0.01
        property real turnAngle: clockApp.alarmEditorOpen ? 0.0 : 50.0
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on turnAngle { NumberAnimation { duration: 260; easing.type: Easing.OutExpo } }
        transform: Rotation {
            origin.x: 0; origin.y: alarmEditor.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: alarmEditor.turnAngle
        }

        MouseArea {
            anchors.fill: parent
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 32, 420)
            height: editorColumn.height + 40
            color: "#1A1A1A"
            border.width: 2
            border.color: App.accentColor

            Column {
                id: editorColumn
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 20
                spacing: 14

                Text {
                    width: parent.width
                    text: App.tr("clockNewAlarm", App.languageCode).toUpperCase()
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.Bold
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: clockApp.formatAlarm(clockApp.newAlarmHour,
                                               clockApp.newAlarmMinute)
                    color: App.accentColor
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 54
                    font.weight: Font.Light
                }

                Row {
                    id: alarmSpinners
                    width: parent.width
                    spacing: 8

                    TimeSpinner {
                        width: (alarmSpinners.width - 8) / 2
                        value: clockApp.newAlarmHour
                        maximum: 23
                        caption: App.tr("clockHours", App.languageCode)
                        onChanged: function(value) { clockApp.setAlarmPart(0, value) }
                    }

                    TimeSpinner {
                        width: (alarmSpinners.width - 8) / 2
                        value: clockApp.newAlarmMinute
                        maximum: 59
                        caption: App.tr("clockMinutes", App.languageCode)
                        onChanged: function(value) { clockApp.setAlarmPart(1, value) }
                    }
                }

                TextField {
                    id: alarmLabelField
                    width: parent.width
                    text: clockApp.newAlarmLabel
                    placeholderText: App.tr("clockAlarmLabelPlaceholder",
                                            App.languageCode)
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 16
                    selectByMouse: true
                    leftPadding: 10
                    rightPadding: 10
                    onTextChanged: clockApp.newAlarmLabel = text

                    background: Rectangle {
                        color: "#0A0A0A"
                        border.width: 1
                        border.color: alarmLabelField.activeFocus ? App.accentColor
                                                                  : "#4DFFFFFF"
                    }
                }

                Row {
                    width: parent.width
                    spacing: 8

                    Rectangle {
                        width: (parent.width - 8) / 2
                        height: 44
                        color: cancelAlarmArea.pressed ? "#33FFFFFF" : "#0A0A0A"
                        border.width: 1
                        border.color: "#4DFFFFFF"

                        Text {
                            anchors.centerIn: parent
                            text: App.tr("cancel", App.languageCode)
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                        }

                        MouseArea {
                            id: cancelAlarmArea
                            anchors.fill: parent
                            onClicked: clockApp.cancelAlarmEditor()
                        }
                    }

                    Rectangle {
                        width: (parent.width - 8) / 2
                        height: 44
                        color: saveAlarmArea.pressed ? Qt.darker(App.accentColor, 1.25)
                                                      : App.accentColor

                        Text {
                            anchors.centerIn: parent
                            text: App.tr("save", App.languageCode)
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                        }

                        MouseArea {
                            id: saveAlarmArea
                            anchors.fill: parent
                            onClicked: clockApp.addAlarm()
                        }
                    }
                }
            }
        }
    }

    // ========================================================== timer finished
    Rectangle {
        anchors.fill: parent
        z: 100
        color: "#E6000000"
        visible: clockApp.timerFinished

        Column {
            anchors.centerIn: parent
            spacing: 18

            MetroIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "alarm"
                color: App.accentColor
                size: 54
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: App.tr("clockTimerDone", App.languageCode)
                color: "#FFFFFF"
                font.family: Theme.fontFamilyLight
                font.pixelSize: 28
                font.weight: Font.Light
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 160
                height: 44
                color: dismissTimerArea.pressed ? App.accentColor : "#1A1A1A"
                border.width: 1
                border.color: "#4DFFFFFF"

                Text {
                    anchors.centerIn: parent
                    text: App.tr("yes", App.languageCode)
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                }

                MouseArea {
                    id: dismissTimerArea
                    anchors.fill: parent
                    onClicked: clockApp.timerFinished = false
                }
            }
        }
    }

    // -------------------------------------------------------- inline spinner
    component TimeSpinner: Column {
        id: spinner

        property int value: 0
        property int maximum: 59
        property string caption: ""
        signal changed(int value)

        spacing: 3

        function bump(delta) {
            let next = spinner.value + delta
            if (next > spinner.maximum)
                next = 0
            if (next < 0)
                next = spinner.maximum
            spinner.changed(next)
        }

        Rectangle {
            width: parent.width
            height: 34
            color: upArea.pressed ? App.accentColor : "#1A1A1A"

            MetroIcon {
                anchors.centerIn: parent
                name: "up"
                color: "#FFFFFF"
                size: 12
            }

            MouseArea {
                id: upArea
                anchors.fill: parent
                onClicked: spinner.bump(1)
            }
        }

        Rectangle {
            width: parent.width
            height: 54
            color: "#0A0A0A"

            Text {
                anchors.centerIn: parent
                text: clockApp.pad2(spinner.value)
                color: "#FFFFFF"
                font.family: Theme.fontFamilyLight
                font.pixelSize: 30
                font.weight: Font.Light
            }
        }

        Rectangle {
            width: parent.width
            height: 34
            color: downArea.pressed ? App.accentColor : "#1A1A1A"

            MetroIcon {
                anchors.centerIn: parent
                name: "down"
                color: "#FFFFFF"
                size: 12
            }

            MouseArea {
                id: downArea
                anchors.fill: parent
                onClicked: spinner.bump(-1)
            }
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: spinner.caption
            color: "#808080"
            font.family: Theme.fontFamily
            font.pixelSize: 10
        }
    }
}
