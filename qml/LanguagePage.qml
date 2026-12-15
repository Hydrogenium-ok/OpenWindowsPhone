pragma ComponentBehavior: Bound
import QtQuick
import "components"

/*!
  Step 1 — language selection.
*/
MetroPage {
    id: page

    Text {
        id: title
        width: parent.width - 48
        anchors.horizontalCenter: parent.horizontalCenter
        y: 72
        textFormat: Text.RichText
        text: App.tr("welcomeTitle", App.languageCode).replace("{accent}", App.accentColor)
        color: "#FFFFFF"
        font.family: Theme.fontFamilyLight
        font.pixelSize: 34
        font.weight: Font.Light
        horizontalAlignment: Text.AlignHCenter
    }

    Column {
        id: list
        width: 300
        spacing: 6
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -20

        Repeater {
            model: App.languages

            delegate: OptionRow {
                required property var modelData
                required property int index

                width: list.width
                label: modelData.name
                selected: App.languageCode === modelData.code
                onClicked: App.selectLanguage(modelData.name, modelData.code)
            }
        }
    }

    NavBar {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        canBack: false
        onForward: page.pushPage("WifiPage.qml")
    }
}
