import QtQuick

/*!
  Backspace arrow glyph (body + left pointing head).
*/
Item {
    id: glyph

    property color color: "#FFFFFF"

    width: 22
    height: 16

    Rectangle {
        x: 8
        y: 0
        width: 14
        height: 16
        color: glyph.color
    }

    // left half of a rotated square => pointing head
    Item {
        x: 0
        y: 0
        width: 8
        height: 16
        clip: true

        Rectangle {
            width: 11.3
            height: 11.3
            x: 2.35
            y: 2.35
            rotation: 45
            color: glyph.color
        }
    }
}
