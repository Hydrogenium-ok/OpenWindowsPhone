pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window

/*!
  Windows Phone 8.1 style on-screen keyboard.

  Flat dark key tiles, a floating letter above the pressed key, Shift,
  Backspace, a numeric/symbol layer and a globe key. Every enabled layout in
  App.keyboardLayouts is available; the globe key (or a horizontal swipe over
  the space bar) cycles through them.

  The keyboard inserts text straight into the focused TextInput / TextField /
  TextEdit, so no platform input method is required. It only slides in while an
  editable text field owns the window focus; Enter, the hide button or losing
  focus closes it again. A clipboard panel keeps the last ten copied fragments
  and can paste the system clipboard in one tap.
*/
Item {
    id: root

    //! Master switch. The lock screen and the desktop both own an instance.
    property bool active: true
    //! Optional explicit input target; otherwise the window focus is polled.
    property var explicitTarget: null

    property var polledTarget: null
    //! Set when the user dismissed the keyboard; cleared on the next focus.
    property bool dismissed: false
    property var lastFocusTarget: null
    //! Last editable field seen, kept so an explicit Qt.inputMethod.show()
    //! can still raise the keyboard after focus briefly leaves the field.
    property var lastEditableTarget: null
    //! Mirrors Qt.inputMethod.visible, which is set by explicit show() calls.
    property bool inputMethodVisible: false

    readonly property var effectiveTarget:
        explicitTarget !== null && explicitTarget !== undefined
        ? explicitTarget : polledTarget

    readonly property bool shown:
        active && effectiveTarget !== null
        && (!dismissed || inputMethodVisible)
    property real slideOffset: shown ? 0 : height
    visible: active && (shown || slideOffset < height - 0.5)
    transform: Translate { y: root.slideOffset }

    Behavior on slideOffset {
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    implicitHeight: topStrip.height + 4 + rowsColumn.implicitHeight + 8
    height: implicitHeight

    property int layoutIndex: 0
    property bool shift: false
    //! 0 = letters, 1 = numbers/symbols, 2 = extra symbols.
    property int keyPage: 0

    property string popupChar: ""
    property real popupX: 0
    property real popupY: 0

    //! Clipboard history shared by the whole shell while it is running.
    property var clipboardHistory: []
    property string lastClipboardText: ""
    property bool clipboardOpen: false

    readonly property real spacing: 4
    readonly property real contentWidth: Math.max(0, width - 16)
    readonly property real baseKeyWidth:
        Math.max(1, (contentWidth - spacing * 9) / 10)
    readonly property real keyHeight: 42

    readonly property string layoutCode: {
        var list = App.keyboardLayouts
        if (!list || list.length === 0)
            return "en"
        var index = Math.max(0, Math.min(layoutIndex, list.length - 1))
        return list[index]
    }

    readonly property var layoutData: ({
        "en": { "rows": ["qwertyuiop", "asdfghjkl", "zxcvbnm"], "extra": "" },
        "ru": { "rows": ["йцукенгшщзхъ", "фывапролджэ", "ячсмитьбю"], "extra": "ё" },
        "de": { "rows": ["qwertzuiop", "asdfghjkl", "yxcvbnm"], "extra": "üöäß" },
        "fr": { "rows": ["azertyuiop", "qsdfghjklm", "wxcvbn"], "extra": "éèêàç" },
        "es": { "rows": ["qwertyuiop", "asdfghjklñ", "zxcvbnm"], "extra": "" },
        "zh": { "rows": ["qwertyuiop", "asdfghjkl", "zxcvbnm"], "extra": "" }
    })

    readonly property var layout: layoutData[layoutCode] !== undefined
                                 ? layoutData[layoutCode] : layoutData["en"]

    //! Three character rows for the current layer. Numeric layers have their
    //! own second page, toggled with the "#+=" key.
    readonly property var charRows: {
        if (keyPage === 0)
            return layout.rows
        if (keyPage === 1)
            return ["1234567890", "-/:;()$&@\"", ".,?!'"]
        return ["#+=%*<>[]{}", "^~`|\\_", "£¥€©®™"]
    }
    readonly property string extraRow: keyPage === 0 ? (layout.extra || "") : ""
    readonly property string lettersLabel: layoutCode === "ru" ? "АБВ" : "ABC"

    onEffectiveTargetChanged: {
        layoutIndex = 0
        shift = false
        keyPage = 0
        popupChar = ""
        clipboardOpen = false
    }

    onShownChanged: {
        if (shown)
            root.refreshClipboardHistory()
    }

    Timer {
        interval: 150
        repeat: true
        running: root.active
        onTriggered: root.pollFocus()
    }

    // Keeps the clipboard history current without any platform input method.
    Timer {
        interval: 900
        repeat: true
        running: root.active
        onTriggered: root.refreshClipboardHistory()
    }

    //! True when `item` and all of its ancestors are actually on screen.
    function itemVisible(item) {
        var node = item
        var win = Window.window
        while (node !== null && node !== undefined) {
            if (node.visible === false || node.enabled === false
                    || node.opacity === 0)
                return false
            if (node === win)
                return true
            node = node.parent
        }
        return true
    }

    function editable(item) {
        return item !== null && item !== undefined
                && typeof item.insert === "function"
                && typeof item.cursorPosition === "number"
                && item.readOnly !== true
                && itemVisible(item)
    }

    function pollFocus() {
        var win = Window.window
        var item = win !== null && win !== undefined
                ? win.activeFocusItem : null
        // qmllint disable missing-property
        inputMethodVisible = typeof Qt.inputMethod !== "undefined"
                && Qt.inputMethod.visible === true
        // qmllint enable missing-property

        if (!editable(item)) {
            // An explicit Qt.inputMethod.show() may arrive while the window
            // focus has not landed on the field yet: reopen the last editable
            // TextInput / TextField / TextEdit in that case.
            if (inputMethodVisible && lastEditableTarget !== null
                    && editable(lastEditableTarget)) {
                lastFocusTarget = lastEditableTarget
                dismissed = false
                polledTarget = lastEditableTarget
                return
            }
            if (dismissed)
                dismissed = false
            lastFocusTarget = null
            polledTarget = null
            return
        }
        lastEditableTarget = item
        // A new editable field always re-opens the keyboard, even if the
        // previous field was closed with the hide button.
        if (item !== lastFocusTarget) {
            lastFocusTarget = item
            dismissed = false
        }
        if (dismissed && !inputMethodVisible) {
            polledTarget = null
            return
        }
        polledTarget = item
    }

    function hideKeyboard() {
        popupChar = ""
        clipboardOpen = false
        dismissed = true
        polledTarget = null
        // qmllint disable missing-property
        if (typeof Qt.inputMethod !== "undefined")
            Qt.inputMethod.hide()
        // qmllint enable missing-property
        // Release the text field focus so the keyboard really slides down.
        if (effectiveTarget !== null && effectiveTarget !== undefined) {
            try {
                if (typeof effectiveTarget.focus !== "undefined")
                    effectiveTarget.focus = false
            } catch (error) {
            }
        }
        root.forceActiveFocus()
    }

    function displayChar(ch) {
        if (!shift || keyPage !== 0)
            return ch
        var upper = String(ch).toUpperCase()
        return upper.length === 1 ? upper : ch
    }

    function typeChar(ch) {
        insertText(keyPage === 0 ? displayChar(ch) : ch)
        if (shift && keyPage === 0)
            shift = false
    }

    function insertText(text) {
        var target = effectiveTarget
        if (target === null || target === undefined)
            return
        if (typeof target.insert === "function") {
            target.insert(target.cursorPosition, text)
            if (typeof target.forceActiveFocus === "function")
                target.forceActiveFocus()
        } else if (target.text !== undefined) {
            target.text = String(target.text) + text
        }
    }

    function backspace() {
        var target = effectiveTarget
        if (target === null || target === undefined)
            return
        if (typeof target.remove !== "function") {
            if (target.text !== undefined)
                target.text = String(target.text).slice(0, -1)
            return
        }
        if (target.selectionStart !== undefined
                && target.selectionEnd !== undefined
                && target.selectionStart !== target.selectionEnd) {
            target.remove(target.selectionStart, target.selectionEnd)
            return
        }
        var position = target.cursorPosition
        if (position > 0)
            target.remove(position - 1, position)
    }

    function pressEnter() {
        var target = effectiveTarget
        if (target !== null && target !== undefined) {
            try {
                if (typeof target.accepted === "function")
                    target.accepted()
                else
                    insertText("\n")
            } catch (error) {
                insertText("\n")
            }
        }
        hideKeyboard()
    }

    function cycleLanguage() {
        var count = App.keyboardLayouts ? App.keyboardLayouts.length : 0
        if (count < 2)
            return
        layoutIndex = (layoutIndex + 1) % count
        shift = false
        keyPage = 0
        popupChar = ""
    }

    function showLetters() {
        keyPage = 0
        shift = false
        popupChar = ""
    }

    function toggleLayer() {
        keyPage = keyPage === 0 ? 1 : 0
        shift = false
        popupChar = ""
    }

    function toggleSymbolPage() {
        keyPage = keyPage === 2 ? 1 : 2
        shift = false
        popupChar = ""
    }

    function showPopup(ch, item) {
        if (keyPage !== 0)
            return
        var point = item.mapToItem(root, item.width / 2, 0)
        popupX = point.x
        popupY = point.y
        popupChar = displayChar(ch)
    }

    // ----------------------------------------------------------- clipboard
    // A hidden TextEdit is used as a synchronous clipboard reader: paste()
    // copies the system clipboard into it, then the text is read back.
    function systemClipboardText() {
        clipboardProbe.text = ""
        clipboardProbe.paste()
        var text = clipboardProbe.text
        clipboardProbe.text = ""
        return text
    }

    function rememberClipboard(text) {
        if (text === null || text === undefined)
            return
        var value = String(text)
        if (value.length === 0)
            return
        if (value.length > 2000)
            value = value.substring(0, 2000)
        if (clipboardHistory.length > 0 && clipboardHistory[0] === value)
            return
        var list = [value]
        for (let i = 0; i < clipboardHistory.length && list.length < 10; ++i) {
            if (clipboardHistory[i] !== value)
                list.push(clipboardHistory[i])
        }
        clipboardHistory = list
    }

    function refreshClipboardHistory() {
        var text = systemClipboardText()
        if (text === lastClipboardText)
            return
        lastClipboardText = text
        rememberClipboard(text)
    }

    function toggleClipboard() {
        if (!clipboardOpen)
            refreshClipboardHistory()
        clipboardOpen = !clipboardOpen
        popupChar = ""
    }

    function pasteHistory(text) {
        insertText(String(text))
        clipboardOpen = false
    }

    function pasteSystemClipboard() {
        var target = effectiveTarget
        if (target !== null && target !== undefined
                && typeof target.paste === "function")
            target.paste()
        else
            insertText(systemClipboardText())
        clipboardOpen = false
    }

    // Hidden clipboard reader. It is never visible and never takes focus.
    TextEdit {
        id: clipboardProbe
        visible: false
        width: 1
        height: 1
        readOnly: false
        activeFocusOnPress: false
    }

    // ------------------------------------------------------------- surface
    Rectangle {
        anchors.fill: parent
        color: "#191919"

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: "#40FFFFFF"
        }
    }

    // Suggestion / clipboard strip ------------------------------------------
    Rectangle {
        id: topStrip
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 32
        color: "#202020"
        clip: true

        Rectangle {
            id: clipboardButton
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 44
            color: clipboardButtonArea.pressed ? "#3D3D3D"
                   : (root.clipboardOpen ? Theme.accentColor : "transparent")

            MetroIcon {
                anchors.centerIn: parent
                name: "clipboard"
                color: "#FFFFFF"
                size: 17
            }

            MouseArea {
                id: clipboardButtonArea
                anchors.fill: parent
                onClicked: root.toggleClipboard()
            }
        }

        Text {
            id: stripHint
            x: clipboardButton.width + 10
            width: Math.max(0, topStrip.width - clipboardButton.width
                            - hideButton.width - 20)
            height: parent.height
            verticalAlignment: Text.AlignVCenter
            clip: true
            maximumLineCount: 1
            wrapMode: Text.NoWrap
            textFormat: Text.PlainText
            text: root.clipboardOpen
                  ? "Буфер обмена"
                  : (root.clipboardHistory.length > 0
                     ? root.clipboardHistory[0]
                     : root.layoutCode.toUpperCase() + " · " + root.lettersLabel)
            color: root.clipboardOpen ? "#FFFFFF" : "#99FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 13
            elide: Text.ElideRight
        }

        Rectangle {
            id: hideButton
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 44
            color: hideArea.pressed ? "#3D3D3D" : "#2A2A2A"

            Text {
                anchors.centerIn: parent
                text: "⌄"
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 28
                font.weight: Font.Bold
            }

            MouseArea {
                id: hideArea
                anchors.fill: parent
                onClicked: root.hideKeyboard()
            }
        }
    }

    Column {
        id: rowsColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: topStrip.bottom
        anchors.topMargin: 4
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: root.spacing

        // Row 1 -----------------------------------------------------------
        Row {
            id: charRow1
            readonly property var chars: root.charRows[0].split("")
            readonly property real keyW:
                chars.length > 0
                ? (width - spacing * (chars.length - 1)) / chars.length
                : width
            width: parent.width
            spacing: root.spacing

            Repeater {
                model: charRow1.chars

                delegate: Rectangle {
                    required property string modelData

                    width: charRow1.keyW
                    height: root.keyHeight
                    radius: 2
                    color: charArea.pressed ? "#4D4D4D" : "#262626"

                    Text {
                        anchors.centerIn: parent
                        text: root.displayChar(parent.modelData)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 22
                    }

                    MouseArea {
                        id: charArea
                        anchors.fill: parent
                        onPressed: root.showPopup(parent.modelData, charArea)
                        onReleased: {
                            root.popupChar = ""
                            root.typeChar(parent.modelData)
                        }
                        onCanceled: root.popupChar = ""
                    }
                }
            }
        }

        // Row 2 -----------------------------------------------------------
        Row {
            id: charRow2
            readonly property var chars: root.charRows[1].split("")
            readonly property real keyW:
                chars.length > 0
                ? (width - spacing * (chars.length - 1)) / chars.length
                : width
            width: parent.width
            spacing: root.spacing

            Repeater {
                model: charRow2.chars

                delegate: Rectangle {
                    required property string modelData

                    width: charRow2.keyW
                    height: root.keyHeight
                    radius: 2
                    color: charArea2.pressed ? "#4D4D4D" : "#262626"

                    Text {
                        anchors.centerIn: parent
                        text: root.displayChar(parent.modelData)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 22
                    }

                    MouseArea {
                        id: charArea2
                        anchors.fill: parent
                        onPressed: root.showPopup(parent.modelData, charArea2)
                        onReleased: {
                            root.popupChar = ""
                            root.typeChar(parent.modelData)
                        }
                        onCanceled: root.popupChar = ""
                    }
                }
            }
        }

        // Optional umlaut / accent row ------------------------------------
        Row {
            id: extraKeyRow
            readonly property var chars: root.extraRow.split("")
            readonly property real keyW:
                chars.length > 0
                ? Math.min(root.baseKeyWidth * 1.2,
                           (width - spacing * (chars.length - 1)) / chars.length)
                : width
            width: parent.width
            spacing: root.spacing
            visible: chars.length > 0 && root.keyPage === 0

            Repeater {
                model: extraKeyRow.chars

                delegate: Rectangle {
                    required property string modelData

                    width: extraKeyRow.keyW
                    height: root.keyHeight * 0.8
                    radius: 2
                    color: extraArea.pressed ? "#4D4D4D" : "#262626"

                    Text {
                        anchors.centerIn: parent
                        text: root.displayChar(parent.modelData)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 20
                    }

                    MouseArea {
                        id: extraArea
                        anchors.fill: parent
                        onPressed: root.showPopup(parent.modelData, extraArea)
                        onReleased: {
                            root.popupChar = ""
                            root.typeChar(parent.modelData)
                        }
                        onCanceled: root.popupChar = ""
                    }
                }
            }
        }

        // Row 3: Shift + letters + Backspace ------------------------------
        Row {
            id: charRow3
            readonly property var chars: root.charRows[2].split("")
            readonly property real sideW: root.baseKeyWidth * 1.4
            readonly property real keyW:
                chars.length > 0
                ? (width - sideW * 2 - spacing * (chars.length + 1)) / chars.length
                : width
            width: parent.width
            spacing: root.spacing

            Rectangle {
                width: charRow3.sideW
                height: root.keyHeight
                radius: 2
                color: root.shift ? Theme.accentColor
                                  : (shiftArea.pressed ? "#4D4D4D" : "#262626")

                MetroIcon {
                    anchors.centerIn: parent
                    name: "shift"
                    color: "#FFFFFF"
                    size: 20
                }

                MouseArea {
                    id: shiftArea
                    anchors.fill: parent
                    enabled: root.keyPage === 0
                    onClicked: root.shift = !root.shift
                }
            }

            Repeater {
                model: charRow3.chars

                delegate: Rectangle {
                    required property string modelData

                    width: charRow3.keyW
                    height: root.keyHeight
                    radius: 2
                    color: charArea3.pressed ? "#4D4D4D" : "#262626"

                    Text {
                        anchors.centerIn: parent
                        text: root.displayChar(parent.modelData)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 22
                    }

                    MouseArea {
                        id: charArea3
                        anchors.fill: parent
                        onPressed: root.showPopup(parent.modelData, charArea3)
                        onReleased: {
                            root.popupChar = ""
                            root.typeChar(parent.modelData)
                        }
                        onCanceled: root.popupChar = ""
                    }
                }
            }

            Rectangle {
                width: charRow3.sideW
                height: root.keyHeight
                radius: 2
                color: backArea.pressed ? "#4D4D4D" : "#262626"

                MetroIcon {
                    anchors.centerIn: parent
                    name: "backspace"
                    color: "#FFFFFF"
                    size: 20
                }

                MouseArea {
                    id: backArea
                    anchors.fill: parent
                    onClicked: root.backspace()
                }
            }
        }

        // Bottom row ------------------------------------------------------
        Row {
            id: bottomRow
            readonly property bool symbolPage: root.keyPage !== 0
            readonly property int itemCount: symbolPage ? 6 : 5
            readonly property real fixedTotal:
                root.baseKeyWidth * (1.35 + 0.75 + 1.35 + 2.0
                                     + (symbolPage ? 1.0 : 0.0))
            readonly property real spaceW:
                Math.max(root.baseKeyWidth * 2,
                         width - fixedTotal - spacing * (itemCount - 1))
            width: parent.width
            spacing: root.spacing

            Rectangle {
                width: root.baseKeyWidth * 1.35
                height: root.keyHeight
                radius: 2
                color: layerArea.pressed ? "#4D4D4D" : "#262626"

                Text {
                    anchors.centerIn: parent
                    text: root.keyPage === 0 ? "&123" : root.lettersLabel
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                }

                MouseArea {
                    id: layerArea
                    anchors.fill: parent
                    onClicked: {
                        if (root.keyPage === 0)
                            root.toggleLayer()
                        else
                            root.showLetters()
                    }
                }
            }

            Rectangle {
                width: root.baseKeyWidth
                height: root.keyHeight
                radius: 2
                visible: bottomRow.symbolPage
                color: symbolPageArea.pressed ? "#4D4D4D" : "#262626"

                Text {
                    anchors.centerIn: parent
                    text: root.keyPage === 2 ? "123" : "#+="
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                }

                MouseArea {
                    id: symbolPageArea
                    anchors.fill: parent
                    onClicked: root.toggleSymbolPage()
                }
            }

            Rectangle {
                width: root.baseKeyWidth * 0.75
                height: root.keyHeight
                radius: 2
                color: commaArea.pressed ? "#4D4D4D" : "#262626"

                Text {
                    anchors.centerIn: parent
                    text: ","
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 22
                }

                MouseArea {
                    id: commaArea
                    anchors.fill: parent
                    onClicked: root.typeChar(",")
                }
            }

            Rectangle {
                id: spaceKey
                width: bottomRow.spaceW
                height: root.keyHeight
                radius: 2
                color: spaceArea.pressed ? "#4D4D4D" : "#262626"

                property real startX: 0
                property bool swiped: false

                Text {
                    anchors.centerIn: parent
                    text: " "
                }

                MouseArea {
                    id: spaceArea
                    anchors.fill: parent
                    onPressed: function(mouse) {
                        spaceKey.startX = mouse.x
                        spaceKey.swiped = false
                    }
                    onPositionChanged: function(mouse) {
                        if (!pressed || spaceKey.swiped)
                            return
                        if (Math.abs(mouse.x - spaceKey.startX) > 32) {
                            spaceKey.swiped = true
                            root.cycleLanguage()
                        }
                    }
                    onReleased: {
                        if (!spaceKey.swiped)
                            root.insertText(" ")
                    }
                }
            }

            Rectangle {
                width: root.baseKeyWidth * 1.35
                height: root.keyHeight
                radius: 2
                color: langArea.pressed ? "#4D4D4D" : "#262626"

                Row {
                    anchors.centerIn: parent
                    spacing: 4

                    MetroIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "globe"
                        color: "#FFFFFF"
                        size: 13
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.layoutCode.toUpperCase()
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                    }
                }

                MouseArea {
                    id: langArea
                    anchors.fill: parent
                    onClicked: root.cycleLanguage()
                }
            }

            Rectangle {
                width: root.baseKeyWidth * 2
                height: root.keyHeight
                radius: 2
                color: enterArea.pressed ? Qt.darker(Theme.accentColor, 1.2)
                                         : Theme.accentColor

                MetroIcon {
                    anchors.centerIn: parent
                    name: "return"
                    color: "#FFFFFF"
                    size: 20
                }

                MouseArea {
                    id: enterArea
                    anchors.fill: parent
                    onClicked: root.pressEnter()
                }
            }
        }
    }

    // ------------------------------------------------------- clipboard panel
    Rectangle {
        id: clipboardPanel
        z: 150
        visible: root.clipboardOpen
        anchors.top: topStrip.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        color: "#F21A1A1A"
        clip: true

        Column {
            id: clipboardColumn
            anchors.fill: parent
            anchors.margins: 8
            spacing: 6

            Item {
                id: clipboardHeader
                width: parent.width
                height: 26

                Text {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.rightMargin: 40
                    anchors.verticalCenter: parent.verticalCenter
                    clip: true
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    text: "Буфер обмена · " + root.clipboardHistory.length
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 34
                    color: closeClipboardArea.pressed ? "#3D3D3D" : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: "#FFFFFF"
                        font.pixelSize: 20
                    }

                    MouseArea {
                        id: closeClipboardArea
                        anchors.fill: parent
                        onClicked: root.clipboardOpen = false
                    }
                }
            }

            Text {
                id: clipboardEmpty
                width: parent.width
                height: 24
                visible: root.clipboardHistory.length === 0
                clip: true
                maximumLineCount: 1
                wrapMode: Text.NoWrap
                text: "Буфер пуст — скопируйте текст, и он появится здесь"
                color: "#88FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 12
                elide: Text.ElideRight
            }

            ListView {
                id: clipboardList
                width: parent.width
                height: Math.max(0, clipboardColumn.height - clipboardHeader.height
                                 - systemPasteButton.height
                                 - (clipboardEmpty.visible ? clipboardEmpty.height : 0)
                                 - clipboardColumn.spacing * 3)
                clip: true
                model: root.clipboardHistory
                spacing: 4

                delegate: Rectangle {
                    required property string modelData

                    width: clipboardList.width
                    height: 36
                    clip: true
                    color: historyArea.pressed ? "#3D3D3D" : "#262626"

                    Text {
                        x: 10
                        width: Math.max(0, parent.width - 20)
                        anchors.verticalCenter: parent.verticalCenter
                        clip: true
                        maximumLineCount: 1
                        wrapMode: Text.NoWrap
                        textFormat: Text.PlainText
                        text: parent.modelData
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        id: historyArea
                        anchors.fill: parent
                        onClicked: root.pasteHistory(parent.modelData)
                    }
                }
            }

            Rectangle {
                id: systemPasteButton
                width: parent.width
                height: 40
                color: systemPasteArea.pressed
                       ? Qt.darker(Theme.accentColor, 1.2) : Theme.accentColor

                Text {
                    width: Math.max(0, parent.width - 16)
                    anchors.centerIn: parent
                    clip: true
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    text: "Вставить из системного буфера"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.Bold
                }

                MouseArea {
                    id: systemPasteArea
                    anchors.fill: parent
                    onClicked: root.pasteSystemClipboard()
                }
            }
        }
    }

    // Floating letter above the pressed key ---------------------------------
    Rectangle {
        id: popup
        z: 200
        visible: root.popupChar.length > 0
        x: root.popupX - width / 2
        y: root.popupY - height + 4
        width: Math.max(44, root.baseKeyWidth)
        height: 48
        radius: 3
        color: "#F2F2F2"

        Text {
            anchors.centerIn: parent
            text: root.popupChar
            color: "#111111"
            font.family: Theme.fontFamily
            font.pixelSize: 26
        }
    }
}
