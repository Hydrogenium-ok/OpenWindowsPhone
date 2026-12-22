pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

/*!
  Windows Phone 8.1 style Outlook mail hub.

  Two pivot tabs ("all" / "unread") list the mailbox, tapping opens a reading
  screen, and the accent "+" button composes a new message.  The mailbox is
  persisted in ~/.config/owp/mail.json through systemLauncher.
*/
MetroPivotPage {
    id: root

    appTitle: App.tr("mailTitle")
    tabs: [App.tr("mailTabAll"), App.tr("mailTabUnread")]
    pages: [allMailPage, unreadMailPage]

    readonly property bool wideMode: width >= 720
    readonly property real leftPaneWidth: wideMode
                                        ? Math.round(width * 0.38)
                                        : width

    property var messages: []
    property var allMessages: []
    property var unreadMessages: []
    property var currentMessage: null
    property bool reading: false
    property bool composing: false
    property string toastText: ""
    // Id of the last message that produced a system toast, so a mailbox
    // refresh does not spam the Action Center with the same mail twice.
    property string lastNotifiedMailId: ""

    // Mail account wizard (Gmail / Outlook IMAP).
    property var accounts: []
    property bool accountDialogOpen: false
    property string accountProvider: "gmail"
    property string accountStatus: ""
    property bool accountBusy: false

    // Structural left column: in split view the mailbox list is pinned to the
    // left edge and the reading pane starts exactly at this item's right edge.
    Item {
        id: leftPane
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.wideMode ? root.leftPaneWidth : 0
        clip: true
        z: -1
    }

    function providerLabel(provider) {
        return String(provider) === "outlook" ? "Outlook" : "Gmail"
    }

    function providerHost(provider) {
        return String(provider) === "outlook"
                ? "outlook.office365.com" : "imap.gmail.com"
    }

    function providerSmtpHost(provider) {
        return String(provider) === "outlook"
                ? "smtp.office365.com" : "smtp.gmail.com"
    }

    function loadAccounts() {
        var data = []
        if (App.hasSystemLauncher()) {
            const raw = systemLauncher.loadMailAccounts() || "[]"
            try {
                data = JSON.parse(raw)
            } catch (error) {
                data = []
            }
        }
        accounts = Array.isArray(data) ? data : []
    }

    function saveAccounts() {
        if (App.hasSystemLauncher())
            systemLauncher.saveMailAccounts(JSON.stringify(accounts))
    }

    function openAccountDialog() {
        accountProvider = "gmail"
        accountStatus = ""
        accountBusy = false
        accountEmail.text = ""
        accountPassword.text = ""
        accountDialogOpen = true
        Qt.callLater(function() { accountEmail.forceActiveFocus() })
    }

    function closeAccountDialog() {
        if (root.accountBusy)
            return
        root.accountDialogOpen = false
        root.accountStatus = ""
    }

    function selectAccountProvider(provider) {
        if (root.accountBusy)
            return
        root.accountProvider = String(provider)
        root.accountStatus = ""
    }

    function connectAccount() {
        var address = String(accountEmail.text || "").trim()
        var password = String(accountPassword.text || "")
        if (address.length === 0) {
            accountStatus = "Введите адрес электронной почты."
            return
        }
        if (password.length === 0) {
            accountStatus = "Введите пароль приложения."
            return
        }
        if (!App.hasSystemLauncher()) {
            accountStatus = "Системный модуль почты недоступен."
            return
        }
        accountBusy = true
        accountStatus = "Подключение к " + root.providerHost(root.accountProvider)
                + "…"
        systemLauncher.fetchMailAccount(root.accountProvider, address, password)
    }

    function handleAccountResult(accountJson, ok, payload) {
        accountBusy = false
        var account = {}
        try {
            account = JSON.parse(accountJson)
        } catch (error) {
            account = {}
        }
        if (!ok) {
            accountStatus = "Не удалось войти: " + String(payload || "")
            return
        }

        var fetched = []
        try {
            fetched = JSON.parse(payload)
        } catch (error) {
            fetched = []
        }
        if (Array.isArray(fetched) && fetched.length > 0) {
            const merged = fetched.slice()
            for (let i = 0; i < messages.length; ++i) {
                let exists = false
                for (let j = 0; j < merged.length; ++j) {
                    if (String(merged[j].id) === String(messages[i].id)) {
                        exists = true
                        break
                    }
                }
                if (!exists)
                    merged.push(messages[i])
            }
            messages = merged
            saveMessages()
            rebuild()
        }

        var next = accounts.slice()
        var updated = false
        for (let k = 0; k < next.length; ++k) {
            if (String(next[k].email || "").toLowerCase()
                    === String(account.email || "").toLowerCase()) {
                next[k] = account
                updated = true
                break
            }
        }
        if (!updated)
            next.push(account)
        accounts = next
        saveAccounts()

        accountDialogOpen = false
        accountStatus = ""
        showToast("Учётная запись " + String(account.email || "") + " подключена")
    }

    function defaultMessages() {
        return [
            {
                "id": "demo-welcome",
                "from": "Microsoft",
                "to": "",
                "subject": "Welcome to Windows Phone",
                "preview": "Your new phone is ready. Tap through the Start screen and discover the built-in apps.",
                "body": "Your new phone is ready.\n\nTap through the Start screen and discover the built-in apps. Swipe left and right to move between pivot tabs, and press and hold tiles to personalise them.",
                "date": "09:12",
                "read": false
            },
            {
                "id": "demo-photos",
                "from": "Anna Petrova",
                "to": "",
                "subject": "Photos from the weekend",
                "preview": "I uploaded the photos to the Camera Roll album. Let me know which ones you like!",
                "body": "I uploaded the photos to the Camera Roll album.\n\nLet me know which ones you like and I will send the originals.",
                "date": App.tr("yesterday"),
                "read": false
            },
            {
                "id": "demo-tips",
                "from": "OWP Team",
                "to": "",
                "subject": "Tips for getting started",
                "preview": "Swipe between pivot tabs and press and hold items in Files to delete them.",
                "body": "Swipe between pivot tabs to see more content.\n\nIn Files, press and hold a file or folder to delete it. In Photos, open a picture and use the edit action to draw or crop.",
                "date": "Mon",
                "read": true
            }
        ]
    }

    function loadMessages() {
        var data = []
        if (App.hasSystemLauncher()) {
            var raw = systemLauncher.loadMail() || "[]"
            try {
                data = JSON.parse(raw)
            } catch (error) {
                data = []
            }
        }
        if (!Array.isArray(data) || data.length === 0)
            data = defaultMessages()
        messages = data
        rebuild()
        ensureWideSelection()
        notifyLatestUnread()
    }

    //! Split view must never show an empty detail pane: preselect the first
    //! message as soon as the mailbox is available.
    function ensureWideSelection() {
        if (!root.wideMode || root.currentMessage !== null)
            return
        if (root.messages.length === 0)
            return
        root.currentMessage = root.messages[0]
    }

    function notifyLatestUnread() {
        if (!App.hasSystemLauncher() || !root.visible)
            return
        for (let i = 0; i < messages.length; ++i) {
            const message = messages[i]
            if (message.read)
                continue
            const id = String(message.id)
            if (id === lastNotifiedMailId)
                break
            lastNotifiedMailId = id
            systemLauncher.pushNotification(
                "mail", App.tr("appMail", App.languageCode),
                String(message.from || ""),
                String(message.subject || ""))
            break
        }
    }

    function saveMessages() {
        if (App.hasSystemLauncher())
            systemLauncher.saveMail(JSON.stringify(messages))
    }

    function rebuild() {
        allMessages = messages
        var unread = []
        for (var i = 0; i < messages.length; ++i) {
            if (!messages[i].read)
                unread.push(messages[i])
        }
        unreadMessages = unread
    }

    function openMessage(message) {
        var list = messages.slice()
        var selected = message
        for (var i = 0; i < list.length; ++i) {
            if (String(list[i].id) === String(message.id)) {
                list[i].read = true
                selected = list[i]
                break
            }
        }
        messages = list
        currentMessage = selected
        saveMessages()
        rebuild()
        reading = true
    }

    function closeMessage() {
        reading = false
        currentMessage = null
    }

    function openCompose() {
        composeTo.text = ""
        composeSubject.text = ""
        composeBody.text = ""
        composing = true
        Qt.callLater(function() { composeTo.forceActiveFocus() })
    }

    function closeCompose() {
        composing = false
    }

    function sendMessage() {
        var recipient = String(composeTo.text || "").trim()
        if (recipient.length === 0) {
            showToast(App.tr("mailNoRecipient"))
            return
        }
        var subject = String(composeSubject.text || "").trim()
        if (subject.length === 0)
            subject = App.tr("mailNoSubject")
        var body = String(composeBody.text || "")
        var now = new Date()
        var stamp = ("0" + now.getHours()).slice(-2) + ":"
                + ("0" + now.getMinutes()).slice(-2)
        var message = {
            "id": "sent-" + Date.now(),
            "from": App.tr("mailMe"),
            "to": recipient,
            "subject": subject,
            "preview": body.length > 96 ? body.slice(0, 96) : body,
            "body": body,
            "date": stamp,
            "read": true
        }
        messages = [message].concat(messages)
        saveMessages()
        rebuild()
        composing = false
        showToast(App.tr("mailSent"))
    }

    function showToast(message) {
        toastText = String(message || "")
        toastTimer.restart()
    }

    function handleBack() {
        // Account setup behaves like any other sub-page: back closes it.
        if (accountDialogOpen) {
            if (!accountBusy)
                closeAccountDialog()
            return true
        }
        if (composing) {
            closeCompose()
            return true
        }
        if (reading) {
            closeMessage()
            return true
        }
        // Already on the mailbox root: let the shell close the app.
        return false
    }

    Component.onCompleted: {
        loadMessages()
        loadAccounts()
    }
    onVisibleChanged: {
        if (visible) {
            loadMessages()
            loadAccounts()
        }
    }

    Connections {
        target: typeof systemLauncher !== "undefined" ? systemLauncher : null
        function onMailAccountResult(accountJson, ok, payload) {
            root.handleAccountResult(accountJson, ok, payload)
        }
    }

    Timer {
        id: toastTimer
        interval: 1800
        onTriggered: root.toastText = ""
    }

    // -------------------------------------------------------- message row
    Component {
        id: mailDelegate

        Rectangle {
            id: mailRow
            required property int index
            required property var modelData

            width: ListView.view.width
            height: 88
            color: "#0AFFFFFF"

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 3
                color: Theme.accentColor
                visible: !mailRow.modelData.read
            }

            Column {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3

                Row {
                    width: parent.width
                    spacing: 8

                    Text {
                        width: parent.width - dateLabel.width - 8
                        text: mailRow.modelData.from
                        color: mailRow.modelData.read ? "#CCFFFFFF" : "#FFFFFF"
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        font.weight: mailRow.modelData.read
                                     ? Font.Normal : Font.Bold
                    }

                    Text {
                        id: dateLabel
                        text: mailRow.modelData.date
                        color: "#77FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                    }
                }

                Text {
                    width: parent.width
                    text: mailRow.modelData.subject
                    color: mailRow.modelData.read ? "#B3FFFFFF" : "#FFFFFF"
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: mailRow.modelData.read
                                 ? Font.Normal : Font.DemiBold
                }

                Text {
                    width: parent.width
                    text: mailRow.modelData.preview
                    color: "#88FFFFFF"
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openMessage(mailRow.modelData)
            }
        }
    }

    // ------------------------------------------------------------------ all
    Component {
        id: allMailPage

        Item {
            ListView {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.margins: 10
                width: (root.wideMode ? root.leftPaneWidth : parent.width) - 20
                model: root.allMessages
                delegate: mailDelegate
                clip: true
                spacing: 1
                boundsBehavior: Flickable.StopAtBounds

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 40
                    visible: root.allMessages.length === 0
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: App.tr("mailEmpty")
                    color: "#88FFFFFF"
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 18
                }
            }
        }
    }

    // --------------------------------------------------------------- unread
    Component {
        id: unreadMailPage

        Item {
            ListView {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.margins: 10
                width: (root.wideMode ? root.leftPaneWidth : parent.width) - 20
                model: root.unreadMessages
                delegate: mailDelegate
                clip: true
                spacing: 1
                boundsBehavior: Flickable.StopAtBounds

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 40
                    visible: root.unreadMessages.length === 0
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: App.tr("mailUnreadEmpty")
                    color: "#88FFFFFF"
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 18
                }
            }
        }
    }

    // Wide mode: narrow the pivot list and show reading pane on the right.
    onWideModeChanged: {
        root.ensureWideSelection()
    }

    // ------------------------------------------------------- compose button
    Rectangle {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 18
        z: 60
        width: 56
        height: 56
        radius: 28
        color: Theme.accentColor
        visible: !root.reading && !root.composing

        Text {
            anchors.centerIn: parent
            text: "+"
            color: "#FFFFFF"
            font.pixelSize: 32
            y: -2
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openCompose()
        }
    }

    // ------------------------------------------------------ account button
    Rectangle {
        id: accountButton
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 18
        z: 60
        width: accountButtonRow.implicitWidth + 26
        height: 44
        radius: 4
        color: accountButtonArea.pressed ? "#33FFFFFF" : "#18FFFFFF"
        border.width: 1
        border.color: "#33FFFFFF"
        visible: !root.reading && !root.composing && !root.accountDialogOpen

        Row {
            id: accountButtonRow
            anchors.centerIn: parent
            spacing: 8

            Rectangle {
                width: 22
                height: 22
                radius: 11
                color: Theme.accentColor

                Text {
                    anchors.centerIn: parent
                    text: "@"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Bold
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Добавить учётную запись"
                color: "#E6FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 13
            }
        }

        MouseArea {
            id: accountButtonArea
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openAccountDialog()
        }
    }

    // -------------------------------------------------------- reading screen
    Rectangle {
        id: readScreen
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: leftPane.right
        anchors.right: parent.right
        z: 200
        property bool shown: root.wideMode || root.reading
        opacity: shown ? 1.0 : 0.0
        visible: opacity > 0.01
        property real turnAngle: shown ? 0.0 : 55.0
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on turnAngle { NumberAnimation { duration: 260; easing.type: Easing.OutExpo } }
        transform: Rotation {
            origin.x: 0; origin.y: readScreen.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: root.wideMode ? 0 : readScreen.turnAngle
        }
        clip: true
        color: "#0A0A0A"
        border.width: root.wideMode ? 1 : 0
        border.color: "#333333"

        Rectangle {
            id: readHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 58
            color: "#D9000000"

            Row {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 12

                Rectangle {
                    width: 40
                    height: 40
                    radius: 20
                    color: "#26000000"
                    border.width: 1
                    border.color: "#55FFFFFF"

                    MetroIcon {
                        anchors.centerIn: parent
                        name: "back"
                        color: "#FFFFFF"
                        size: 30
                        y: -2
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeMessage()
                    }
                }

                Text {
                    width: parent.width - 52
                    anchors.verticalCenter: parent.verticalCenter
                    text: App.tr("mailTitle")
                    color: "#FFFFFF"
                    elide: Text.ElideRight
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 20
                }
            }
        }

        Flickable {
            anchors.top: readHeader.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 18
            clip: true
            contentWidth: width
            contentHeight: readColumn.height
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: readColumn
                width: parent.width
                spacing: 10

                Text {
                    width: parent.width
                    text: root.currentMessage
                          ? String(root.currentMessage.subject || "")
                          : ""
                    color: "#FFFFFF"
                    wrapMode: Text.WordWrap
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 28
                }

                Row {
                    width: parent.width
                    spacing: 8

                    Text {
                        width: parent.width - readDate.width - 8
                        text: root.currentMessage
                              ? String(root.currentMessage.from || "") : ""
                        color: "#CCFFFFFF"
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.Bold
                    }

                    Text {
                        id: readDate
                        text: root.currentMessage
                              ? String(root.currentMessage.date || "") : ""
                        color: "#77FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: "#22FFFFFF"
                }

                Text {
                    width: parent.width
                    text: root.currentMessage
                          ? String(root.currentMessage.body || "") : ""
                    color: "#E6FFFFFF"
                    wrapMode: Text.WordWrap
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    lineHeight: 1.35
                }
            }
        }
    }

    // -------------------------------------------------------- compose screen
    Rectangle {
        id: composeScreen
        anchors.fill: parent
        z: 210
        opacity: root.composing ? 1.0 : 0.0
        visible: opacity > 0.01
        property real turnAngle: root.composing ? 0.0 : 55.0
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on turnAngle { NumberAnimation { duration: 260; easing.type: Easing.OutExpo } }
        transform: Rotation {
            origin.x: 0; origin.y: composeScreen.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: composeScreen.turnAngle
        }
        color: "#000000"

        Rectangle {
            id: composeHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 58
            color: "#D9000000"

            Row {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 10

                Rectangle {
                    width: 40
                    height: 40
                    radius: 20
                    color: "#26000000"
                    border.width: 1
                    border.color: "#55FFFFFF"

                    MetroIcon {
                        anchors.centerIn: parent
                        name: "back"
                        color: "#FFFFFF"
                        size: 30
                        y: -2
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeCompose()
                    }
                }

                Text {
                    width: parent.width - 40 - sendButton.width - 30
                    anchors.verticalCenter: parent.verticalCenter
                    text: App.tr("mailCompose")
                    color: "#FFFFFF"
                    elide: Text.ElideRight
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 20
                }

                Rectangle {
                    id: sendButton
                    width: 92
                    height: 40
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.accentColor

                    Text {
                        anchors.centerIn: parent
                        text: App.tr("mailSend")
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.sendMessage()
                    }
                }
            }
        }

        Column {
            anchors.top: composeHeader.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 16
            spacing: 10

            TextField {
                id: composeTo
                width: parent.width
                height: 42
                placeholderText: App.tr("mailTo")
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 14
                selectByMouse: true
                background: Rectangle {
                    color: "#18FFFFFF"
                    border.width: 1
                    border.color: "#33FFFFFF"
                }
            }

            TextField {
                id: composeSubject
                width: parent.width
                height: 42
                placeholderText: App.tr("mailSubject")
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 14
                selectByMouse: true
                background: Rectangle {
                    color: "#18FFFFFF"
                    border.width: 1
                    border.color: "#33FFFFFF"
                }
            }

            ScrollView {
                width: parent.width
                height: parent.height - 42 - 42 - 20

                TextArea {
                    id: composeBody
                    placeholderText: App.tr("mailBody")
                    color: "#FFFFFF"
                    placeholderTextColor: "#77FFFFFF"
                    wrapMode: TextArea.Wrap
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    background: Rectangle {
                        color: "#18FFFFFF"
                        border.width: 1
                        border.color: "#33FFFFFF"
                    }
                }
            }
        }
    }

    // ------------------------------------------------- account setup screen
    Rectangle {
        id: accountScreen
        anchors.fill: parent
        z: 220
        visible: root.accountDialogOpen
        color: "#000000"

        Rectangle {
            id: accountHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 58
            color: "#D9000000"

            Row {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 12

                Rectangle {
                    width: 40
                    height: 40
                    radius: 20
                    color: "#26000000"
                    border.width: 1
                    border.color: "#55FFFFFF"

                    MetroIcon {
                        anchors.centerIn: parent
                        name: "back"
                        color: "#FFFFFF"
                        size: 30
                        y: -2
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeAccountDialog()
                    }
                }

                Text {
                    width: parent.width - 52
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Добавить учётную запись"
                    color: "#FFFFFF"
                    elide: Text.ElideRight
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 20
                }
            }
        }

        Flickable {
            anchors.top: accountHeader.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 20
            clip: true
            contentWidth: width
            contentHeight: accountColumn.height
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: accountColumn
                width: parent.width
                spacing: 14

                Text {
                    width: parent.width
                    text: "ПРОВАЙДЕР"
                    color: "#A6A6A6"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Bold
                }

                Row {
                    width: parent.width
                    spacing: 10

                    Repeater {
                        model: [
                            {
                                "key": "gmail",
                                "label": "Gmail",
                                "host": "imap.gmail.com"
                            },
                            {
                                "key": "outlook",
                                "label": "Outlook",
                                "host": "outlook.office365.com"
                            }
                        ]

                        delegate: Rectangle {
                            id: providerCard
                            required property var modelData

                            readonly property bool selected:
                                    root.accountProvider === modelData.key

                            width: (parent.width - 10) / 2
                            height: 66
                            color: selected ? Qt.rgba(Theme.accentColor.r,
                                                      Theme.accentColor.g,
                                                      Theme.accentColor.b,
                                                      0.24)
                                            : "#141414"
                            border.width: 2
                            border.color: selected ? Theme.accentColor
                                                   : "#33FFFFFF"

                            Column {
                                anchors.centerIn: parent
                                width: parent.width - 16
                                spacing: 4

                                Text {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    text: providerCard.modelData.label
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 16
                                    font.weight: Font.Bold
                                }

                                Text {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    text: providerCard.modelData.host
                                    color: "#88FFFFFF"
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectAccountProvider(
                                               providerCard.modelData.key)
                            }
                        }
                    }
                }

                TextField {
                    id: accountEmail
                    width: parent.width
                    height: 44
                    placeholderText: "Электронная почта"
                    color: "#FFFFFF"
                    selectByMouse: true
                    inputMethodHints: Qt.ImhEmailCharactersOnly
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    background: Rectangle {
                        color: "#18FFFFFF"
                        border.width: 1
                        border.color: accountEmail.activeFocus
                                      ? Theme.accentColor : "#33FFFFFF"
                    }
                }

                TextField {
                    id: accountPassword
                    width: parent.width
                    height: 44
                    placeholderText: "Пароль приложения"
                    echoMode: TextInput.Password
                    color: "#FFFFFF"
                    selectByMouse: true
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    onAccepted: root.connectAccount()
                    background: Rectangle {
                        color: "#18FFFFFF"
                        border.width: 1
                        border.color: accountPassword.activeFocus
                                      ? Theme.accentColor : "#33FFFFFF"
                    }
                }

                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: "IMAP: " + root.providerHost(root.accountProvider)
                          + "\nSMTP: "
                          + root.providerSmtpHost(root.accountProvider)
                          + "\n\nДля Gmail и Outlook требуется пароль "
                          + "приложения, созданный в настройках "
                          + "безопасности аккаунта."
                    color: "#88FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    lineHeight: 1.25
                }

                Text {
                    width: parent.width
                    visible: root.accountStatus.length > 0
                    wrapMode: Text.WordWrap
                    text: root.accountStatus
                    color: root.accountBusy ? Theme.accentColor : "#FFB3B3"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                }

                Row {
                    width: parent.width
                    spacing: 10

                    Rectangle {
                        width: (parent.width - 10) / 2
                        height: 46
                        color: cancelAccountArea.pressed ? "#33FFFFFF"
                                                         : "#1A1A1A"
                        border.width: 1
                        border.color: "#4DFFFFFF"

                        Text {
                            anchors.centerIn: parent
                            text: App.tr("cancel")
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                        }

                        MouseArea {
                            id: cancelAccountArea
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.closeAccountDialog()
                        }
                    }

                    Rectangle {
                        width: (parent.width - 10) / 2
                        height: 46
                        color: root.accountBusy
                               ? "#555555" : Theme.accentColor

                        Text {
                            anchors.centerIn: parent
                            text: root.accountBusy ? "Проверка…"
                                                   : "Подключить"
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !root.accountBusy
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.connectAccount()
                        }
                    }
                }
            }
        }
    }

    // ----------------------------------------------------------------- toast
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 22
        z: 260
        width: toast.implicitWidth + 30
        height: 34
        radius: 17
        color: Theme.accentColor
        visible: root.toastText.length > 0
        opacity: visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }

        Text {
            id: toast
            anchors.centerIn: parent
            text: root.toastText
            color: "#FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 13
        }
    }
}
