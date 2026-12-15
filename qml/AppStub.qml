import QtQuick
import "components"

/*!
  Minimal full-screen stub for an application launched from a Start tile.
  The phone shell is fully standalone, so this screen never opens anything
  on the host desktop; it only shows the app name and a Back button.
*/
Item {
    id: stub

    property string appName: "App"
    property string command: ""
    property var result: null

    signal closed()

    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    Column {
        anchors.centerIn: parent
        spacing: 24

        Text {
            text: App.tr("appStubTitle", App.languageCode).replace("{name}", stub.appName)
            color: "#FFFFFF"
            font.family: Theme.fontFamilyLight
            font.pixelSize: 34
            font.weight: Font.Light
            horizontalAlignment: Text.AlignHCenter
        }

        Text {
            text: stub.command.length > 0
                ? App.tr("commandLabel", App.languageCode) + ": " + stub.command
                : App.tr("appListSearch", App.languageCode)
            color: "#8A8A8A"
            font.family: Theme.fontFamily
            font.pixelSize: 14
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            width: 300
        }

        Row {
            spacing: 16
            anchors.horizontalCenter: parent.horizontalCenter

            MetroButton {
                text: App.tr("navStart", App.languageCode)
                fontSize: 15
                width: 120
                height: 48
                onClicked: stub.closed()
            }
        }
    }
}
