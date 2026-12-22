pragma ComponentBehavior: Bound
import QtQuick

/*!
  Windows Phone 8.1 style Photos hub.

  Two pivot tabs show the camera roll as a dense square thumbnail grid and the
  albums as a preview list.  Tapping a picture opens a full-screen viewer with
  the WP8.1 lock screen / Start background actions.
*/
MetroPivotPage {
    id: root

    appTitle: App.tr("photosTitle")
    tabs: [App.tr("photosTabAll"), App.tr("photosTabAlbums")]
    pages: [allPhotosPage, albumsPage]

    property var photos: []
    property var albums: []
    property string viewerUrl: ""
    property string viewerName: ""
    property int viewerIndex: -1
    property string toastText: ""

    // Photo editor (draw + crop)
    property bool editMode: false
    property string editTool: "draw"
    property color brushColor: Theme.accentColor
    property var strokes: []
    property var currentStroke: { "color": "#FFFFFF", "width": 4, "points": [] }
    property string cropRatio: "free"
    property real cropX: 0
    property real cropY: 0
    property real cropW: 0
    property real cropH: 0

    // Authentic WP8.1 AppBar action: round 40px outline with a single-line
    // caption centred underneath.
    component AppBarButton: Column {
        id: appBarButton

        property string icon: ""
        property string label: ""
        property bool checked: false
        property Component iconComponent: null
        signal activated()

        width: 68
        spacing: 4

        TapHandler {
            onTapped: appBarButton.activated()
        }

        Rectangle {
            width: 40
            height: 40
            radius: 20
            anchors.horizontalCenter: parent.horizontalCenter
            color: appBarButton.checked ? Theme.accentColor : "#26000000"
            border.width: 2
            border.color: "#FFFFFF"

            Item {
                id: iconHost
                anchors.centerIn: parent
                width: 40
                height: 40

                MetroIcon {
                    anchors.centerIn: parent
                    visible: appBarButton.iconComponent === null
                            && appBarButton.icon.length > 0
                    name: appBarButton.icon
                    color: "#FFFFFF"
                    size: 20
                }

                Loader {
                    anchors.centerIn: parent
                    sourceComponent: appBarButton.iconComponent
                }
            }
        }

        Text {
            width: parent.width
            text: appBarButton.label
            color: "#FFFFFF"
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            maximumLineCount: 1
            font.family: Theme.fontFamily
            font.pixelSize: 11
        }
    }

    // Strict WP8.1 Metro padlock drawn as vectors: a white arched shackle over
    // a solid white body with a black keyhole.
    component MetroLockIcon: Item {
        width: 18
        height: 18

        Rectangle {
            x: 3
            y: 0
            width: 12
            height: 12
            radius: 6
            color: "transparent"
            border.width: 2
            border.color: "#FFFFFF"
        }

        Rectangle {
            x: 2
            y: 8
            width: 14
            height: 10
            color: "#FFFFFF"

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 3
                width: 3
                height: 4
                radius: 1.5
                color: "#000000"
            }
        }
    }

    // Refresh from the Python pictures library.  The backend also generates
    // three demo wallpapers when ~/Pictures is empty or does not exist.
    function refreshLibrary() {
        var items = []
        if (App.hasSystemLauncher())
            items = systemLauncher.scanPicturesLibrary() || []
        photos = items
        rebuildAlbums()
        if (viewerIndex >= photos.length)
            closeViewer()
    }

    function rebuildAlbums() {
        var order = []
        var map = {}
        for (let i = 0; i < photos.length; ++i) {
            const picture = photos[i]
            const key = String(picture.album || "Camera Roll")
            if (map[key] === undefined) {
                map[key] = {
                    "name": key,
                    "count": 0,
                    "cover": picture.url,
                    "index": i
                }
                order.push(key)
            }
            map[key].count += 1
        }
        var groups = []
        for (let j = 0; j < order.length; ++j)
            groups.push(map[order[j]])
        albums = groups
    }

    function openViewer(index) {
        if (index < 0 || index >= photos.length)
            return
        var picture = photos[index]
        viewerIndex = index
        viewerUrl = String(picture.url || "")
        viewerName = String(picture.name || "")
        viewer.shown = true
    }

    function closeViewer() {
        closeEditor()
        viewer.shown = false
    }

    // The system Back key first leaves the editor, then the full-screen viewer.
    function handleBack() {
        if (editMode) {
            closeEditor()
            return true
        }
        if (viewer.visible) {
            closeViewer()
            return true
        }
        return false
    }

    function showToast(message) {
        toastText = message
        toastTimer.restart()
    }

    function setAsLockScreen() {
        if (viewerUrl.length === 0)
            return
        App.lockScreenWallpaperPath = viewerUrl
        App.saveState()
        showToast(App.tr("photosApplied"))
    }

    function setAsStartBackground() {
        if (viewerUrl.length === 0)
            return
        App.startBackgroundEnabled = true
        App.startWallpaperPath = viewerUrl
        App.saveState()
        showToast(App.tr("photosApplied"))
    }

    // ------------------------------------------------------ delete / edit
    function deleteCurrentPhoto() {
        if (viewerIndex < 0 || viewerIndex >= photos.length)
            return
        var picture = photos[viewerIndex]
        var path = String(picture.path || "")
        if (path.length === 0 || !App.hasSystemLauncher())
            return
        if (systemLauncher.deletePath(path)) {
            closeEditor()
            closeViewer()
            refreshLibrary()
        } else {
            showToast(App.tr("photosSaveFailed"))
        }
    }

    function startEditing() {
        if (!viewer.visible)
            return
        editMode = true
        editTool = "draw"
        strokes = []
        currentStroke = { "color": brushColor, "width": 4, "points": [] }
        brushColor = Theme.accentColor
        editor.visible = true
        Qt.callLater(root.resetCrop)
    }

    function stopEditing() {
        editMode = false
        editor.visible = false
        strokes = []
        currentStroke = { "color": brushColor, "width": 4, "points": [] }
        drawCanvas.requestPaint()
    }

    function closeEditor() {
        if (editMode || editor.visible)
            stopEditing()
    }

    function resetCrop() {
        if (!editStage || editStage.width <= 0 || editStage.height <= 0)
            return
        cropX = 0
        cropY = 0
        cropW = editStage.width
        cropH = editStage.height
        cropRatio = "free"
    }

    function cropAspect() {
        if (cropRatio === "1:1")
            return 1
        if (cropRatio === "16:9")
            return 16 / 9
        if (cropRatio === "4:3")
            return 4 / 3
        return 0
    }

    function applyCropRatio(name) {
        cropRatio = name
        var aspect = cropAspect()
        if (aspect <= 0 || !editStage || editStage.width <= 0)
            return
        var stageW = editStage.width
        var stageH = editStage.height
        var w = stageW
        var h = w / aspect
        if (h > stageH) {
            h = stageH
            w = h * aspect
        }
        cropW = w
        cropH = h
        cropX = (stageW - w) / 2
        cropY = (stageH - h) / 2
    }

    function moveCrop(startX, startY, dx, dy) {
        cropX = Math.max(0, Math.min(editStage.width - cropW, startX + dx))
        cropY = Math.max(0, Math.min(editStage.height - cropH, startY + dy))
    }

    function resizeCrop(corner, sx, sy, sw, sh, dx, dy) {
        var minSize = 48
        var left = sx
        var top = sy
        var right = sx + sw
        var bottom = sy + sh
        if (corner.indexOf("l") >= 0)
            left = Math.min(Math.max(0, sx + dx), right - minSize)
        if (corner.indexOf("r") >= 0)
            right = Math.max(Math.min(editStage.width, sx + sw + dx),
                             left + minSize)
        if (corner.indexOf("t") >= 0)
            top = Math.min(Math.max(0, sy + dy), bottom - minSize)
        if (corner.indexOf("b") >= 0)
            bottom = Math.max(Math.min(editStage.height, sy + sh + dy),
                              top + minSize)
        cropX = left
        cropY = top
        cropW = right - left
        cropH = bottom - top
    }

    function saveEditedPhoto() {
        if (!editMode || !App.hasSystemLauncher())
            return
        var stageW = Math.round(editStage.width)
        var stageH = Math.round(editStage.height)
        var x = Math.round(cropX)
        var y = Math.round(cropY)
        var w = Math.round(cropW)
        var h = Math.round(cropH)
        if (stageW <= 0 || stageH <= 0 || w < 2 || h < 2)
            return

        var destination = systemLauncher.getNewPhotoPath()
        var temporary = destination + ".edit.png"
        cropOverlay.visible = false
        editStage.grabToImage(function(result) {
            var saved = result && result.saveToFile(temporary)
            var ok = saved && systemLauncher.saveCroppedImage(
                    temporary, destination, x, y, w, h)
            if (saved)
                systemLauncher.deletePath(temporary)
            cropOverlay.visible = root.editMode
                    && root.editTool === "crop"
            if (ok) {
                root.stopEditing()
                root.refreshLibrary()
                root.viewerUrl = "file://" + destination
                root.viewerName = String(destination).split("/").pop()
                for (var p = 0; p < root.photos.length; ++p) {
                    if (String(root.photos[p].path) === String(destination)) {
                        root.viewerIndex = p
                        root.viewerName = String(root.photos[p].name || "")
                        break
                    }
                }
                root.showToast(App.tr("photosEditSaved"))
            } else {
                root.showToast(App.tr("photosSaveFailed"))
            }
        }, Qt.size(stageW, stageH))
    }

    Component.onCompleted: refreshLibrary()
    onVisibleChanged: {
        if (visible)
            refreshLibrary()
    }

    Timer {
        id: toastTimer
        interval: 1900
        onTriggered: root.toastText = ""
    }

    // ------------------------------------------------------------ all photos
    Component {
        id: allPhotosPage

        Item {
            GridView {
                anchors.fill: parent
                anchors.margins: 4
                cellWidth: width / 3
                cellHeight: cellWidth
                clip: true
                model: root.photos
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: photoCell
                    required property int index
                    required property var modelData

                    width: GridView.view.cellWidth
                    height: GridView.view.cellHeight

                    Image {
                        anchors.fill: parent
                        anchors.margins: 2
                        source: photoCell.modelData.url
                        sourceSize.width: 256
                        sourceSize.height: 256
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        color: "#18FFFFFF"
                        border.width: 1
                        border.color: "#22FFFFFF"
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openViewer(photoCell.index)
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                width: parent.width - 64
                visible: root.photos.length === 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: App.tr("photosEmpty")
                color: "#88FFFFFF"
                font.family: Theme.fontFamilyLight
                font.pixelSize: 18
            }
        }
    }

    // --------------------------------------------------------------- albums
    Component {
        id: albumsPage

        ListView {
            id: albumList
            anchors.fill: parent
            anchors.margins: 12
            spacing: 6
            clip: true
            model: root.albums
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                id: albumRow
                required property var modelData

                width: albumList.width
                height: 96
                color: "#14FFFFFF"

                Image {
                    id: albumCover
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.margins: 4
                    width: height
                    source: albumRow.modelData.cover
                    sourceSize.width: 192
                    sourceSize.height: 192
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }

                Column {
                    anchors.left: albumCover.right
                    anchors.leftMargin: 14
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Text {
                        width: parent.width
                        text: albumRow.modelData.name
                        color: "#FFFFFF"
                        elide: Text.ElideRight
                        font.family: Theme.fontFamilyLight
                        font.pixelSize: 24
                        font.weight: Font.Light
                    }

                    Text {
                        width: parent.width
                        text: albumRow.modelData.count + " " + App.tr("photosItems")
                        color: "#99FFFFFF"
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                    }
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    height: 28
                    color: "transparent"

                    MetroIcon {
                        anchors.centerIn: parent
                        name: "forward"
                        color: "#88FFFFFF"
                        size: 30
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openViewer(albumRow.modelData.index)
                }
            }

            Text {
                anchors.centerIn: parent
                width: parent.width - 40
                visible: root.albums.length === 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: App.tr("photosEmpty")
                color: "#88FFFFFF"
                font.family: Theme.fontFamilyLight
                font.pixelSize: 18
            }
        }
    }

    // ------------------------------------------------------- full-screen viewer
    Rectangle {
        id: viewer
        anchors.fill: parent
        z: 100
        property bool shown: false
        opacity: shown ? 1.0 : 0.0
        visible: opacity > 0.01
        property real turnAngle: shown ? 0.0 : 55.0
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on turnAngle { NumberAnimation { duration: 260; easing.type: Easing.OutExpo } }
        transform: Rotation {
            origin.x: 0; origin.y: viewer.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: viewer.turnAngle
        }
        color: "#000000"

        // WP8.1 viewer header: Back on the left and Delete on the right share
        // the same 40px height and vertical axis.
        Rectangle {
            id: headerBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 48
            color: "#D9000000"

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: "#22FFFFFF"
            }

            Rectangle {
                id: backButton
                width: 40
                height: 40
                radius: 20
                anchors.left: parent.left
                anchors.leftMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                color: "#26000000"
                border.width: 1
                border.color: "#44FFFFFF"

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
                    onClicked: root.closeViewer()
                }
            }

            Text {
                anchors.left: backButton.right
                anchors.right: deleteButton.left
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: root.viewerName
                color: "#D9FFFFFF"
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                font.family: Theme.fontFamilyLight
                font.pixelSize: 16
            }

            Rectangle {
                id: deleteButton
                width: 40
                height: 40
                radius: 20
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                color: "#26000000"
                border.width: 1
                border.color: "#44FFFFFF"

                MetroIcon {
                    anchors.centerIn: parent
                    name: "trash"
                    color: "#FFFFFF"
                    size: 18
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.deleteCurrentPhoto()
                }
            }
        }

        Image {
            anchors.top: headerBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: actionBar.top
            source: root.viewerUrl
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: false
        }

        // WP8.1 style bottom action bar with round buttons and labels.
        Rectangle {
            id: actionBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 116
            color: "#D9000000"
            border.width: 0

            Rectangle {
                anchors.top: parent.top
                width: parent.width
                height: 1
                color: "#22FFFFFF"
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                spacing: 16

                AppBarButton {
                    label: App.tr("photosSetLock")
                    iconComponent: Component {
                        MetroLockIcon {}
                    }
                    onActivated: root.setAsLockScreen()
                }

                AppBarButton {
                    icon: "grid"
                    label: App.tr("photosSetStart")
                    onActivated: root.setAsStartBackground()
                }

                // WP8.1 style edit action.
                AppBarButton {
                    icon: "edit"
                    label: App.tr("edit")
                    onActivated: root.startEditing()
                }
            }
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: actionBar.top
            anchors.bottomMargin: 18
            width: root.toastText.length > 0 ? toast.implicitWidth + 32 : 0
            height: 36
            radius: 18
            color: Theme.accentColor
            visible: opacity > 0
            opacity: root.toastText.length > 0 ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 180 } }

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

    // ------------------------------------------------------------ photo editor
    Rectangle {
        id: editor
        anchors.fill: parent
        z: 120
        visible: false
        color: "#000000"

        Rectangle {
            id: editTopBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 60
            color: "#D9000000"

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: "#22FFFFFF"
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Rectangle {
                    width: 40
                    height: 40
                    radius: 20
                    color: "#26000000"
                    border.width: 2
                    border.color: "#FFFFFF"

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
                        onClicked: root.closeEditor()
                    }
                }
            }
        }

        Item {
            id: editStage
            anchors.top: editTopBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: editBottomBar.top
            clip: true

            Rectangle {
                anchors.fill: parent
                color: "#000000"
            }

            Image {
                anchors.fill: parent
                source: root.viewerUrl
                fillMode: Image.PreserveAspectFit
                asynchronous: false
                cache: false
            }

            Canvas {
                id: drawCanvas
                anchors.fill: parent

                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.lineCap = "round"
                    ctx.lineJoin = "round"

                    function paintStroke(stroke) {
                        if (!stroke || !stroke.points
                                || stroke.points.length === 0)
                            return
                        ctx.strokeStyle = stroke.color || "#FFFFFF"
                        ctx.fillStyle = stroke.color || "#FFFFFF"
                        ctx.lineWidth = stroke.width || 4
                        var points = stroke.points
                        if (points.length === 1) {
                            ctx.beginPath()
                            ctx.arc(points[0].x, points[0].y,
                                    (stroke.width || 4) / 2, 0,
                                    Math.PI * 2)
                            ctx.fill()
                            return
                        }
                        ctx.beginPath()
                        ctx.moveTo(points[0].x, points[0].y)
                        for (var i = 1; i < points.length; ++i)
                            ctx.lineTo(points[i].x, points[i].y)
                        ctx.stroke()
                    }

                    for (var s = 0; s < root.strokes.length; ++s)
                        paintStroke(root.strokes[s])
                    paintStroke(root.currentStroke)
                }
            }

            MouseArea {
                id: drawArea
                anchors.fill: parent
                enabled: root.editMode && root.editTool === "draw"
                cursorShape: Qt.CrossCursor

                onPressed: function(mouse) {
                    var p = mapToItem(drawCanvas, mouse.x, mouse.y)
                    root.currentStroke = {
                        "color": String(root.brushColor),
                        "width": 4,
                        "points": [{ "x": p.x, "y": p.y }]
                    }
                    drawCanvas.requestPaint()
                }

                onPositionChanged: function(mouse) {
                    if (!pressed)
                        return
                    var p = mapToItem(drawCanvas, mouse.x, mouse.y)
                    var points = root.currentStroke.points.slice()
                    points.push({ "x": p.x, "y": p.y })
                    root.currentStroke.points = points
                    drawCanvas.requestPaint()
                }

                onReleased: {
                    if (root.currentStroke.points.length > 0) {
                        root.strokes = root.strokes.concat(
                                    [root.currentStroke])
                    }
                    root.currentStroke = {
                        "color": String(root.brushColor),
                        "width": 4,
                        "points": []
                    }
                    drawCanvas.requestPaint()
                }
            }
        }

        // Crop frame lives outside the grabbed stage so the handles and the
        // dimmed area never end up in the saved picture.
        Item {
            id: cropOverlay
            anchors.fill: editStage
            visible: root.editMode && root.editTool === "crop"
            z: 20

            Rectangle {
                x: 0
                y: 0
                width: parent.width
                height: Math.max(0, root.cropY)
                color: "#99000000"
            }

            Rectangle {
                x: 0
                y: root.cropY + root.cropH
                width: parent.width
                height: Math.max(0, parent.height - root.cropY - root.cropH)
                color: "#99000000"
            }

            Rectangle {
                x: 0
                y: root.cropY
                width: Math.max(0, root.cropX)
                height: root.cropH
                color: "#99000000"
            }

            Rectangle {
                x: root.cropX + root.cropW
                y: root.cropY
                width: Math.max(0, parent.width - root.cropX - root.cropW)
                height: root.cropH
                color: "#99000000"
            }

            Rectangle {
                id: cropFrame
                x: root.cropX
                y: root.cropY
                width: root.cropW
                height: root.cropH
                color: "transparent"
                border.width: 2
                border.color: "#FFFFFF"

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.SizeAllCursor
                    property real startStageX: 0
                    property real startStageY: 0
                    property real startCropX: 0
                    property real startCropY: 0

                    onPressed: function(mouse) {
                        var p = mapToItem(editStage, mouse.x, mouse.y)
                        startStageX = p.x
                        startStageY = p.y
                        startCropX = root.cropX
                        startCropY = root.cropY
                    }

                    onPositionChanged: function(mouse) {
                        if (!pressed)
                            return
                        var p = mapToItem(editStage, mouse.x, mouse.y)
                        root.moveCrop(startCropX, startCropY,
                                      p.x - startStageX, p.y - startStageY)
                    }
                }

                Repeater {
                    model: ["tl", "tr", "bl", "br",
                            "left", "right", "top", "bottom"]

                    delegate: Rectangle {
                        required property string modelData

                        width: 22
                        height: 22
                        radius: 11
                        color: "#FFFFFF"
                        border.width: 2
                        border.color: Theme.accentColor
                        z: 5

                        x: modelData.indexOf("l") >= 0 ? -11
                           : modelData.indexOf("r") >= 0 ? cropFrame.width - 11
                           : cropFrame.width / 2 - 11
                        y: modelData.indexOf("t") >= 0 ? -11
                           : modelData.indexOf("b") >= 0 ? cropFrame.height - 11
                           : cropFrame.height / 2 - 11

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: parent.modelData === "left"
                                    || parent.modelData === "right"
                                    ? Qt.SizeHorCursor
                                    : parent.modelData === "top"
                                      || parent.modelData === "bottom"
                                      ? Qt.SizeVerCursor : Qt.SizeFDiagCursor
                            property real startStageX: 0
                            property real startStageY: 0
                            property real startX: 0
                            property real startY: 0
                            property real startW: 0
                            property real startH: 0

                            onPressed: function(mouse) {
                                var p = mapToItem(editStage,
                                                  mouse.x, mouse.y)
                                startStageX = p.x
                                startStageY = p.y
                                startX = root.cropX
                                startY = root.cropY
                                startW = root.cropW
                                startH = root.cropH
                            }

                            onPositionChanged: function(mouse) {
                                if (!pressed)
                                    return
                                var p = mapToItem(editStage,
                                                  mouse.x, mouse.y)
                                root.resizeCrop(parent.modelData,
                                                startX, startY,
                                                startW, startH,
                                                p.x - startStageX,
                                                p.y - startStageY)
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            id: editBottomBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 132
            color: "#D9000000"

            Rectangle {
                anchors.top: parent.top
                width: parent.width
                height: 1
                color: "#22FFFFFF"
            }

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 8
                spacing: 8

                Item {
                    width: parent.width
                    height: 40

                    // Brush colours shown while the draw tool is active.
                    Row {
                        anchors.centerIn: parent
                        visible: root.editTool === "draw"
                        spacing: 12

                        Repeater {
                            model: [Theme.accentColor, "#E53935",
                                    "#FDD835", "#FFFFFF", "#000000"]

                            delegate: Rectangle {
                                required property var modelData

                                width: 38
                                height: 38
                                radius: 19
                                color: modelData
                                border.width: root.brushColor === modelData ? 4 : 1
                                border.color: root.brushColor === modelData
                                        ? "#FFFFFF" : "#66FFFFFF"

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.brushColor = modelData
                                }
                            }
                        }
                    }

                    // Crop aspect ratios shown while the crop tool is active.
                    Row {
                        anchors.centerIn: parent
                        visible: root.editTool === "crop"
                        spacing: 8

                        Repeater {
                            model: ["free", "1:1", "16:9", "4:3"]

                            delegate: Rectangle {
                                required property string modelData

                                width: modelData === "free" ? 96 : 70
                                height: 40
                                color: root.cropRatio === modelData
                                       ? Theme.accentColor : "#25FFFFFF"

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData === "free"
                                          ? App.tr("free") : modelData
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.applyCropRatio(modelData)
                                }
                            }
                        }
                    }
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 16

                    AppBarButton {
                        icon: "draw"
                        label: App.tr("draw")
                        checked: root.editTool === "draw"
                        onActivated: root.editTool = "draw"
                    }

                    AppBarButton {
                        icon: "fullscreen"
                        label: App.tr("crop")
                        checked: root.editTool === "crop"
                        onActivated: root.editTool = "crop"
                    }

                    AppBarButton {
                        visible: root.editTool === "draw"
                        icon: "backspace"
                        label: App.tr("clear")
                        onActivated: {
                            root.strokes = []
                            root.currentStroke = {
                                "color": String(root.brushColor),
                                "width": 4,
                                "points": []
                            }
                            drawCanvas.requestPaint()
                        }
                    }

                    AppBarButton {
                        icon: "check"
                        label: App.tr("save")
                        onActivated: root.saveEditedPhoto()
                    }
                }
            }
        }
    }
}
