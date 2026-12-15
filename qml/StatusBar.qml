pragma ComponentBehavior: Bound
import QtQuick

Rectangle {
    id: root
    width: parent.width
    height: 28
    color: "transparent"
    signal openActionCenter()

    MouseArea {
        anchors.fill: parent
        onClicked: root.openActionCenter()
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        // Cellular signal bars follow the shared mobile-data state.
        Row {
            spacing: 2
            anchors.verticalCenter: parent.verticalCenter
            visible: !systemLauncher.airplaneMode

            Repeater {
                model: 4

                Rectangle {
                    required property int index
                    width: 2
                    height: 5 + index * 3
                    anchors.bottom: parent.bottom
                    color: "#FFFFFF"
                    opacity: systemLauncher.mobileDataEnabled
                             && index < systemLauncher.cellularBars ? 1.0 : 0.3
                }
            }
        }

        MetroIcon {
            name: "airplane"
            color: "#FFFFFF"
            size: 14
            visible: systemLauncher.airplaneMode
        }

        Text {
            text: systemLauncher.mobileDataEnabled
                  ? systemLauncher.cellularOperator : "—"
            visible: !systemLauncher.airplaneMode && text.length > 0
            color: "#FFFFFF"
            font.pixelSize: 11
            font.family: Theme.fontFamily
        }

        Image {
            source: "../assets/icons/wifi.svg"
            width: 14
            height: 14
            visible: !systemLauncher.airplaneMode
            opacity: systemLauncher.wifiEnabled ? 1.0 : 0.35
        }

        Image {
            source: "../assets/icons/bluetooth.svg"
            width: 13
            height: 13
            visible: systemLauncher.bluetoothEnabled && !systemLauncher.airplaneMode
        }
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Item {
            width: 24
            height: 14
            anchors.verticalCenter: parent.verticalCenter

            Image {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                source: "../assets/icons/battery.svg"
                width: 14
                height: 14
                opacity: systemLauncher.batterySaver ? 0.65 : 1.0
            }

            // Battery-saver badge drawn directly on the pack icon.
            Rectangle {
                visible: systemLauncher.batterySaver
                anchors.left: parent.left
                anchors.leftMargin: 9
                anchors.top: parent.top
                anchors.topMargin: -2
                width: 15
                height: 9
                radius: 4
                color: "#4CD964"
                border.width: 1
                border.color: "#CC000000"

                Text {
                    anchors.centerIn: parent
                    text: "ECO"
                    color: "#003300"
                    font.family: Theme.fontFamily
                    font.pixelSize: 5
                    font.weight: Font.Bold
                }
            }
        }

        MetroIcon {
            visible: systemLauncher.batteryCharging
            name: "flash"
            color: Theme.accentColor
            size: 12
        }

        Text {
            id: batteryText
            color: "#FFFFFF"
            font.pixelSize: 11
            font.family: Theme.fontFamily
            text: systemLauncher.batteryPercent + "%"
        }

        Text {
            id: clockText
            color: "#FFFFFF"
            font.pixelSize: 12
            font.family: Theme.fontFamily
            text: Qt.formatTime(new Date(), "hh:mm")
        }

        Timer {
            // Keep the minute display correct but do far less wake-up work
            // while the battery saver is active.
            interval: systemLauncher.batterySaver ? 60000 : 10000
            running: true
            repeat: true
            onTriggered: clockText.text = Qt.formatTime(new Date(), "hh:mm")
        }
    }
}
