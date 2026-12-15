pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "components"

/*!
  Step 4 — accent colour picker. Picking a tile re-colours the whole UI
  immediately (buttons, borders, highlights).
*/
MetroPage {
    id: page

    PageHeader {
        text: App.tr("chooseTheme", App.languageCode)
        width: parent.width - 48
        anchors.horizontalCenter: parent.horizontalCenter
        y: 44
    }

    GridLayout {
        id: grid
        columns: 4
        columnSpacing: 8
        rowSpacing: 8
        width: 364
        anchors.horizontalCenter: parent.horizontalCenter
        y: 148

        Repeater {
            model: App.accentPalette

            delegate: ColorTile {
                required property var modelData
                required property int index

                Layout.preferredWidth: 85
                Layout.preferredHeight: 85
                swatch: modelData.color
                label: App.accentName(index)
                selected: App.accentIndex === index
                onClicked: App.selectAccent(index)
            }
        }
    }

    Text {
        width: 320
        anchors.horizontalCenter: parent.horizontalCenter
        y: 626
        text: App.tr("themeHint", App.languageCode)
        color: "#8A8A8A"
        font.family: Theme.fontFamily
        font.pixelSize: 13
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }

    NavBar {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        onBack: page.popPage()
        onForward: page.pushPage("SecuritySetupPage.qml")
    }
}
