pragma Singleton
import QtQuick
// qmllint-disable import

/*!
  Shared typography of the OWP OOBE wizard.

  Metro UI uses Segoe UI for body text and Segoe UI Light for the large
  screen titles. Main.qml registers the bundled faces from assets/fonts/
  through FontLoader; when no font files are shipped, Qt falls back to the
  platform UI font while the family names stay the same.
*/
QtObject {
    readonly property string fontFamily: "Segoe UI"
    readonly property string fontFamilyLight: "Segoe UI Light"

    //! Live accent colour chosen on the OOBE theme page.
    readonly property color accentColor: App.accentColor

    //! Pure black behind the start screen, as on Windows Phone 8.1.
    readonly property color shellBackground: "#000000"

    //! Whether the shared start wallpaper is visible through the tiles.
    readonly property bool startBackgroundEnabled: App.startBackgroundEnabled

    //! Fill opacity of every tile; the wallpaper shines through the rest.
    readonly property real tileOpacity: App.startBackgroundEnabled
                                   ? App.tileOpacity : 0.85
}
