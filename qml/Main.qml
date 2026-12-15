pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Window
import Qt.labs.folderlistmodel

/*!
  OWP Setup — out-of-box experience (OOBE) prototype.

  Mobile portrait window (400 x 800, 1:2) hosting a StackView that walks
  through the six setup steps with a soft fade/scale transition.

  The Segoe UI faces bundled in assets/fonts/ (segoeui.ttf, segoeuil.ttf,
  segoeuib.ttf) are registered through FontLoader before the wizard is
  created. The folder listing is asynchronous, so the StackView is hosted
  in a Loader that only activates once every shipped font is ready; when
  assets/fonts/ is empty the wizard starts immediately with Qt's fallback
  font.
*/
ApplicationWindow {
    id: window

    // Fill the cage compositor output; fall back to the portrait design size
    // when no screen geometry is available (e.g. offscreen qmllint runs).
    width: Screen.width > 0 ? Screen.width : 420
    height: Screen.height > 0 ? Screen.height : 840
    visible: true
    title: "OWP Setup"
    color: "#000000"
    font.family: Theme.fontFamily

    // ------------------------------------------------------------- fonts
    Item {
        id: fontHost
        visible: false
        width: 0
        height: 0

        // Counts the FontLoader delegates that finished (ready or failed).
        property int loadedFonts: 0

        FolderListModel {
            id: fontFolder
            folder: Qt.resolvedUrl("../assets/fonts/")
            nameFilters: ["*.ttf"]
            showDirs: false
        }

        Repeater {
            model: fontFolder

            delegate: Item {
                id: fontEntry
                required property url fileUrl

                FontLoader {
                    source: fontEntry.fileUrl
                    onStatusChanged: if (status === FontLoader.Ready
                                         || status === FontLoader.Error)
                                         fontHost.loadedFonts++
                }
            }
        }
    }

    readonly property bool fontsReady: fontFolder.status === FolderListModel.Ready
                                       && fontHost.loadedFonts === fontFolder.count

    // OOBE is shown only until it has been completed once. The persisted flag
    // lives in ~/.config/owp/state.json (through systemLauncher), so every
    // later launch goes straight to the desktop.
    Component.onCompleted: App.loadState()
    readonly property bool ready: window.fontsReady && App.stateLoaded

    // ---------------------------------------------------- OOBE / desktop
    Loader {
        id: appLoader
        anchors.fill: parent
        active: window.ready
        sourceComponent: App.oobeCompleted ? desktopComponent : oobeComponent
    }

    Component {
        id: oobeComponent

        StackView {
            id: stack
            anchors.fill: parent
            initialItem: LanguagePage {}

            pushEnter: Transition {
                ParallelAnimation {
                    NumberAnimation {
                        property: "opacity"; from: 0; to: 1
                        duration: 260; easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        property: "scale"; from: 0.97; to: 1
                        duration: 260; easing.type: Easing.OutCubic
                    }
                }
            }

            pushExit: Transition {
                NumberAnimation {
                    property: "opacity"; from: 1; to: 0
                    duration: 180; easing.type: Easing.InCubic
                }
            }

            popEnter: Transition {
                NumberAnimation {
                    property: "opacity"; from: 0; to: 1
                    duration: 260; easing.type: Easing.OutCubic
                }
            }

            popExit: Transition {
                ParallelAnimation {
                    NumberAnimation {
                        property: "opacity"; from: 1; to: 0
                        duration: 180; easing.type: Easing.InCubic
                    }
                    NumberAnimation {
                        property: "scale"; from: 1; to: 0.97
                        duration: 180; easing.type: Easing.InCubic
                    }
                }
            }
        }
    }

    Component {
        id: desktopComponent

        DesktopPlaceholder {}
    }
}
