import QtQuick

/*!
  Pixel-accurate padlock drawn from plain rectangles (radius 0 style).
*/
Item {
    id: lock

    property color lockColor: "#FFFFFF"
    property color holeColor: "#000000"

    width: 14
    height: 16

    // shank
    Rectangle { x: 3; y: 0; width: 2; height: 7; color: lock.lockColor }
    Rectangle { x: 3; y: 0; width: 8; height: 2; color: lock.lockColor }
    Rectangle { x: 9; y: 0; width: 2; height: 7; color: lock.lockColor }

    // body
    Rectangle { x: 1; y: 6; width: 12; height: 9; color: lock.lockColor }
    Rectangle { x: 6; y: 9; width: 2; height: 3; color: lock.holeColor }
}
