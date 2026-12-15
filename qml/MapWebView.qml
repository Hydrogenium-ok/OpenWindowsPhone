import QtQuick
import QtWebEngine

/*!
  Leaflet/OpenStreetMap surface used by MapsApp when QtWebEngine is available.
  MapsApp loads this file through a Loader, so a missing QtWebEngine module
  only makes the Loader fail and the tile fallback stays in use.
*/
WebEngineView {
    id: webMap

    readonly property string mobileUserAgent:
            "Mozilla/5.0 (Linux; Android 13; OWP Metro) AppleWebKit/537.36 "
            + "(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36"

    property real centerLat: 56.0097
    property real centerLon: 37.4747
    property int zoomLevel: 12
    property string placeLabel: ""
    property bool mapReady: false

    backgroundColor: "#0D0D0D"

    settings.localContentCanAccessRemoteUrls: true
    settings.allowRunningInsecureContent: true
    settings.javascriptEnabled: true

    Component.onCompleted: {
        // WebEngineView has no userAgent property; httpUserAgent lives on the
        // profile. Guard the assignment so a missing profile can never abort
        // the map initialisation and trip the Loader error fallback.
        try {
            if (profile)
                profile.httpUserAgent = mobileUserAgent
        } catch (e) {
        }

        const html = "<!DOCTYPE html><html><head>"
                + "<meta name='viewport' content='width=device-width, "
                + "initial-scale=1.0, maximum-scale=1.0, user-scalable=no'>"
                + "<link rel='stylesheet' href='https://unpkg.com/leaflet@1.9.4/dist/leaflet.css'>"
                + "<style>"
                + "html,body,#map{margin:0;padding:0;width:100%;height:100%;"
                + "background:#0D0D0D;}"
                + ".leaflet-tile-pane{filter:invert(1) hue-rotate(180deg) "
                + "brightness(.85) contrast(.9) saturate(.55);}"
                + ".leaflet-container{background:#0D0D0D;}"
                + "</style></head><body><div id='map'></div>"
                + "<script src='https://unpkg.com/leaflet@1.9.4/dist/leaflet.js'></script>"
                + "<script>"
                + "var map=L.map('map',{zoomControl:false,attributionControl:false})"
                + ".setView([" + webMap.centerLat + "," + webMap.centerLon + "],"
                + webMap.zoomLevel + ");"
                + "L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png',"
                + "{maxZoom:19,attribution:'© OpenStreetMap'}).addTo(map);"
                + "var placeMarker=null;"
                + "window.setPlace=function(lat,lon,zoom){"
                + "map.setView([lat,lon],zoom);"
                + "if(placeMarker){map.removeLayer(placeMarker);}"
                + "placeMarker=L.circleMarker([lat,lon],{radius:7,color:'#FFFFFF',"
                + "weight:2,fillColor:'#0078D7',fillOpacity:1}).addTo(map);};"
                + "window.map=map;"
                + "</script></body></html>"
        webMap.loadHtml(html, "https://tile.openstreetmap.org/")
    }

    onLoadingChanged: function(loadRequest) {
        if (loadRequest.status === WebEngineView.LoadSucceededStatus) {
            webMap.mapReady = true
            webMap.pushView()
            retryTimer.restart()
        }
    }

    onCenterLatChanged: webMap.pushView()
    onCenterLonChanged: webMap.pushView()
    onZoomLevelChanged: webMap.pushView()

    function pushView() {
        if (!webMap.mapReady)
            return
        webMap.runJavaScript("if (window.setPlace) { window.setPlace("
                             + webMap.centerLat + "," + webMap.centerLon + ","
                             + webMap.zoomLevel + "); }")
    }

    function zoomBy(delta) {
        if (!webMap.mapReady)
            return
        webMap.runJavaScript("if (window.map) { window.map.setZoom(window.map.getZoom() + "
                             + delta + "); }")
    }

    // Leaflet is loaded from the CDN after the HTML document reports success;
    // this small retry makes sure the first setView is not lost.
    Timer {
        id: retryTimer
        interval: 400
        repeat: false
        onTriggered: webMap.pushView()
    }
}
