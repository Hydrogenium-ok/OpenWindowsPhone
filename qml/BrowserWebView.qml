import QtQuick
import QtWebEngine

/*!
  Thin WebEngineView wrapper used by BrowserApp.qml.

  It is kept in a separate file so that BrowserApp.qml (and therefore the
  whole Metro desktop) can still be loaded on systems without the
  QtWebEngine QML module installed. BrowserApp loads this file through a
  Loader and shows a friendly fallback when the import fails.
*/
WebEngineView {
    id: view

    // Mobile user agent: Open-Meteo and most sites serve a responsive page.
    readonly property string mobileUserAgent:
            "Mozilla/5.0 (Linux; Android 13; OWP Metro) AppleWebKit/537.36 "
            + "(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36"

    zoomFactor: 1.0

    Component.onCompleted: {
        // WebEngineView has no userAgent property of its own: the value lives
        // on the profile and is used for the HTTP request header. Assign it
        // defensively so an older/newer Qt build can never break the Loader.
        try {
            if (profile)
                profile.httpUserAgent = mobileUserAgent
        } catch (e) {
        }
    }
}
