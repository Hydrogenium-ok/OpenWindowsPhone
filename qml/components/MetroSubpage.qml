import QtQuick

Item {
    id: root
    anchors.fill: parent
    visible: false
    opacity: 0

    property bool active: false
    signal closed()

    property real turnAngle: 55

    transform: Rotation {
        id: pageRot
        origin.x: 0
        origin.y: root.height / 2
        axis { x: 0; y: 1; z: 0 }
        angle: root.turnAngle
    }

    function openPage() {
        exitAnim.stop()
        root.visible = true
        enterAnim.restart()
    }

    function closePage() {
        enterAnim.stop()
        if (root.visible) {
            exitAnim.restart()
        } else {
            root.active = false
            root.closed()
        }
    }

    onActiveChanged: {
        if (active) openPage()
        else if (visible) closePage()
    }

    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: root; property: "turnAngle"; from: 55; to: 0; duration: 280; easing.type: Easing.OutExpo }
        NumberAnimation { target: root; property: "x"; from: 40; to: 0; duration: 280; easing.type: Easing.OutExpo }
        NumberAnimation { target: root; property: "opacity"; from: 0; to: 1; duration: 240; easing.type: Easing.OutExpo }
    }

    ParallelAnimation {
        id: exitAnim
        NumberAnimation { target: root; property: "turnAngle"; from: root.turnAngle; to: 55; duration: 220; easing.type: Easing.InCubic }
        NumberAnimation { target: root; property: "x"; from: root.x; to: 40; duration: 220; easing.type: Easing.InCubic }
        NumberAnimation { target: root; property: "opacity"; from: root.opacity; to: 0; duration: 200; easing.type: Easing.InCubic }
        onStopped: {
            root.visible = false
            root.active = false
            root.closed()
        }
    }
}
