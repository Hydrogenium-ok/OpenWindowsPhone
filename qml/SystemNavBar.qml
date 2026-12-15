pragma ComponentBehavior: Bound
import QtQuick

Rectangle {
    id: navRoot
    width: parent.width
    height: 48
    color: "#000000"
    signal back()
    signal backLongPressed()
    signal start()
    signal search()

    Item {
        width: 64
        height: parent.height
        anchors.left: parent.left
        anchors.leftMargin: 16

        Image {
            anchors.centerIn: parent
            width: 20
            height: 20
            source: "../assets/icons/back.svg"
            fillMode: Image.PreserveAspectFit
        }

        MouseArea {
            id: backArea
            anchors.fill: parent
            property bool longPressFired: false

            onPressed: {
                longPressFired = false
                backHoldTimer.restart()
            }
            onReleased: backHoldTimer.stop()
            onCanceled: backHoldTimer.stop()
            onExited: backHoldTimer.stop()

            onClicked: {
                if (longPressFired) {
                    longPressFired = false
                    return
                }
                navRoot.back()
            }
        }

        Timer {
            id: backHoldTimer
            interval: 450
            repeat: false
            onTriggered: {
                backArea.longPressFired = true
                navRoot.backLongPressed()
            }
        }
    }

    Item {
        width: 64
        height: parent.height
        anchors.centerIn: parent

        Grid {
            anchors.centerIn: parent
            columns: 2
            spacing: 2

            Rectangle {
                width: 7
                height: 7
                color: "#FFFFFF"
            }

            Rectangle {
                width: 7
                height: 7
                color: "#FFFFFF"
            }

            Rectangle {
                width: 7
                height: 7
                color: "#FFFFFF"
            }

            Rectangle {
                width: 7
                height: 7
                color: "#FFFFFF"
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: navRoot.start()
        }
    }

    Item {
        width: 64
        height: parent.height
        anchors.right: parent.right
        anchors.rightMargin: 16

        Image {
            anchors.centerIn: parent
            width: 20
            height: 20
            source: "../assets/icons/search.svg"
            fillMode: Image.PreserveAspectFit
        }

        MouseArea {
            anchors.fill: parent
            onClicked: navRoot.search()
        }
    }
}
