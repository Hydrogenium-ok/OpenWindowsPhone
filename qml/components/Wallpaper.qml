import QtQuick
import ".."

/*!
  Shared wallpaper renderer for the start screen and the lock screen.

  Built-in presets are painted from QML gradients and translucent geometry,
  so the shell does not depend on any external image files. When `source`
  points at a user photo it is drawn on top of the preset with a
  crop-to-fill mode.
*/
Item {
    id: root

    property int preset: 0
    property string source: ""
    property real dim: 0.0

    readonly property var presetData: {
        var presets = App.wallpaperPresets
        if (root.preset >= 0 && root.preset < presets.length)
            return presets[root.preset]
        return presets[0]
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.presetData.c1 }
            GradientStop { position: 0.52; color: root.presetData.c2 }
            GradientStop { position: 1.0; color: root.presetData.c3 }
        }
    }

    // Soft translucent orbs and a diagonal light band give every preset a
    // distinct abstract, Windows-Phone-like look.
    Rectangle {
        width: parent.width * 0.95
        height: width
        radius: width / 2
        x: parent.width * 0.42
        y: -parent.height * 0.12
        color: root.presetData.c3
        opacity: 0.28
    }

    Rectangle {
        width: parent.width * 0.72
        height: width
        radius: width / 2
        x: -parent.width * 0.28
        y: parent.height * 0.45
        color: root.presetData.glow
        opacity: 0.16
    }

    Rectangle {
        width: parent.width * 1.7
        height: parent.height * 0.16
        anchors.centerIn: parent
        rotation: -32
        color: root.presetData.glow
        opacity: 0.10
    }

    Rectangle {
        width: parent.width * 1.7
        height: 2
        anchors.centerIn: parent
        rotation: -32
        color: "#66FFFFFF"
        opacity: 0.18
    }

    Image {
        anchors.fill: parent
        source: root.source
        visible: root.source.length > 0
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: root.dim
    }
}
