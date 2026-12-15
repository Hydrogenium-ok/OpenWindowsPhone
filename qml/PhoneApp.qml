pragma ComponentBehavior: Bound
import "components"
import QtQuick

MetroPivotPage {
    id: phoneRoot

    appTitle: App.tr("phoneTitle", App.languageCode)
    tabs: [App.tr("phoneTabHistory", App.languageCode),
           App.tr("phoneTabDialpad", App.languageCode),
           App.tr("phoneTabContacts", App.languageCode)]
    pages: [historyPage, dialpadPage, contactsPage]

    property string dialedNumber: ""
    property bool inCall: false
    property string activeName: ""
    property string activeNumber: ""
    property int callSeconds: 0

    readonly property var digits: [
        "1", "2", "3",
        "4", "5", "6",
        "7", "8", "9",
        "*", "0", "#"
    ]

    readonly property var callHistory: [
        { "name": "Maria Lopez", "number": "+1 555 0142", "statusKey": "phoneOutgoing", "time": "10:24" },
        { "name": "David Chen", "number": "+1 555 0187", "statusKey": "phoneMissed", "time": "09:51" },
        { "name": "Mom", "number": "+1 555 0103", "statusKey": "phoneIncoming", "timeKey": "yesterday" },
        { "name": "Alex Morgan", "number": "+1 555 0176", "statusKey": "phoneOutgoing", "timeKey": "yesterday" }
    ]

    readonly property var contacts: [
        { "name": "Alex Morgan", "number": "+1 555 0176", "initials": "AM" },
        { "name": "David Chen", "number": "+1 555 0187", "initials": "DC" },
        { "name": "Maria Lopez", "number": "+1 555 0142", "initials": "ML" },
        { "name": "Mom", "number": "+1 555 0103", "initials": "M" },
        { "name": "Sam Carter", "number": "+1 555 0119", "initials": "SC" }
    ]

    function startCall(name, number) {
        activeName = name.length > 0 ? name : number
        activeNumber = number
        callSeconds = 0
        inCall = true
    }

    function endCall() {
        inCall = false
        activeName = ""
        activeNumber = ""
        callSeconds = 0
    }

    // System Back first leaves the call screen, then closes the app.
    function handleBack() {
        if (inCall) {
            endCall()
            return true
        }
        return false
    }

    function appendDigit(digit) {
        dialedNumber += digit
    }

    function backspace() {
        if (dialedNumber.length > 0)
            dialedNumber = dialedNumber.substring(0, dialedNumber.length - 1)
    }

    function formatDuration(total) {
        var minutes = Math.floor(total / 60)
        var seconds = total % 60
        return (minutes < 10 ? "0" : "") + minutes + ":"
                + (seconds < 10 ? "0" : "") + seconds
    }

    Timer {
        id: callTimer
        interval: 1000
        repeat: true
        running: phoneRoot.inCall
        onTriggered: phoneRoot.callSeconds++
    }

    // -------------------------------------------------------------- history
    Component {
        id: historyPage

        Flickable {
            id: historyView
            anchors.fill: parent
            contentHeight: historyColumn.height + 32
            clip: true

        Column {
            id: historyColumn
            x: 16
            y: 16
            width: parent.width - 32
            spacing: 18

            Repeater {
                model: phoneRoot.callHistory

                delegate: Item {
                    id: historyRow
                    required property var modelData

                    width: historyColumn.width
                    height: historyText.height

                    Column {
                        id: historyText
                        width: parent.width
                        spacing: 2

                        Text {
                            width: parent.width
                            text: historyRow.modelData.name + "  ·  "
                                  + (historyRow.modelData.timeKey !== undefined
                                     ? App.tr(historyRow.modelData.timeKey, App.languageCode)
                                     : historyRow.modelData.time)
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 23
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: App.tr(historyRow.modelData.statusKey, App.languageCode)
                                  + "  ·  " + historyRow.modelData.number
                            color: "#8E8E8E"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: phoneRoot.startCall(historyRow.modelData.name,
                                                       historyRow.modelData.number)
                    }
                }
            }
        }
        }
    }

    // -------------------------------------------------------------- dialpad
    Component {
        id: dialpadPage

        Flickable {
            id: dialpadView
            anchors.fill: parent
            contentHeight: dialColumn.height + 32
            clip: true

        Column {
            id: dialColumn
            x: 16
            y: 16
            width: parent.width - 32
            spacing: 16

            Rectangle {
                width: parent.width
                height: 58
                color: "#141414"
                border.width: 1
                border.color: "#2E2E2E"

                Text {
                    anchors.fill: parent
                    leftPadding: 12
                    rightPadding: 12
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: phoneRoot.dialedNumber.length > 0
                          ? phoneRoot.dialedNumber
                          : App.tr("phoneEnterNumber", App.languageCode)
                    color: phoneRoot.dialedNumber.length > 0 ? "#FFFFFF" : "#666666"
                    font.family: Theme.fontFamily
                    font.pixelSize: 28
                    elide: Text.ElideLeft
                }
            }

            Grid {
                id: dialGrid
                width: parent.width
                columns: 3
                spacing: 8

                Repeater {
                    model: phoneRoot.digits

                    delegate: Rectangle {
                        id: dialKey
                        required property var modelData

                        width: (dialGrid.width - dialGrid.spacing * 2) / 3
                        height: 56
                        color: "#1F1F1F"
                        border.width: 1
                        border.color: "#3A3A3A"

                        Text {
                            anchors.centerIn: parent
                            text: dialKey.modelData
                            color: "#FFFFFF"
                            font.family: Theme.fontFamilyLight
                            font.pixelSize: 30
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: phoneRoot.appendDigit(dialKey.modelData)
                        }
                    }
                }
            }

            Row {
                width: parent.width
                spacing: 8

                MetroButton {
                    text: ""
                    width: 72
                    height: 52
                    outline: true
                    onClicked: phoneRoot.backspace()

                    MetroIcon {
                        anchors.centerIn: parent
                        name: "backspace"
                        color: App.accentColor
                        size: 22
                    }
                }

                MetroButton {
                    text: App.tr("phoneCall", App.languageCode)
                    fontSize: 18
                    width: parent.width - 80
                    height: 52
                    enabled: phoneRoot.dialedNumber.length > 0
                    onClicked: phoneRoot.startCall("", phoneRoot.dialedNumber)
                }
            }
        }
        }
    }

    // ------------------------------------------------------------- contacts
    Component {
        id: contactsPage

        Flickable {
            id: contactsView
            anchors.fill: parent
            contentHeight: contactsColumn.height + 32
            clip: true

        Column {
            id: contactsColumn
            x: 16
            y: 16
            width: parent.width - 32
            spacing: 18

            Repeater {
                model: phoneRoot.contacts

                delegate: Item {
                    id: contactRow
                    required property var modelData

                    width: contactsColumn.width
                    height: 46

                    MouseArea {
                        anchors.fill: parent
                        onClicked: phoneRoot.startCall(contactRow.modelData.name,
                                                       contactRow.modelData.number)
                    }

                    Rectangle {
                        id: avatar
                        width: 46
                        height: 46
                        color: App.accentColor

                        Text {
                            anchors.centerIn: parent
                            text: contactRow.modelData.initials
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 18
                        }
                    }

                    Column {
                        x: avatar.width + 14
                        width: contactRow.width - x
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            width: parent.width
                            text: contactRow.modelData.name
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 23
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: contactRow.modelData.number
                            color: "#8E8E8E"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
        }
    }

    // ----------------------------------------------------------- active call
    Rectangle {
        id: callOverlay
        anchors.fill: parent
        color: "#000000"
        visible: phoneRoot.inCall
        z: 100

        Column {
            anchors.centerIn: parent
            width: parent.width - 64
            spacing: 14

            Text {
                width: parent.width
                text: phoneRoot.activeName
                color: "#FFFFFF"
                font.family: Theme.fontFamilyLight
                font.pixelSize: 34
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: phoneRoot.activeNumber
                color: "#8E8E8E"
                font.family: Theme.fontFamily
                font.pixelSize: 18
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: phoneRoot.callSeconds < 2
                      ? App.tr("phoneCalling", App.languageCode)
                      : phoneRoot.formatDuration(phoneRoot.callSeconds)
                color: App.accentColor
                font.family: Theme.fontFamily
                font.pixelSize: 16
                horizontalAlignment: Text.AlignHCenter
            }

            MetroButton {
                text: App.tr("phoneEndCall", App.languageCode)
                fontSize: 17
                width: 180
                height: 52
                background: "#E51400"
                anchors.horizontalCenter: parent.horizontalCenter
                onClicked: phoneRoot.endCall()
            }
        }
    }
}
