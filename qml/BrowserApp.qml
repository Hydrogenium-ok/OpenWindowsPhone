pragma ComponentBehavior: Bound
import QtQuick

/*!
  Internet Explorer for Windows Phone 8.1 inspired in-phone browser.

  The actual QtWebEngine view lives in BrowserWebView.qml and is instantiated
  through a Loader. This keeps the Metro shell usable on systems where the
  QtWebEngine QML module is not installed: BrowserApp then shows an
  in-phone fallback instead of failing to load.
*/
Rectangle {
    id: browserApp
    color: "#000000"

    property string homeUrl: "https://duckduckgo.com"
    property string currentUrl: homeUrl
    property bool engineError: false
    property bool addressEdited: false
    //! Height of the on-screen keyboard currently covering the shell. The
    //! address bar is lifted by exactly this amount so it always stays above
    //! the keyboard while the user types a URL or a search query.
    property real keyboardInset: 0

    //! URL shown in the address bar. The engine may not be loaded yet and its
    //! url can legitimately be undefined, so never expose that to the UI.
    readonly property string addressUrl: String((engineLoader.item && engineLoader.item.url)
            ? engineLoader.item.url : browserApp.currentUrl)

    readonly property bool pageLoading: engineLoader.status === Loader.Ready
            && engineLoader.item !== null ? engineLoader.item.loading : false
    readonly property real pageProgress: engineLoader.status === Loader.Ready
            && engineLoader.item !== null ? engineLoader.item.loadProgress : 0
    readonly property string pageTitle: engineLoader.status === Loader.Ready
            && engineLoader.item !== null ? engineLoader.item.title : ""
    readonly property bool canGoBack: engineLoader.status === Loader.Ready
            && engineLoader.item !== null ? engineLoader.item.canGoBack : false

    //! System Back key: navigate the page history first, then close the app.
    function handleBack() {
        if (canGoBack) {
            engineLoader.item.goBack()
            return true
        }
        return false
    }

    function normalizeUrl(text) {
        var value = String(text).trim()
        if (value.length === 0)
            return homeUrl
        var lower = value.toLowerCase()
        if (lower.indexOf("http://") === 0 || lower.indexOf("https://") === 0)
            return value
        if (value.indexOf(" ") === -1 && value.indexOf(".") !== -1)
            return "https://" + value
        return "https://duckduckgo.com/?q=" + encodeURIComponent(value)
    }

    function navigate(text) {
        var target = normalizeUrl(text)
        currentUrl = target
        addressInput.text = target
        addressEdited = false
        addressInput.focus = false
        if (engineLoader.status === Loader.Ready && engineLoader.item !== null)
            engineLoader.item.url = target
    }

    function refresh() {
        if (engineLoader.status !== Loader.Ready || engineLoader.item === null)
            return
        if (pageLoading)
            engineLoader.item.stop()
        else
            engineLoader.item.reload()
    }

    // ------------------------------------------------------------------ title
    Rectangle {
        id: titleBar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 34
        color: "#0A0A0A"

        Text {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            verticalAlignment: Text.AlignVCenter
            text: browserApp.pageTitle.length > 0
                    ? browserApp.pageTitle : App.tr("appBrowser")
            color: "#FFFFFF"
            opacity: 0.9
            font.family: Theme.fontFamily
            font.pixelSize: 13
            elide: Text.ElideRight
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: "#26FFFFFF"
        }
    }

    // -------------------------------------------------------------- web page
    Item {
        id: webArea
        anchors.top: titleBar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: addressBar.top
        clip: true

        Loader {
            id: engineLoader
            anchors.fill: parent
            source: "BrowserWebView.qml"

            onStatusChanged: {
                if (status === Loader.Error)
                    browserApp.engineError = true
                else if (status === Loader.Ready)
                    browserApp.engineError = false
            }

            onLoaded: {
                item.url = browserApp.currentUrl
            }
        }

        Connections {
            target: engineLoader.item

            function onUrlChanged(url) {
                if (!browserApp.addressEdited) {
                    browserApp.currentUrl = String(url)
                    addressInput.text = browserApp.currentUrl
                }
            }
        }

        // Fallback when QtWebEngine is not installed on the host.
        Rectangle {
            anchors.fill: parent
            visible: browserApp.engineError
            color: "#000000"

            Column {
                anchors.centerIn: parent
                width: Math.min(parent.width - 48, 320)
                spacing: 12

                Text {
                    width: parent.width
                    text: App.tr("appBrowser")
                    color: "#FFFFFF"
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 30
                    horizontalAlignment: Text.AlignHCenter
                }

                Text {
                    width: parent.width
                    text: "QtWebEngine is not installed on this system."
                    color: "#B3FFFFFF"
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                }
            }
        }
    }

    // ------------------------------------------------------- address bar (IE)
    Rectangle {
        id: addressBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: browserApp.keyboardInset
        height: 56
        color: "#1B1B1B"

        // Load progress line sits on top of the bar, WP8.1 style.
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            width: parent.width * Math.max(0, Math.min(1, browserApp.pageProgress))
            height: 2
            color: Theme.accentColor
            visible: browserApp.pageLoading
        }

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: "#26FFFFFF"
        }

        Rectangle {
            id: backButton
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 38
            height: 38
            color: backMouse.pressed ? "#3A3A3A" : "transparent"
            border.color: "#44FFFFFF"
            border.width: 1
            opacity: browserApp.canGoBack ? 1.0 : 0.4

            Text {
                anchors.centerIn: parent
                text: "\u2190"
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 18
            }

            MouseArea {
                id: backMouse
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: browserApp.handleBack()
            }
        }

        Rectangle {
            id: urlField
            anchors.left: backButton.right
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - backButton.width - reloadButton.width - 32
            height: 38
            color: "#2A2A2A"
            border.color: addressInput.activeFocus ? Theme.accentColor : "#44FFFFFF"
            border.width: 1

            // TextInput has no placeholderText property, so draw our own. It is
            // bound to the same safe URL expression to avoid showing undefined.
            Text {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                verticalAlignment: Text.AlignVCenter
                visible: addressInput.text.length === 0
                text: browserApp.addressUrl
                color: "#80FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 14
                elide: Text.ElideRight
            }

            TextInput {
                id: addressInput
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                color: "#FFFFFF"
                selectionColor: Theme.accentColor
                selectedTextColor: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 14
                selectByMouse: true
                text: browserApp.addressUrl
                onTextEdited: browserApp.addressEdited = true
                onAccepted: browserApp.navigate(text)
                Keys.onEscapePressed: {
                    browserApp.addressEdited = false
                    text = browserApp.currentUrl
                    browserApp.focus = true
                }
            }
        }

        Rectangle {
            id: reloadButton
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 38
            height: 38
            color: reloadMouse.pressed ? "#3A3A3A" : "transparent"
            border.color: "#44FFFFFF"
            border.width: 1

            Text {
                anchors.centerIn: parent
                text: browserApp.pageLoading ? "\u2715" : "\u21BB"
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 18
            }

            MouseArea {
                id: reloadMouse
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: browserApp.refresh()
            }
        }
    }
}
