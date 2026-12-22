pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

/*!
  Windows Phone 8.1 style Files hub.

  The "device" pivot browses the user's home folder with breadcrumbs and quick
  access tiles; the "recent" pivot lists the newest files from Downloads and the
  camera roll.  Tap opens a folder or an inline preview, press and hold deletes.
*/
MetroPivotPage {
    id: root

    appTitle: App.tr("filesTitle")
    tabs: [App.tr("filesTabDevice"), App.tr("filesTabRecent")]
    pages: [devicePage, recentPage]

    readonly property bool wideMode: width >= 720
    readonly property real leftPaneWidth: wideMode
                                        ? Math.round(width * 0.45)
                                        : width

    property string homePath: "~"
    property string currentPath: "~"
    property var entries: []
    property var recentFiles: []
    property var quickFolders: []

    property string previewPath: ""
    property string previewName: ""
    property string previewText: ""
    property bool previewIsImage: false
    property bool previewTextOk: false

    property var pendingDelete: null
    property string toastText: ""

    // Structural left column: in split view the folder list is pinned to the
    // left edge and the preview pane starts exactly at this item's right edge.
    Item {
        id: leftPane
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.wideMode ? root.leftPaneWidth : 0
        clip: true
        z: -1
    }

    readonly property var textExtensions: [
        "txt", "md", "json", "py", "qml", "sh", "log", "conf"
    ]
    readonly property var imageExtensions: [
        "png", "jpg", "jpeg", "webp", "gif", "bmp", "svg"
    ]

    function initialize() {
        if (!App.hasSystemLauncher())
            return
        homePath = String(systemLauncher.homeDirectory() || "~")
        rebuildQuickFolders()
        refreshDirectory(homePath)
        refreshRecent()
    }

    function rebuildQuickFolders() {
        quickFolders = [
            { "name": App.tr("filesHome"), "icon": "home",
              "path": homePath },
            { "name": App.tr("filesDownloads"), "icon": "download",
              "path": homePath + "/Downloads" },
            { "name": App.tr("filesMusic"), "icon": "music",
              "path": homePath + "/Music" },
            { "name": App.tr("filesPictures"), "icon": "photos",
              "path": homePath + "/Pictures" },
            { "name": App.tr("filesDocuments"), "icon": "file",
              "path": homePath + "/Documents" }
        ]
    }

    function refreshDirectory(path) {
        if (path !== undefined && path !== null && String(path).length > 0)
            currentPath = String(path)
        if (!App.hasSystemLauncher()) {
            entries = []
            return
        }
        entries = systemLauncher.listDirectory(currentPath) || []
    }

    function recentStamp(value) {
        var parts = String(value || "").split(" ")
        var date = String(parts[0] || "").split(".")
        var clock = String(parts[1] || "00:00").split(":")
        if (date.length < 3)
            return 0
        return new Date(Number(date[2]), Number(date[1]) - 1,
                        Number(date[0]), Number(clock[0] || 0),
                        Number(clock[1] || 0)).getTime()
    }

    function refreshRecent() {
        if (!App.hasSystemLauncher()) {
            recentFiles = []
            return
        }
        var folders = [homePath + "/Downloads",
                       homePath + "/Pictures/Camera Roll"]
        var result = []
        for (var f = 0; f < folders.length; ++f) {
            var items = systemLauncher.listDirectory(folders[f]) || []
            for (var i = 0; i < items.length; ++i) {
                if (!items[i].isDir)
                    result.push(items[i])
            }
        }
        result.sort(function(a, b) {
            return recentStamp(b.modified) - recentStamp(a.modified)
        })
        recentFiles = result.slice(0, 48)
    }

    function displayPath(path) {
        var value = String(path || "")
        if (homePath.length > 0 && value.indexOf(homePath) === 0) {
            var rest = value.slice(homePath.length)
            return rest.length === 0 ? "~" : "~" + rest
        }
        return value.length > 0 ? value : "~"
    }

    function parentPath(path) {
        var value = String(path || "").replace(/\/+$/, "")
        if (value.length === 0 || value === "/" || value === homePath)
            return homePath
        var index = value.lastIndexOf("/")
        if (index <= 0)
            return "/"
        return value.slice(0, index)
    }

    function openEntry(entry) {
        if (entry.isDir)
            refreshDirectory(entry.path)
        else
            previewFile(entry)
    }

    function previewFile(entry) {
        var ext = String(entry.ext || "").toLowerCase()
        previewPath = String(entry.path || "")
        previewName = String(entry.name || "")
        previewIsImage = imageExtensions.indexOf(ext) >= 0
        previewTextOk = textExtensions.indexOf(ext) >= 0
        previewText = previewIsImage || !previewTextOk
                ? "" : (App.hasSystemLauncher()
                        ? (systemLauncher.readTextFile(previewPath) || "")
                        : "")
        preview.previewOpen = true
    }

    function closePreview() {
        preview.previewOpen = false
        previewPath = ""
        previewName = ""
        previewText = ""
        previewIsImage = false
        previewTextOk = false
    }

    function requestDelete(entry) {
        if (!entry)
            return
        pendingDelete = entry
        deleteDialog.visible = true
    }

    function confirmDelete() {
        if (!pendingDelete || !App.hasSystemLauncher()) {
            deleteDialog.visible = false
            return
        }
        var target = String(pendingDelete.path || "")
        if (systemLauncher.deletePath(target)) {
            deleteDialog.visible = false
            pendingDelete = null
            refreshDirectory(currentPath)
            refreshRecent()
            showToast(App.tr("filesDeleted"))
        } else {
            deleteDialog.visible = false
            showToast(App.tr("filesDeleteFailed"))
        }
    }

    function openNewFolder() {
        newFolderField.text = ""
        newFolderDialog.visible = true
        Qt.callLater(function() { newFolderField.forceActiveFocus() })
    }

    function createFolder() {
        var name = String(newFolderField.text || "").trim()
        if (name.length === 0 || !App.hasSystemLauncher())
            return
        if (systemLauncher.createFolder(currentPath, name)) {
            newFolderDialog.visible = false
            refreshDirectory(currentPath)
            showToast(App.tr("filesFolderCreated"))
        } else {
            showToast(App.tr("filesFolderFailed"))
        }
    }

    function showToast(message) {
        toastText = String(message || "")
        toastTimer.restart()
    }

    // Back goes one level up: dialog -> preview -> parent folder. Once the
    // device view sits on the home folder, there is nowhere left to go, so
    // handleBack must report false and let the shell close the app.
    function handleBack() {
        if (newFolderDialog.visible) {
            newFolderDialog.visible = false
            return true
        }
        if (deleteDialog.visible) {
            deleteDialog.visible = false
            pendingDelete = null
            return true
        }
        if (!wideMode && preview.previewOpen) {
            closePreview()
            return true
        }
        var here = String(currentPath || "")
        var rootPath = String(homePath || "")
        if (here.length > 0 && here !== rootPath) {
            refreshDirectory(parentPath(here))
            return true
        }
        return false
    }

    Component.onCompleted: initialize()
    onVisibleChanged: {
        if (visible) {
            initialize()
            refreshRecent()
        }
    }

    Timer {
        id: toastTimer
        interval: 1800
        onTriggered: root.toastText = ""
    }

    // ---------------------------------------------------------------- device
    Component {
        id: devicePage

        Item {
            id: deviceRoot
            clip: true

            Column {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.leftMargin: 20
                anchors.rightMargin: 12
                width: (root.wideMode ? root.leftPaneWidth : parent.width) - 32
                spacing: 8
                clip: true

                // Breadcrumb path and the new-folder button on one line.
                Rectangle {
                    id: pathBar
                    width: parent.width
                    height: 40
                    color: "#14FFFFFF"

                    Rectangle {
                        id: backButton
                        anchors.left: parent.left
                        anchors.leftMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: 34
                        height: 32
                        visible: root.currentPath !== root.homePath
                        color: "#25FFFFFF"

                        MetroIcon {
                            anchors.centerIn: parent
                            name: "back"
                            color: "#FFFFFF"
                            size: 26
                            y: -2
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.refreshDirectory(
                                           root.parentPath(root.currentPath))
                        }
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: backButton.visible ? 46 : 8
                        anchors.right: addFolderBtn.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.displayPath(root.currentPath)
                        color: "#FFFFFF"
                        elide: Text.ElideMiddle
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                    }

                    Rectangle {
                        id: addFolderBtn
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: 40
                        height: 40
                        color: Theme.accentColor

                        Text {
                            anchors.centerIn: parent
                            text: "+"
                            color: "#FFFFFF"
                            font.pixelSize: 24
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openNewFolder()
                        }
                    }
                }

                // WP8.1 quick-access tiles for the user's special folders.
                Grid {
                    id: quickGrid
                    width: parent.width
                    columns: 2
                    columnSpacing: 8
                    rowSpacing: 8
                    visible: root.currentPath === root.homePath

                    Repeater {
                        model: root.quickFolders

                        delegate: Rectangle {
                            required property var modelData

                            width: (quickGrid.width - quickGrid.columnSpacing) / 2
                            height: 64
                            color: "#1CFFFFFF"

                            Column {
                                anchors.centerIn: parent
                                spacing: 2

                                MetroIcon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    name: modelData.icon
                                    color: "#FFFFFF"
                                    size: 24
                                }

                                Text {
                                    width: parent.parent.width - 12
                                    text: modelData.name
                                    color: "#D9FFFFFF"
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.refreshDirectory(modelData.path)
                            }
                        }
                    }
                }

                ListView {
                    id: entryList
                    width: parent.width
                    height: parent.height - y
                    model: root.entries
                    clip: true
                    spacing: 2
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        id: entryRow
                        required property int index
                        required property var modelData

                        width: entryList.width
                        height: 62
                        color: index % 2 === 0 ? "#0AFFFFFF" : "transparent"

                        Rectangle {
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: 40
                            height: 40
                            color: "#18FFFFFF"

                            MetroIcon {
                                anchors.centerIn: parent
                                name: entryRow.modelData.isDir ? "folder" : "file"
                                color: entryRow.modelData.isDir
                                       ? Theme.accentColor : "#CCFFFFFF"
                                size: 22
                            }
                        }

                        Column {
                            anchors.left: parent.left
                            anchors.leftMargin: 58
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3

                            Text {
                                width: parent.width
                                text: entryRow.modelData.name
                                color: "#FFFFFF"
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: 15
                            }

                            Text {
                                width: parent.width
                                text: entryRow.modelData.isDir
                                      ? App.tr("filesTabDevice")
                                      : entryRow.modelData.sizeText
                                        + "  ·  " + entryRow.modelData.modified
                                color: "#88FFFFFF"
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            property bool held: false

                            onPressAndHold: {
                                held = true
                                root.requestDelete(entryRow.modelData)
                            }

                            onClicked: {
                                if (held) {
                                    held = false
                                    return
                                }
                                root.openEntry(entryRow.modelData)
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 40
                        visible: root.entries.length === 0
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: App.tr("filesEmpty")
                        color: "#88FFFFFF"
                        font.family: Theme.fontFamilyLight
                        font.pixelSize: 17
                    }
                }
            }
        }
    }

    // ---------------------------------------------------------------- recent
    Component {
        id: recentPage

        Item {
            clip: true

            ListView {
                id: recentList
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.leftMargin: 20
                anchors.rightMargin: 12
                width: (root.wideMode ? root.leftPaneWidth : parent.width) - 32
                model: root.recentFiles
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: recentRow
                    required property int index
                    required property var modelData

                    width: recentList.width
                    height: 66
                    color: index % 2 === 0 ? "#0AFFFFFF" : "transparent"

                    Rectangle {
                        anchors.left: parent.left
                        anchors.leftMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 40
                        height: 40
                        color: "#18FFFFFF"

                        MetroIcon {
                            anchors.centerIn: parent
                            name: "file"
                            color: "#CCFFFFFF"
                            size: 22
                        }
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.leftMargin: 58
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3

                        Text {
                            width: parent.width
                            text: recentRow.modelData.name
                            color: "#FFFFFF"
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: 15
                        }

                        Text {
                            width: parent.width
                            text: recentRow.modelData.modified + "  ·  "
                                  + recentRow.modelData.sizeText
                            color: "#88FFFFFF"
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        property bool held: false

                        onPressAndHold: {
                            held = true
                            root.requestDelete(recentRow.modelData)
                        }

                        onClicked: {
                            if (held) {
                                held = false
                                return
                            }
                            root.previewFile(recentRow.modelData)
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 40
                    visible: root.recentFiles.length === 0
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: App.tr("filesRecentEmpty")
                    color: "#88FFFFFF"
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 17
                }
            }
        }
    }

    // --------------------------------------------------------------- preview
    Rectangle {
        id: preview
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: leftPane.right
        anchors.right: parent.right
        z: 210
        property bool shown: root.wideMode ? true : previewOpen
        opacity: shown ? 1.0 : 0.0
        visible: opacity > 0.01
        property real turnAngle: shown ? 0.0 : 55.0
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on turnAngle { NumberAnimation { duration: 260; easing.type: Easing.OutExpo } }
        transform: Rotation {
            origin.x: 0; origin.y: preview.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: root.wideMode ? 0 : preview.turnAngle
        }
        clip: true
        color: "#0A0A0A"
        border.width: root.wideMode ? 1 : 0
        border.color: "#333333"

        property bool previewOpen: false

        Text {
            anchors.centerIn: parent
            visible: root.wideMode && !preview.previewOpen
            text: App.tr("filesPreviewUnavailable")
            color: "#66FFFFFF"
            font.family: Theme.fontFamilyLight
            font.pixelSize: 18
        }

        Rectangle {
            id: previewHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 54
            color: "#D9000000"

            Row {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 10

                Rectangle {
                    width: 38
                    height: 38
                    radius: 19
                    color: "#26000000"
                    border.width: 1
                    border.color: "#55FFFFFF"
                    visible: !root.wideMode

                    MetroIcon {
                        anchors.centerIn: parent
                        name: "back"
                        color: "#FFFFFF"
                        size: 28
                        y: -2
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closePreview()
                    }
                }

                Text {
                    width: parent.width - (root.wideMode ? 0 : 48)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.previewName
                    color: "#FFFFFF"
                    elide: Text.ElideMiddle
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 17
                }
            }
        }

        Image {
            anchors.top: previewHeader.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 12
            visible: root.previewIsImage
            source: root.previewPath.length > 0
                    ? "file://" + root.previewPath : ""
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: false
        }

        Flickable {
            id: previewFlick
            anchors.top: previewHeader.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 16
            visible: !root.previewIsImage && root.previewTextOk
            clip: true
            contentWidth: width
            contentHeight: previewTextItem.height
            boundsBehavior: Flickable.StopAtBounds

            Text {
                id: previewTextItem
                width: previewFlick.width
                text: root.previewText
                color: "#E6FFFFFF"
                wrapMode: Text.WrapAnywhere
                font.family: "monospace"
                font.pixelSize: 12
            }
        }

        Text {
            anchors.centerIn: parent
            width: parent.width - 64
            visible: !root.previewIsImage && !root.previewTextOk
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: App.tr("filesPreviewUnavailable")
            color: "#88FFFFFF"
            font.family: Theme.fontFamilyLight
            font.pixelSize: 18
        }
    }

    // ---------------------------------------------------------- new folder
    Rectangle {
        id: newFolderDialog
        anchors.fill: parent
        z: 230
        visible: false
        color: "#99000000"

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 380)
            height: 190
            color: "#FF1F1F1F"
            border.width: 1
            border.color: "#33FFFFFF"

            Text {
                anchors.top: parent.top
                anchors.topMargin: 16
                anchors.left: parent.left
                anchors.leftMargin: 18
                text: App.tr("filesNewFolder")
                color: "#FFFFFF"
                font.family: Theme.fontFamilyLight
                font.pixelSize: 22
            }

            TextField {
                id: newFolderField
                anchors.top: parent.top
                anchors.topMargin: 56
                anchors.left: parent.left
                anchors.leftMargin: 18
                anchors.right: parent.right
                anchors.rightMargin: 18
                height: 40
                placeholderText: App.tr("filesFolderName")
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 14
                selectByMouse: true
                background: Rectangle {
                    color: "#25FFFFFF"
                    border.width: 1
                    border.color: "#44FFFFFF"
                }
                onAccepted: root.createFolder()
            }

            Row {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 18
                spacing: 10

                Rectangle {
                    width: 96
                    height: 38
                    color: "#2AFFFFFF"

                    Text {
                        anchors.centerIn: parent
                        text: App.tr("cancel")
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: newFolderDialog.visible = false
                    }
                }

                Rectangle {
                    width: 96
                    height: 38
                    color: Theme.accentColor

                    Text {
                        anchors.centerIn: parent
                        text: App.tr("filesCreate")
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.createFolder()
                    }
                }
            }
        }
    }

    // --------------------------------------------------------- delete dialog
    Rectangle {
        id: deleteDialog
        anchors.fill: parent
        z: 235
        visible: false
        color: "#99000000"

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 380)
            height: 176
            color: "#FF1F1F1F"
            border.width: 1
            border.color: "#33FFFFFF"

            Text {
                anchors.top: parent.top
                anchors.topMargin: 16
                anchors.left: parent.left
                anchors.leftMargin: 18
                text: App.tr("filesDeleteTitle")
                color: "#FFFFFF"
                font.family: Theme.fontFamilyLight
                font.pixelSize: 22
            }

            Text {
                anchors.top: parent.top
                anchors.topMargin: 54
                anchors.left: parent.left
                anchors.leftMargin: 18
                anchors.right: parent.right
                anchors.rightMargin: 18
                text: App.tr("filesDeleteMessage").replace(
                          "{name}", root.pendingDelete
                          ? String(root.pendingDelete.name) : "")
                color: "#D9FFFFFF"
                wrapMode: Text.WordWrap
                font.family: Theme.fontFamily
                font.pixelSize: 14
            }

            Row {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 18
                spacing: 10

                Rectangle {
                    width: 96
                    height: 38
                    color: "#2AFFFFFF"

                    Text {
                        anchors.centerIn: parent
                        text: App.tr("cancel")
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            deleteDialog.visible = false
                            root.pendingDelete = null
                        }
                    }
                }

                Rectangle {
                    width: 96
                    height: 38
                    color: "#C62828"

                    Text {
                        anchors.centerIn: parent
                        text: App.tr("delete")
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.confirmDelete()
                    }
                }
            }
        }
    }

    // ----------------------------------------------------------------- toast
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 18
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
