pragma ComponentBehavior: Bound
import QtQuick

/*!
  Windows Phone 8.1 style toast banner.

  A full-width accent strip slides down over every shell surface (apps, the
  action center, the status bar and the lock screen).  It shows the icon of the
  posting application, a bold title line and a one-line message.  Swiping up or
  to the right dismisses it immediately; tapping opens the source application.
*/
Item {
    id: toastRoot

    z: 180
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    height: 58
    // Stay strictly hidden until a real notification with content is shown.
    // `visible` is toggled explicitly in next()/dismiss()/activate() so an
    // invisible banner can never sit at z:180 and steal top-edge swipes.
    visible: false
    opacity: toastRoot.shown ? 1 : 0
    clip: true
    enabled: toastRoot.visible

    property bool shown: false
    //! True only while the slide-out animation is still running.
    property bool closing: false
    property var queue: []
    property string notificationId: ""
    property string appId: ""
    property string appName: ""
    property string title: ""
    property string body: ""
    property string timeStr: ""
    property string iconSource: "../assets/icons/browser.svg"

    //! An empty banner must never be shown: only title or body make it real.
    readonly property bool hasContent: toastRoot.title.length > 0
                                          || toastRoot.body.length > 0

    signal activated(string appId, string notificationId)
    signal dismissed(string notificationId)

    y: toastRoot.shown && toastRoot.hasContent ? 0 : -height
    onYChanged: {
        // Finish the dismissal once the strip has slid fully off screen.
        if (!toastRoot.shown && toastRoot.closing
                && toastRoot.y <= -toastRoot.height + 0.5)
            toastRoot.closing = false
    }
    Behavior on y {
        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
    }
    Behavior on opacity {
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    function iconFor(id) {
        switch (String(id)) {
        case "store": return "../assets/icons/store.svg"
        case "photos":
        case "camera": return "../assets/icons/photos.svg"
        case "clock":
        case "alarm": return "../assets/icons/clock.svg"
        case "mail": return "../assets/icons/mail.svg"
        case "phone": return "../assets/icons/phone.svg"
        case "music": return "../assets/icons/music.svg"
        case "weather": return "../assets/icons/weather.svg"
        case "files": return "../assets/icons/files.svg"
        case "settings": return "../assets/icons/settings.svg"
        case "browser":
        case "firefox": return "../assets/icons/browser.svg"
        case "terminal": return "../assets/icons/terminal.svg"
        case "calculator": return "../assets/icons/calculator.svg"
        case "maps": return "../assets/icons/location.svg"
        }
        return "../assets/icons/browser.svg"
    }

    function enqueue(notification) {
        // Ignore content-less notifications entirely; otherwise the accent
        // strip would slide in as an empty coloured bar and stay on screen.
        const t = notification.title !== undefined ? String(notification.title) : ""
        const b = notification.body !== undefined ? String(notification.body) : ""
        if (t.length === 0 && b.length === 0)
            return
        toastRoot.queue = toastRoot.queue.concat([notification])
        if (!toastRoot.shown && !advanceTimer.running)
            toastRoot.next()
    }

    function next() {
        if (toastRoot.queue.length === 0)
            return
        const list = toastRoot.queue.slice()
        const item = list.shift()
        toastRoot.queue = list

        toastRoot.notificationId = String(item.notificationId !== undefined
                                      ? item.notificationId : "")
        toastRoot.appId = String(item.appId !== undefined ? item.appId : "")
        toastRoot.appName = String(item.appName !== undefined ? item.appName : "")
        toastRoot.title = String(item.title !== undefined ? item.title : "")
        toastRoot.body = String(item.body !== undefined ? item.body : "")
        toastRoot.timeStr = String(item.time !== undefined ? item.time : "")
        toastRoot.iconSource = toastRoot.iconFor(toastRoot.appId)
        if (!toastRoot.hasContent) {
            // Defensive: skip empty entries instead of showing a blank strip.
            toastRoot.shown = false
            toastRoot.closing = false
            toastRoot.visible = false
            if (toastRoot.queue.length > 0)
                toastRoot.next()
            return
        }
        banner.x = 0
        banner.y = 0
        toastRoot.closing = false
        toastRoot.visible = true
        toastRoot.shown = true
    }

    function dismiss() {
        if (!toastRoot.shown) {
            toastRoot.visible = false
            toastRoot.closing = false
            return
        }
        toastRoot.shown = false
        toastRoot.closing = false
        toastRoot.visible = false
        const id = toastRoot.notificationId
        if (id.length > 0)
            toastRoot.dismissed(id)
        advanceTimer.restart()
    }

    function activate() {
        if (!toastRoot.shown)
            return
        const id = toastRoot.notificationId
        const app = toastRoot.appId
        toastRoot.shown = false
        toastRoot.closing = false
        toastRoot.visible = false
        if (id.length > 0 || app.length > 0)
            toastRoot.activated(app, id)
        advanceTimer.restart()
    }

    function titleLine() {
        if (toastRoot.appName.length > 0 && toastRoot.title.length > 0)
            return toastRoot.appName + "  ·  " + toastRoot.title
        if (toastRoot.title.length > 0)
            return toastRoot.title
        return toastRoot.appName
    }

    // Guaranteed auto-dismiss: the banner can never stay stuck on screen.
    Timer {
        id: hideTimer
        interval: 4000
        repeat: false
        running: toastRoot.visible
        onTriggered: toastRoot.dismiss()
    }

    Timer {
        id: advanceTimer
        interval: 240
        repeat: false
        onTriggered: toastRoot.next()
    }

    Item {
        id: banner
        anchors.fill: parent

        Behavior on x { enabled: !drag.active; NumberAnimation { duration: 160 } }
        Behavior on y { enabled: !drag.active; NumberAnimation { duration: 160 } }

        Rectangle {
            anchors.fill: parent
            color: Theme.accentColor
        }

        // Thin white edge keeps the strip readable over light wallpapers.
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: "#40FFFFFF"
        }

        Image {
            id: appIcon
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            width: 34
            height: 34
            source: toastRoot.iconSource
            fillMode: Image.PreserveAspectFit
            sourceSize.width: 68
            sourceSize.height: 68
            smooth: true
        }

        Column {
            anchors.left: appIcon.right
            anchors.leftMargin: 14
            anchors.right: timeLabel.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1

            Text {
                width: parent.width
                text: toastRoot.titleLine()
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 15
                font.weight: Font.Bold
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            Text {
                width: parent.width
                text: toastRoot.body
                visible: text.length > 0
                color: "#E6FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 12
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        Text {
            id: timeLabel
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.top: parent.top
            anchors.topMargin: 7
            text: toastRoot.timeStr
            color: "#CCFFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 11
        }

        TapHandler {
            enabled: toastRoot.visible
            onTapped: toastRoot.activate()
        }

        DragHandler {
            id: drag
            enabled: toastRoot.visible
            target: banner
            xAxis.enabled: true
            yAxis.enabled: true
            xAxis.minimum: 0
            xAxis.maximum: 420
            yAxis.minimum: -220
            yAxis.maximum: 0

            onActiveChanged: {
                if (active)
                    return
                if (drag.translation.y < -30 || drag.translation.x > 60)
                    toastRoot.dismiss()
                else {
                    banner.x = 0
                    banner.y = 0
                }
            }
        }
    }
}
