pragma ComponentBehavior: Bound
import QtQuick
import "components"

/*!
  Step 2 — Wi-Fi connection with a modal "skip" confirmation.
*/
MetroPage {
    id: page

    property int selectedNetwork: -1
    readonly property var networks: [
        { "ssid": "Home_5G",      "strength": 4, "secured": true },
        { "ssid": "OWP_Lab",      "strength": 3, "secured": true },
        { "ssid": "Phone_Hotspot", "strength": 2, "secured": false }
    ]

    function goNext() {
        if (selectedNetwork >= 0)
            App.connectWifi(networks[selectedNetwork].ssid)
        else
            App.skipWifi()
        pushPage("UserPage.qml")
    }

    PageHeader {
        text: App.tr("connectToWifi", App.languageCode)
        width: 300
        anchors.horizontalCenter: parent.horizontalCenter
        y: 44
    }

    Column {
        id: list
        width: 340
        spacing: 8
        anchors.horizontalCenter: parent.horizontalCenter
        y: 170

        Repeater {
            model: page.networks

            delegate: WifiRow {
                required property var modelData
                required property int index

                width: list.width
                ssid: modelData.ssid
                strength: modelData.strength
                secured: modelData.secured
                selected: page.selectedNetwork === index
                onClicked: page.selectedNetwork = index
            }
        }
    }

    MetroButton {
        text: App.tr("skip", App.languageCode)
        width: 120
        height: 44
        anchors.horizontalCenter: parent.horizontalCenter
        y: 396
        onClicked: dialog.open = true
    }

    NavBar {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        onBack: page.popPage()
        onForward: page.goNext()
    }

    MetroDialog {
        id: dialog
        anchors.fill: parent
        message: App.tr("skipWifiMessage", App.languageCode)
        acceptLabel: App.tr("yes", App.languageCode)
        rejectLabel: App.tr("no", App.languageCode)
        onAccepted: {
            dialog.open = false
            page.goNext()
        }
        onRejected: dialog.open = false
    }
}
