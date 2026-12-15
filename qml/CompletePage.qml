pragma ComponentBehavior: Bound
import QtQuick
import "components"

/*!
  Step 5 — setup finished.
*/
MetroPage {
    id: page

    Text {
        id: title
        width: parent.width - 48
        anchors.horizontalCenter: parent.horizontalCenter
        y: 208
        text: App.tr("setupComplete", App.languageCode)
        color: "#FFFFFF"
        font.family: Theme.fontFamilyLight
        font.pixelSize: 34
        font.weight: Font.Light
        horizontalAlignment: Text.AlignHCenter
    }

    Text {
        width: 300
        anchors.horizontalCenter: parent.horizontalCenter
        y: title.y + title.height + 22
        text: App.tr("setupCompleteHint", App.languageCode)
        color: "#9A9A9A"
        font.family: Theme.fontFamily
        font.pixelSize: 15
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }

    NavBar {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        forwardIcon: "check"
        forwardSize: 24
        onBack: page.popPage()
        onForward: page.pushPage("DesktopPlaceholder.qml")
    }
}
