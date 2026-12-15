import QtQuick
import ".."

/*!
  Modal Metro dialog. The root item is always present so it can fade in
  and out; while `open` is false it does not consume any pointer input.
*/
Item {
    id: overlay

    property bool open: false
    property string message: ""
    property string acceptLabel: App.tr("yes", App.languageCode)
    property string rejectLabel: App.tr("no", App.languageCode)

    signal accepted()
    signal rejected()

    z: 100
    enabled: open

    // dimmed backdrop
    Rectangle {
        id: scrim
        anchors.fill: parent
        color: "#CC000000"
        opacity: overlay.open ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: overlay.rejected()
        }
    }

    // dialog panel
    Rectangle {
        id: panel
        width: 320
        height: 176
        anchors.centerIn: parent
        color: "#141414"
        border.width: 2
        border.color: App.accentColor
        opacity: overlay.open ? 1 : 0
        scale: overlay.open ? 1 : 0.96
        Behavior on opacity {
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }

        Text {
            id: messageText
            anchors.top: parent.top
            anchors.topMargin: 30
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            text: overlay.message
            color: "#FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 17
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }

        Row {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 24
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 24

            MetroButton {
                width: 112
                height: 46
                text: overlay.acceptLabel
                onClicked: overlay.accepted()
            }

            MetroButton {
                width: 112
                height: 46
                text: overlay.rejectLabel
                outline: true
                onClicked: overlay.rejected()
            }
        }
    }
}
