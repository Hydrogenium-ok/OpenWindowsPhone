import QtQuick
import ".."

/*!
  Quick-action toggle used by the ActionCenter: square (radius 0), white
  vector icon, small white caption, accent-coloured when active.

  The toggle itself never changes `active` directly — the owner binds it to
  the shared App state and reacts to `toggled()`. When `settingsCue` is set,
  the caption and the small chevron act as a shortcut to the matching
  settings page (`settingsClicked`), while a long press anywhere on the
  tile emits `longPressed()`.
*/
Item {
    id: qt

    property string label: ""
    property url iconSource: ""
    property bool active: false
    property bool settingsCue: false

    signal toggled()
    signal longPressed()
    signal settingsClicked()

    // Set while a long press is in progress so the release does not also
    // toggle the switch after the settings page has been opened.
    property bool _longPressHandled: false

    implicitWidth: 84
    implicitHeight: 84

    Rectangle {
        anchors.fill: parent
        radius: 0
        color: qt.active
               ? Qt.rgba(App.accentColor.r, App.accentColor.g, App.accentColor.b, 0.90)
               : "#1A1A1A"
        border.width: 1
        border.color: qt.active ? "#00000000" : "#303030"

        Behavior on color { ColorAnimation { duration: 120 } }
    }

    Rectangle {
        anchors.fill: parent
        color: "#FFFFFF"
        opacity: pointer.pressed ? 0.12 : (pointer.containsMouse ? 0.06 : 0.0)
        Behavior on opacity { NumberAnimation { duration: 80 } }
    }

    // Placed below the caption so the caption/chevron shortcut can take
    // precedence over the ordinary toggle click.
    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: qt._longPressHandled = false
        onPressAndHold: {
            qt._longPressHandled = true
            qt.longPressed()
        }
        onReleased: Qt.callLater(function() { qt._longPressHandled = false })
        onClicked: {
            if (!qt._longPressHandled)
                qt.toggled()
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 5

        Image {
            anchors.horizontalCenter: parent.horizontalCenter
            source: qt.iconSource
            width: 26
            height: 26
            fillMode: Image.PreserveAspectFit
            sourceSize.width: 48
            sourceSize.height: 48
            visible: qt.iconSource.toString().length > 0
        }

        Item {
            width: qt.width - 8
            height: Math.max(14, labelText.implicitHeight)

            Text {
                id: labelText
                anchors.left: parent.left
                anchors.right: qt.settingsCue ? chevron.left : parent.right
                anchors.rightMargin: qt.settingsCue ? 2 : 0
                anchors.verticalCenter: parent.verticalCenter
                text: qt.label
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 10
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
            }

            MetroIcon {
                id: chevron
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: qt.settingsCue
                name: "chevronRight"
                color: "#D0D0D0"
                size: 14
            }

            MouseArea {
                anchors.fill: parent
                enabled: qt.settingsCue
                hoverEnabled: qt.settingsCue
                cursorShape: qt.settingsCue ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: qt.settingsClicked()
            }
        }
    }
}
