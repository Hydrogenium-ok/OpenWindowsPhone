pragma ComponentBehavior: Bound
import QtQuick
import "components"

/*!
  OOBE security step. Offers a PIN, a 3 x 3 pattern, a password or the
  option to continue without any device protection. Every protected choice
  asks for the secret twice before it is written into the App singleton,
  which the lock screen reads immediately.
*/
MetroPage {
    id: page

    //! "", "pin", "pattern" or "password".
    property string mode: ""
    //! "enter" for the first entry, "confirm" for the repetition.
    property string stage: "enter"
    property string errorText: ""

    property string pinBuffer: ""
    property string pendingPin: ""
    property var pendingPattern: []
    property string pendingPassword: ""
    property bool showPassword: false

    readonly property var methods: [
        { "id": "pin",      "titleKey": "securityPinCard",
          "hintKey": "securityPinCardHint",      "glyph": "123" },
        { "id": "pattern",  "titleKey": "securityPatternCard",
          "hintKey": "securityPatternCardHint",  "icon": "pattern" },
        { "id": "password", "titleKey": "securityPasswordCard",
          "hintKey": "securityPasswordCardHint", "icon": "lock" },
        { "id": "skip",     "titleKey": "securitySkipCard",
          "hintKey": "securitySkipCardHint",     "icon": "forward" }
    ]

    readonly property var pinKeys: [
        { "label": "1", "value": "1" },
        { "label": "2", "value": "2" },
        { "label": "3", "value": "3" },
        { "label": "4", "value": "4" },
        { "label": "5", "value": "5" },
        { "label": "6", "value": "6" },
        { "label": "7", "value": "7" },
        { "label": "8", "value": "8" },
        { "label": "9", "value": "9" },
        { "label": "", "value": "" },
        { "label": "0", "value": "0" },
        { "label": "", "value": "backspace" }
    ]

    function stageTitle() {
        if (mode === "pin")
            return stage === "enter"
                    ? App.tr("securityEnterPin", App.languageCode)
                    : App.tr("securityConfirmPin", App.languageCode)
        if (mode === "pattern")
            return stage === "enter"
                    ? App.tr("securityEnterPattern", App.languageCode)
                    : App.tr("securityConfirmPattern", App.languageCode)
        if (mode === "password")
            return stage === "enter"
                    ? App.tr("securityEnterPassword", App.languageCode)
                    : App.tr("securityConfirmPassword", App.languageCode)
        return App.tr("securitySetupTitle", App.languageCode)
    }

    function clearInputs() {
        errorText = ""
        pinBuffer = ""
        pendingPin = ""
        pendingPattern = []
        pendingPassword = ""
        showPassword = false
        patternPad.reset()
        passwordField.text = ""
    }

    function chooseMethod(methodId) {
        if (methodId === "skip") {
            clearInputs()
            App.lockSecurity = "none"
            page.pushPage("CompletePage.qml")
            return
        }
        clearInputs()
        mode = String(methodId)
        stage = "enter"
    }

    function goBack() {
        if (mode === "") {
            page.popPage()
            return
        }
        clearInputs()
        if (stage === "confirm") {
            stage = "enter"
        } else {
            mode = ""
            stage = "enter"
        }
    }

    function advance() {
        if (mode === "pin")
            advancePin()
        else if (mode === "password")
            advancePassword()
    }

    function finishSecurity() {
        App.lockSecurity = mode
        page.pushPage("CompletePage.qml")
    }

    // ------------------------------------------------------------- PIN
    function appendPin(digit) {
        if (pinBuffer.length >= 6)
            return
        errorText = ""
        pinBuffer = pinBuffer + digit
    }

    function backspacePin() {
        errorText = ""
        if (pinBuffer.length > 0)
            pinBuffer = pinBuffer.slice(0, -1)
    }

    function advancePin() {
        if (pinBuffer.length < 4) {
            errorText = App.tr("securityPinTooShort", App.languageCode)
            return
        }
        if (stage === "enter") {
            pendingPin = pinBuffer
            pinBuffer = ""
            errorText = ""
            stage = "confirm"
            return
        }
        if (pinBuffer === pendingPin) {
            App.lockPin = pinBuffer
            finishSecurity()
        } else {
            errorText = App.tr("securityMismatch", App.languageCode)
            stage = "enter"
            pendingPin = ""
            pinBuffer = ""
        }
    }

    // --------------------------------------------------------- pattern
    function handlePattern(pattern) {
        if (stage === "enter") {
            if (pattern.length < 4) {
                errorText = App.tr("securityPatternTooShort", App.languageCode)
                patternPad.reset()
                return
            }
            pendingPattern = pattern
            errorText = ""
            stage = "confirm"
            patternPad.reset()
            return
        }
        var expected = page.pendingPattern || []
        var matches = pattern.length === expected.length
        for (let i = 0; matches && i < pattern.length; ++i)
            matches = pattern[i] === expected[i]
        if (matches) {
            App.lockPattern = pattern
            finishSecurity()
        } else {
            errorText = App.tr("securityMismatch", App.languageCode)
            stage = "enter"
            pendingPattern = []
            patternPad.reset()
        }
    }

    // -------------------------------------------------------- password
    function advancePassword() {
        var value = passwordField.text
        if (value.length < 4) {
            errorText = App.tr("securityPasswordTooShort", App.languageCode)
            return
        }
        if (stage === "enter") {
            pendingPassword = value
            passwordField.text = ""
            errorText = ""
            stage = "confirm"
            return
        }
        if (value === pendingPassword) {
            App.lockPassword = value
            finishSecurity()
        } else {
            errorText = App.tr("securityMismatch", App.languageCode)
            stage = "enter"
            pendingPassword = ""
            passwordField.text = ""
        }
    }

    Text {
        id: title
        width: parent.width - 48
        anchors.horizontalCenter: parent.horizontalCenter
        y: 44
        text: page.stageTitle()
        color: "#FFFFFF"
        font.family: Theme.fontFamilyLight
        font.pixelSize: page.mode === "" ? 30 : 26
        font.weight: Font.Light
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }

    Text {
        id: subtitle
        width: parent.width - 72
        anchors.horizontalCenter: parent.horizontalCenter
        y: title.y + title.height + 10
        visible: page.mode === ""
        text: App.tr("securitySetupSubtitle", App.languageCode)
        color: "#9A9A9A"
        font.family: Theme.fontFamily
        font.pixelSize: 14
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }

    // ------------------------------------------------------ method cards
    Grid {
        id: methodGrid
        visible: page.mode === ""
        width: parent.width - 48
        anchors.horizontalCenter: parent.horizontalCenter
        y: 168
        columns: 2
        spacing: 12

        readonly property real cell: (width - spacing) / columns

        Repeater {
            model: page.methods

            delegate: Rectangle {
                id: methodCard
                required property var modelData

                width: methodGrid.cell
                height: 132
                color: "#1AFFFFFF"
                border.width: 1
                border.color: "#40FFFFFF"

                Text {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.leftMargin: 14
                    anchors.topMargin: 12
                    visible: methodCard.modelData.glyph !== undefined
                    text: methodCard.modelData.glyph !== undefined
                          ? methodCard.modelData.glyph : ""
                    color: App.accentColor
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 30
                }

                MetroIcon {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.leftMargin: 14
                    anchors.topMargin: 12
                    visible: methodCard.modelData.icon !== undefined
                    name: methodCard.modelData.icon !== undefined
                          ? methodCard.modelData.icon : ""
                    color: App.accentColor
                    size: 30
                }

                Text {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: hintText.top
                    anchors.leftMargin: 14
                    anchors.rightMargin: 10
                    anchors.bottomMargin: 4
                    text: App.tr(methodCard.modelData.titleKey, App.languageCode)
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 18
                    elide: Text.ElideRight
                }

                Text {
                    id: hintText
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 14
                    anchors.rightMargin: 10
                    anchors.bottomMargin: 12
                    text: App.tr(methodCard.modelData.hintKey, App.languageCode)
                    color: "#9A9A9A"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.chooseMethod(methodCard.modelData.id)
                }
            }
        }
    }

    Text {
        width: parent.width - 64
        anchors.horizontalCenter: parent.horizontalCenter
        y: methodGrid.y + methodGrid.height + 18
        visible: page.mode === ""
        text: App.tr("securityChooseHint", App.languageCode)
        color: "#8A8A8A"
        font.family: Theme.fontFamily
        font.pixelSize: 12
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }

    // -------------------------------------------------------------- PIN
    Column {
        visible: page.mode === "pin"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 150
        spacing: 22

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 16

            Repeater {
                model: Math.max(4, page.pinBuffer.length)

                delegate: Rectangle {
                    required property int index

                    width: 16
                    height: 16
                    radius: 8
                    color: index < page.pinBuffer.length
                           ? Theme.accentColor : "transparent"
                    border.width: 2
                    border.color: index < page.pinBuffer.length
                                  ? Theme.accentColor : "#88FFFFFF"
                }
            }
        }

        Grid {
            anchors.horizontalCenter: parent.horizontalCenter
            columns: 3
            spacing: 10

            Repeater {
                model: page.pinKeys

                delegate: Rectangle {
                    id: pinKey
                    required property var modelData

                    width: 78
                    height: 56
                    color: pinArea.pressed ? "#44FFFFFF" : "#22FFFFFF"
                    border.width: 1
                    border.color: "#33FFFFFF"

                    Text {
                        anchors.centerIn: parent
                        visible: pinKey.modelData.value !== "backspace"
                        text: pinKey.modelData.label
                        color: "#FFFFFF"
                        font.family: Theme.fontFamilyLight
                        font.pixelSize: 28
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
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (pinKey.modelData.value === "backspace")
                                page.backspacePin()
                            else if (pinKey.modelData.value.length > 0)
                                page.appendPin(pinKey.modelData.value)
                        }
                    }
                }
            }
        }
    }

    // ---------------------------------------------------------- pattern
    Column {
        visible: page.mode === "pattern"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 158
        spacing: 16

        PatternPad {
            id: patternPad
            width: 268
            height: 268
            accentColor: Theme.accentColor
            onPatternCompleted: function(pattern) {
                page.handlePattern(pattern)
            }
        }
    }

    // --------------------------------------------------------- password
    Column {
        visible: page.mode === "password"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 170
        spacing: 12

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8

            MetroField {
                id: passwordField
                width: 268
                label: page.stage === "enter"
                       ? App.tr("securityEnterPassword", App.languageCode)
                       : App.tr("securityConfirmPassword", App.languageCode)
                password: !page.showPassword
                active: page.mode === "password"
                maximumLength: 32
                onActivated: passwordField.active = true
            }

            Item {
                width: 52
                height: 52
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    anchors.fill: parent
                    color: page.showPassword
                           ? Qt.rgba(Theme.accentColor.r, Theme.accentColor.g,
                                      Theme.accentColor.b, 0.35)
                           : "#22FFFFFF"
                    border.width: 1
                    border.color: "#55FFFFFF"

                    MetroIcon {
                        anchors.centerIn: parent
                        name: page.showPassword ? "eyeOff" : "eye"
                        color: "#FFFFFF"
                        size: 20
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.showPassword = !page.showPassword
                }
            }
        }
    }

    Text {
        width: parent.width - 48
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: nav.top
        anchors.bottomMargin: 12
        text: page.errorText
        visible: text.length > 0
        color: "#FF6B6B"
        font.family: Theme.fontFamily
        font.pixelSize: 14
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }

    MetroKeyboard {
        id: keyboard
        visible: page.mode === "password"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        target: passwordField
    }

    NavBar {
        id: nav
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: page.mode === "password" ? keyboard.top : parent.bottom
        anchors.bottomMargin: page.mode === "password" ? 10 : 0
        canForward: page.mode === "pin" || page.mode === "password"
        onBack: page.goBack()
        onForward: page.advance()
    }
}
