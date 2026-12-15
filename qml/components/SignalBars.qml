pragma ComponentBehavior: Bound
import QtQuick

/*!
  Four-bar Wi-Fi signal indicator. `strength` is 0...4.
*/
Item {
    id: bars

    property int strength: 4
    property color barColor: "#FFFFFF"

    width: 25
    height: 16

    Row {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        spacing: 3

        Repeater {
            model: 4

            delegate: Item {
                id: barDelegate
                required property int index

                width: 4
                height: 16

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: 4
                    height: 4 + barDelegate.index * 4
                    color: barDelegate.index < bars.strength ? bars.barColor : "#3C3C3C"
                }
            }
        }
    }
}
