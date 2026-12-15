import QtQuick

/*!
  Up-arrow glyph for the Shift key, built from a clipped diamond + stem.
*/
Item {
    id: glyph

    property color color: "#FFFFFF"

    width: 18
    height: 18

    // upper half of a rotated square => triangle head
    Item {
        width: 18
        height: 9
        anchors.top: parent.top
        clip: true

        Rectangle {
            width: 12
            height: 12
            x: 3
            y: 3
            rotation: 45
            color: glyph.color
        }
    }

    Rectangle {
        x: 7.5
        y: 9
        width: 3
        height: 8
        color: glyph.color
    }
}
