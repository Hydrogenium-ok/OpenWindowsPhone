pragma ComponentBehavior: Bound
import QtQuick
import "components"

/*!
  Windows Phone 8.1 style lock screen with optional PIN, pattern or
  password protection.

  Swiping up reveals the lock screen content. When no unlock method is set
  the panel simply lifts away; otherwise a Metro input surface (digit pad,
  3 x 3 pattern pad or password field with the WP8.1 keyboard) appears.
*/
Item {
    id: root

    property bool active: false
    signal unlocked()

    property date now: new Date()
    property bool _unlocking: false
    property real _pressY: 0
    property real _lastY: 0
    property real _lastTime: 0
    property real _velocity: 0

    // Authentication surface state.
    property bool _auth: false
    property string _pin: ""
    property string _error: ""
    property real _shakeOffset: 0

    readonly property string security: App.lockSecurity

    visible: active
    opacity: active ? 1 : 0
    z: 1000

    Behavior on opacity { NumberAnimation { duration: 180 } }

    onActiveChanged: {
        if (active) {
            panelAnim.stop()
            panel.y = 0
            _unlocking = false
            _auth = false
            _pin = ""
            _error = ""
            patternPad.reset()
            passwordInput.text = ""
            now = new Date()
        } else {
            _auth = false
            _pin = ""
            _error = ""
            passwordInput.focus = false
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.active
        onTriggered: root.now = new Date()
    }

    // Black backdrop behind the lock surface.
    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    // Preset fallback for when no photo wallpaper is configured.
    Wallpaper {
        anchors.fill: parent
        visible: !wallpaperImage.visible
        preset: App.lockScreenWallpaperPreset
        source: App.lockScreenWallpaperPath
    }

    // One full-bleed lock wallpaper for the whole screen. PreserveAspectCrop
    // stretches it over the entire height and width, so no black strip can
    // appear at the bottom while the shutter or the PIN pad is visible.
    Image {
        id: wallpaperImage
        anchors.fill: parent
        source: App.lockScreenWallpaperPath
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        visible: source.toString().length > 0
    }

    // Smooth WP8 veil over the wallpaper: nearly clear while the lock is at
    // rest, smoothly darkening to 0.82 as the shutter is swiped up and the
    // PIN / pattern / password surface opens.
    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.15 + 0.67 * Math.max(0, Math.min(1,
                                                          -panel.y / Math.max(1, panel.height)))
    }

    Item {
        id: panel
        width: parent.width
        height: parent.height
        y: 0
        // The clock shutter sits above the auth surface while it lifts, so
        // the PIN pad is literally revealed from underneath it.
        z: 30

        Column {
            id: info
            anchors.left: parent.left
            anchors.leftMargin: 24
            anchors.right: parent.right
            anchors.rightMargin: 24
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 46
            spacing: 4

            Text {
                text: Qt.formatTime(root.now, "hh:mm")
                color: "#FFFFFF"
                font.family: Theme.fontFamilyLight
                font.pixelSize: 76
                font.weight: Font.Light
            }

            Text {
                text: Qt.locale(App.languageCode).toString(root.now,
                                                           "dddd, d MMMM")
                color: "#FFFFFF"
                opacity: 0.92
                font.family: Theme.fontFamily
                font.pixelSize: 18
            }

            Row {
                spacing: 20
                topPadding: 12

                Row {
                    spacing: 7
                    visible: App.notificationsOnLockScreen

                    Item {
                        width: 16
                        height: 18

                        Rectangle {
                            width: 12
                            height: 11
                            radius: 6
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 1
                            color: "#FFFFFF"
                        }

                        Rectangle {
                            width: 16
                            height: 2
                            anchors.bottom: parent.bottom
                            color: "#FFFFFF"
                        }
                    }

                    Text {
                        text: "3"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                    }
                }

                Row {
                    spacing: 6

                    Image {
                        source: "../assets/icons/battery.svg"
                        width: 24
                        height: 24
                        fillMode: Image.PreserveAspectFit
                        sourceSize.width: 32
                        sourceSize.height: 32
                    }

                    Text {
                        text: "87%"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                    }
                }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            text: App.tr("lockScreenSwipeUp", App.languageCode)
            color: "#B3FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 11
        }

        MouseArea {
            id: swipeArea
            anchors.fill: parent
            enabled: !root._auth
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            onPressed: function(mouse) {
                panelAnim.stop()
                root._unlocking = false
                root._pressY = mouse.y
                root._lastY = mouse.y
                root._lastTime = Date.now()
                root._velocity = 0
            }

            onPositionChanged: function(mouse) {
                if (!swipeArea.pressed)
                    return
                var delta = mouse.y - root._pressY
                panel.y = Math.max(-panel.height, Math.min(0, delta))

                var stamp = Date.now()
                var elapsed = stamp - root._lastTime
                if (elapsed > 0)
                    root._velocity = (mouse.y - root._lastY) / elapsed
                root._lastY = mouse.y
                root._lastTime = stamp
            }

            onReleased: root.finishDrag()
            onCanceled: root.finishDrag()
        }
    }

    // ------------------------------------------------------- authentication
    Item {
        id: authLayer
        anchors.fill: parent
        z: 20
        visible: root._auth
        opacity: visible ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: 180 } }

        // The unified root wallpaper and its smooth veil show through here,
        // exactly as on the WP8 lock screen; no separate blur or glass layer.
        Item {
            id: authContent
            anchors.fill: parent
            transform: Translate { x: root._shakeOffset }

            // Back to the clock/wallpaper without unlocking.
            Item {
                x: 14
                y: 14
                width: 52
                height: 52

                MetroIcon {
                    anchors.centerIn: parent
                    name: "back"
                    color: "#FFFFFF"
                    size: 38
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.cancelAuth()
                }
            }

            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 54
                spacing: 6

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(root.now, "hh:mm")
                    color: "#FFFFFF"
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 42
                    font.weight: Font.Light
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.security !== "pin"
                    text: root.security === "pattern"
                          ? App.tr("lockEnterPattern", App.languageCode)
                          : App.tr("lockEnterPassword", App.languageCode)
                    color: "#D9FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 16
                }
            }

            // ---------------------------------------------------------- PIN
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 34
                spacing: 16
                visible: root.security === "pin"

                // Canonical WP8 heading above the digit pad.
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: App.tr("lockEnterPin", App.languageCode)
                    color: "#FFFFFF"
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 24
                    font.weight: Font.Light
                }

                // Entered PIN, rendered as strict Metro squares.
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 12

                    Repeater {
                        model: Math.max(4, App.lockPin.length)

                        delegate: Rectangle {
                            required property int index

                            width: 12
                            height: 12
                            radius: 0
                            color: index < root._pin.length
                                   ? "#FFFFFF" : "transparent"
                            border.width: 1
                            border.color: index < root._pin.length
                                          ? "#FFFFFF" : "#88FFFFFF"
                        }
                    }
                }

                // Flat 3 x 4 Lumia keypad. No radius, borders, gradients or
                // glass: only solid Metro tiles with a 3px gutter.
                Grid {
                    id: pinGrid
                    anchors.horizontalCenter: parent.horizontalCenter
                    columns: 3
                    spacing: 3

                    Repeater {
                        model: root.pinKeys

                        delegate: Rectangle {
                            id: pinKey
                            required property var modelData

                            width: 72
                            height: 72
                            radius: 0
                            color: pinArea.pressed && pinArea.enabled
                                   ? Theme.accentColor : "#CC1A1A1A"

                            Text {
                                anchors.centerIn: parent
                                visible: pinKey.modelData.value !== "backspace"
                                         && pinKey.modelData.label !== ""
                                text: pinKey.modelData.label
                                color: "#FFFFFF"
                                font.family: Theme.fontFamilyLight
                                font.pixelSize: 28
                                font.weight: Font.Light
                            }

                            MetroIcon {
                                anchors.centerIn: parent
                                visible: pinKey.modelData.value === "backspace"
                                name: "backspace"
                                color: "#FFFFFF"
                                size: 22
                            }

                            MouseArea {
                                id: pinArea
                                anchors.fill: parent
                                enabled: pinKey.modelData.value.length > 0
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor

                                onClicked: {
                                    if (pinKey.modelData.value === "backspace")
                                        root.backspacePin()
                                    else
                                        root.appendPin(pinKey.modelData.value)
                                }
                            }
                        }
                    }
                }

                // Flat WP8 footer: emergency call at the left, cancel at the
                // right (cancel drops the clock shutter back down).
                Item {
                    width: pinGrid.width
                    height: 18

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "emergency call"
                        color: "#E6FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                        }
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: "cancel"
                        color: "#E6FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.cancelAuth()
                        }
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root._error
                    visible: text.length > 0
                    color: "#FF6B6B"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                }
            }

            // ------------------------------------------------------ pattern
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 26
                spacing: 16
                visible: root.security === "pattern"

                // Flat Metro pattern pad: square nodes, straight 3px lines,
                // no circles, glow or glass.
                Item {
                    id: patternPad
                    width: 260
                    height: 260
                    property color accentColor: Theme.accentColor
                    property var _points: []
                    property point _cursor: Qt.point(0, 0)
                    property bool _dragging: false
                    signal patternCompleted(var pattern)

                    function nodePos(index) {
                        return Qt.point(50 + (index % 3) * 80,
                                        50 + Math.floor(index / 3) * 80)
                    }

                    function reset() {
                        _points = []
                        _cursor = Qt.point(0, 0)
                        _dragging = false
                        patternCanvas.requestPaint()
                    }

                    function hitNode(x, y) {
                        for (let i = 0; i < 9; ++i) {
                            const p = nodePos(i)
                            if ((x - p.x) * (x - p.x) + (y - p.y) * (y - p.y)
                                    <= 32 * 32)
                                return i
                        }
                        return -1
                    }

                    function addNode(index) {
                        if (index < 0 || _points.indexOf(index) !== -1)
                            return
                        var next = _points.slice()
                        next.push(index)
                        _points = next
                        _cursor = nodePos(index)
                        patternCanvas.requestPaint()
                    }

                    Canvas {
                        id: patternCanvas
                        anchors.fill: parent

                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            var pts = patternPad._points
                            if (pts.length === 0)
                                return
                            ctx.strokeStyle = patternPad.accentColor
                            ctx.lineWidth = 3
                            ctx.lineCap = "butt"
                            ctx.lineJoin = "miter"
                            ctx.beginPath()
                            let p = patternPad.nodePos(pts[0])
                            ctx.moveTo(p.x, p.y)
                            for (let i = 1; i < pts.length; ++i) {
                                p = patternPad.nodePos(pts[i])
                                ctx.lineTo(p.x, p.y)
                            }
                            if (patternPad._dragging)
                                ctx.lineTo(patternPad._cursor.x,
                                           patternPad._cursor.y)
                            ctx.stroke()
                        }
                    }

                    Repeater {
                        model: 9

                        delegate: Rectangle {
                            required property int index
                            readonly property point center: patternPad.nodePos(index)

                            x: center.x - width / 2
                            y: center.y - height / 2
                            width: 18
                            height: 18
                            radius: 0
                            color: patternPad._points.indexOf(index) !== -1
                                   ? patternPad.accentColor : "#66FFFFFF"
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor

                        onPressed: function(mouse) {
                            patternPad.reset()
                            patternPad._dragging = true
                            patternPad.addNode(patternPad.hitNode(mouse.x,
                                                                  mouse.y))
                        }

                        onPositionChanged: function(mouse) {
                            if (!pressed || !patternPad._dragging)
                                return
                            patternPad._cursor = Qt.point(mouse.x, mouse.y)
                            patternPad.addNode(patternPad.hitNode(mouse.x,
                                                                  mouse.y))
                            patternCanvas.requestPaint()
                        }

                        onReleased: {
                            patternPad._dragging = false
                            patternCanvas.requestPaint()
                            if (patternPad._points.length > 0)
                                patternPad.patternCompleted(
                                            patternPad._points.slice())
                        }

                        onCanceled: patternPad.reset()
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root._error
                    visible: text.length > 0
                    color: "#FF6B6B"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                }
            }

            // ----------------------------------------------------- password
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: Math.max(160, parent.height * 0.26)
                width: Math.min(parent.width - 64, 360)
                spacing: 14
                visible: root.security === "password"

                Rectangle {
                    width: parent.width
                    height: 54
                    radius: 0
                    color: "#CC1A1A1A"
                    border.width: 1
                    border.color: passwordInput.activeFocus
                                  ? "#FFFFFF" : "#55FFFFFF"

                    TextInput {
                        id: passwordInput
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        verticalAlignment: TextInput.AlignVCenter
                        horizontalAlignment: TextInput.AlignHCenter
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 24
                        echoMode: TextInput.Password
                        inputMethodHints: Qt.ImhHiddenText
                                          | Qt.ImhNoPredictiveText
                        onTextChanged: root._error = ""
                        onAccepted: root.checkPassword()
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root._error
                    visible: text.length > 0
                    color: "#FF6B6B"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                }
            }
        }
    }

    // The password screen re-uses the WP8.1 keyboard above the lock surface.
    VirtualKeyboard {
        id: lockKeyboard
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        z: 60
        active: root._auth && root.security === "password"
        explicitTarget: passwordInput
    }

    readonly property var pinKeys: [
        { "label": "1", "value": "1", "letters": "" },
        { "label": "2", "value": "2", "letters": "ABC" },
        { "label": "3", "value": "3", "letters": "DEF" },
        { "label": "4", "value": "4", "letters": "GHI" },
        { "label": "5", "value": "5", "letters": "JKL" },
        { "label": "6", "value": "6", "letters": "MNO" },
        { "label": "7", "value": "7", "letters": "PQRS" },
        { "label": "8", "value": "8", "letters": "TUV" },
        { "label": "9", "value": "9", "letters": "WXYZ" },
        { "label": "", "value": "", "letters": "" },
        { "label": "0", "value": "0", "letters": "" },
        { "label": "", "value": "backspace", "letters": "" }
    ]

    NumberAnimation {
        id: panelAnim
        target: panel
        property: "y"
        duration: 280
        easing.type: Easing.OutCubic
        onStopped: {
            if (root._unlocking) {
                root._unlocking = false
                root.active = false
                panel.y = 0
                root.unlocked()
            }
        }
    }

    SequentialAnimation {
        id: shakeAnim

        NumberAnimation { target: root; property: "_shakeOffset"; to: 18; duration: 45 }
        NumberAnimation { target: root; property: "_shakeOffset"; to: -18; duration: 45 }
        NumberAnimation { target: root; property: "_shakeOffset"; to: 14; duration: 45 }
        NumberAnimation { target: root; property: "_shakeOffset"; to: -14; duration: 45 }
        NumberAnimation { target: root; property: "_shakeOffset"; to: 8; duration: 45 }
        NumberAnimation { target: root; property: "_shakeOffset"; to: 0; duration: 45 }
    }

    function appendPin(digit) {
        if (!_auth || security !== "pin")
            return
        if (_pin.length >= App.lockPin.length)
            return
        _error = ""
        _pin += digit
        if (_pin.length >= App.lockPin.length)
            checkPin()
    }

    function backspacePin() {
        _error = ""
        if (_pin.length > 0)
            _pin = _pin.slice(0, -1)
    }

    function checkPin() {
        if (_pin === App.lockPin) {
            finishAuth()
            return
        }
        _error = App.tr("lockWrongPin", App.languageCode)
        _pin = ""
        shakeAnim.restart()
    }

    function checkPattern(pattern) {
        const expected = App.lockPattern || []
        let matches = pattern.length === expected.length
        for (let i = 0; matches && i < pattern.length; ++i)
            matches = pattern[i] === expected[i]
        if (matches) {
            finishAuth()
            return
        }
        _error = App.tr("lockWrongPattern", App.languageCode)
        patternPad.reset()
        shakeAnim.restart()
    }

    function checkPassword() {
        if (passwordInput.text === App.lockPassword) {
            finishAuth()
            return
        }
        _error = App.tr("lockWrongPassword", App.languageCode)
        passwordInput.text = ""
        passwordInput.forceActiveFocus()
        shakeAnim.restart()
    }

    function finishAuth() {
        _auth = false
        _pin = ""
        _error = ""
        passwordInput.focus = false
        startUnlock()
    }

    function openAuth() {
        panelAnim.stop()
        _unlocking = false
        _pin = ""
        _error = ""
        _auth = true
        patternPad.reset()
        passwordInput.text = ""
        // Lift the clock shutter fully off screen while the PIN surface opens
        // underneath it on the dimmed wallpaper.
        panelAnim.from = panel.y
        panelAnim.to = -panel.height
        panelAnim.duration = 300
        panelAnim.easing.type = Easing.OutCubic
        panelAnim.start()
        if (security === "password") {
            Qt.callLater(function() {
                passwordInput.forceActiveFocus()
            })
        }
    }

    function cancelAuth() {
        _auth = false
        _pin = ""
        _error = ""
        passwordInput.text = ""
        passwordInput.focus = false
        patternPad.reset()
        // Slide the clock shutter back down over the wallpaper.
        panelAnim.stop()
        panelAnim.from = panel.y
        panelAnim.to = 0
        panelAnim.duration = 280
        panelAnim.easing.type = Easing.OutCubic
        panelAnim.start()
    }

    //! Called by the Back/Enter shortcut and the Ctrl+L toggle.
    function requestUnlock() {
        if (!active)
            return
        if (security === "none")
            startUnlock()
        else
            openAuth()
    }

    function startUnlock() {
        panelAnim.stop()
        root._unlocking = true
        panelAnim.from = panel.y
        panelAnim.to = -panel.height
        panelAnim.duration = 240
        panelAnim.start()
    }

    function finishDrag() {
        var lifted = -panel.y
        if (lifted > panel.height * 0.3 || root._velocity < -0.6) {
            if (root.security === "none") {
                root._unlocking = true
                panelAnim.from = panel.y
                panelAnim.to = -panel.height
                panelAnim.duration = 260
                panelAnim.start()
            } else {
                root.openAuth()
            }
        } else {
            root._unlocking = false
            panelAnim.from = panel.y
            panelAnim.to = 0
            panelAnim.duration = 280
            panelAnim.start()
        }
    }

    //! Programmatic unlock (used internally by the auth surface).
    function unlock() {
        if (!active)
            return
        startUnlock()
    }
}
