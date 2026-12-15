pragma ComponentBehavior: Bound
import QtQuick

/*!
  Windows Phone 8.1 style Maps.

  The map itself is an interactive OpenStreetMap surface. When QtWebEngine is
  available a Leaflet map is loaded inside a WebEngineView (see MapWebView).
  Without WebEngine the app falls back to a hand-written slippy-map that draws
  the same OSM tiles and supports dragging, wheel zoom and the zoom buttons.
*/
Rectangle {
    id: mapsApp

    property int topPadding: 0
    property real centerLat: 56.0097     // Lobnya, Moscow region
    property real centerLon: 37.4747
    property int zoomLevel: 12
    property string placeLabel: App.tr("mapsDefaultPlace", App.languageCode)
    property string statusText: ""
    property var searchResults: []
    property bool searching: false
    property bool smoothCenter: false
    property var selectedPlace: null
    property bool favoriteSelected: false
    property var favoritePlaces: []
    property string activeCategory: "all"
    property var mapCategories: [
        { key: "all", label: "Все", query: "" },
        { key: "shop", label: "Магазины", query: "shop" },
        { key: "museum", label: "Музеи", query: "museum" },
        { key: "monument", label: "Памятники", query: "monument" },
        { key: "cafe", label: "Кафе", query: "cafe" },
        { key: "park", label: "Парки", query: "park" }
    ]

    // Programmatic centring (search results, "my location") glides to the new
    // point; dragging and wheel zooming keep the map locked to the finger.
    Behavior on centerLat {
        NumberAnimation {
            duration: mapsApp.smoothCenter ? 400 : 0
            easing.type: Easing.OutCubic
        }
    }
    Behavior on centerLon {
        NumberAnimation {
            duration: mapsApp.smoothCenter ? 400 : 0
            easing.type: Easing.OutCubic
        }
    }

    Timer {
        id: smoothResetTimer
        interval: 450
        repeat: false
        onTriggered: mapsApp.smoothCenter = false
    }

    Timer {
        id: searchDebounce
        interval: 350
        repeat: false
        onTriggered: mapsApp.performSearch(searchInput.text.trim())
    }

    Connections {
        target: App.hasSystemLauncher() ? systemLauncher : null

        function onWeatherCitiesFound(jsonStr) {
            mapsApp.handleCities(jsonStr)
        }

        function onMapPlacesFound(results) {
            mapsApp.handlePlaces(results)
        }
    }

    color: "#0D0D0D"

    readonly property bool webMapReady: webLoader.status === Loader.Ready
            && webLoader.item !== null

    // ------------------------------------------------------------ mercator
    function worldSize() {
        return 256 * Math.pow(2, zoomLevel)
    }

    function lonToWorldX(lon) {
        return (lon + 180) / 360 * mapsApp.worldSize()
    }

    function latToWorldY(lat) {
        const clamped = Math.max(-85.0, Math.min(85.0, lat))
        const rad = clamped * Math.PI / 180
        return (1 - Math.log(Math.tan(rad) + 1 / Math.cos(rad)) / Math.PI)
                / 2 * mapsApp.worldSize()
    }

    function worldXToLon(x) {
        return x / mapsApp.worldSize() * 360 - 180
    }

    function worldYToLat(y) {
        const n = Math.PI - 2 * Math.PI * y / mapsApp.worldSize()
        return 180 / Math.PI * Math.atan(0.5 * (Math.exp(n) - Math.exp(-n)))
    }

    readonly property real centerWorldX: mapsApp.lonToWorldX(centerLon)
    readonly property real centerWorldY: mapsApp.latToWorldY(centerLat)
    readonly property real viewLeft: centerWorldX - mapSurface.width / 2
    readonly property real viewTop: centerWorldY - mapSurface.height / 2
    readonly property int tileX0: Math.floor(viewLeft / 256) - 1
    readonly property int tileY0: Math.floor(viewTop / 256) - 1
    readonly property real tileOffsetX: viewLeft - tileX0 * 256
    readonly property real tileOffsetY: viewTop - tileY0 * 256
    readonly property int tileColumns: Math.ceil(mapSurface.width / 256) + 3
    readonly property int tileRows: Math.ceil(mapSurface.height / 256) + 3
    readonly property int tileCount: Math.max(1, tileColumns * tileRows)

    function panBy(dx, dy) {
        const size = mapsApp.worldSize()
        let x = mapsApp.centerWorldX - dx
        let y = mapsApp.centerWorldY - dy
        x = ((x % size) + size) % size
        y = Math.max(1, Math.min(size - 1, y))
        mapsApp.centerLon = mapsApp.worldXToLon(x)
        mapsApp.centerLat = Math.max(-85, Math.min(85, mapsApp.worldYToLat(y)))
    }

    function setZoom(value) {
        mapsApp.zoomLevel = Math.max(2, Math.min(19, value))
    }

    function centerOn(lat, lon, zoom, label) {
        mapsApp.centerLat = lat
        mapsApp.centerLon = lon
        if (zoom !== undefined)
            mapsApp.setZoom(zoom)
        if (label !== undefined && label.length > 0)
            mapsApp.placeLabel = label
    }

    function goHome() {
        mapsApp.centerOn(56.0097, 37.4747, 12,
                         App.tr("mapsDefaultPlace", App.languageCode))
    }

    // --------------------------------------------------------------- search
    function distanceKm(lat1, lon1, lat2, lon2) {
        const earth = 6371.0
        const dLat = (lat2 - lat1) * Math.PI / 180.0
        const dLon = (lon2 - lon1) * Math.PI / 180.0
        const a = Math.sin(dLat / 2) * Math.sin(dLat / 2)
                + Math.cos(lat1 * Math.PI / 180.0)
                  * Math.cos(lat2 * Math.PI / 180.0)
                  * Math.sin(dLon / 2) * Math.sin(dLon / 2)
        return earth * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a))
    }

    function formatDistance(value) {
        const km = Number(value)
        if (isNaN(km) || km <= 0)
            return ""
        if (km < 1)
            return Math.round(km * 1000) + " м"
        if (km < 10)
            return km.toFixed(1) + " км"
        return Math.round(km) + " км"
    }

    function categoryLabel(category) {
        const labels = {
            "city": "Город",
            "town": "Город",
            "village": "Посёлок",
            "museum": "Музей",
            "monument": "Памятник",
            "memorial": "Мемориал",
            "statue": "Статуя",
            "attraction": "Достопримечательность",
            "shop": "Магазин",
            "supermarket": "Супермаркет",
            "cafe": "Кафе",
            "restaurant": "Ресторан",
            "park": "Парк",
            "station": "Вокзал",
            "railway": "Вокзал",
            "street": "Улица",
            "residential": "Улица",
            "road": "Дорога",
            "theatre": "Театр",
            "library": "Библиотека",
            "school": "Школа",
            "hospital": "Больница",
            "cinema": "Кинотеатр"
        }
        const key = String(category || "").toLowerCase()
        return labels[key] !== undefined ? labels[key] : (key.length > 0 ? key : "Место")
    }

    function searchPlace() {
        const query = searchInput.text.trim()
        if (query.length === 0)
            return
        mapsApp.activeCategory = "all"
        mapsApp.performSearch(query)
    }

    function searchCategory(categoryKey) {
        mapsApp.activeCategory = categoryKey
        if (categoryKey === "all") {
            const text = searchInput.text.trim()
            if (text.length > 0)
                mapsApp.performSearch(text)
            else
                mapsApp.searchResults = []
            return
        }
        let query = categoryKey
        for (let i = 0; i < mapCategories.length; ++i) {
            if (mapCategories[i].key === categoryKey) {
                query = mapCategories[i].query
                break
            }
        }
        searchInput.text = ""
        mapsApp.performSearch(query)
    }

    function performSearch(query) {
        if (query.length === 0)
            return
        mapsApp.searchResults = []
        mapsApp.selectedPlace = null
        mapsApp.searching = true
        mapsApp.statusText = App.tr("mapsSearching", App.languageCode)

        // Prefer the C++ backend: Nominatim runs off the QML thread and
        // reports POIs, monuments, shops, streets etc. via mapPlacesFound().
        if (App.hasSystemLauncher()) {
            systemLauncher.searchMapPlaces(query, mapsApp.centerLat,
                                           mapsApp.centerLon)
            return
        }

        // Fallback for direct `qml6` runs without the host.
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            mapsApp.searching = false
            if (xhr.status !== 200) {
                mapsApp.searchResults = []
                mapsApp.statusText = App.tr("mapsNoResults", App.languageCode)
                return
            }
            let data = null
            try {
                data = JSON.parse(xhr.responseText)
            } catch (error) {
                data = null
            }
            const raw = Array.isArray(data) ? data : []
            const results = []
            for (let i = 0; i < raw.length; ++i) {
                const item = raw[i]
                const lat = Number(item.lat)
                const lon = Number(item.lon)
                if (isNaN(lat) || isNaN(lon))
                    continue
                let name = item.name ? String(item.name) : ""
                const displayName = item.display_name ? String(item.display_name) : ""
                if (name.length === 0 && displayName.length > 0)
                    name = displayName.split(",")[0].trim()
                if (name.length === 0)
                    name = query
                let category = item.type ? String(item.type) : ""
                if (category.length === 0 && item.class)
                    category = String(item.class)
                if (category.length === 0)
                    category = "place"
                results.push({
                    "name": name,
                    "category": category,
                    "displayName": displayName,
                    "lat": lat,
                    "lon": lon,
                    "distanceKm": mapsApp.distanceKm(mapsApp.centerLat,
                                                     mapsApp.centerLon,
                                                     lat, lon)
                })
            }
            mapsApp.handlePlaces(results)
        }
        const viewbox = (mapsApp.centerLon - 0.8).toFixed(5) + ","
                + (mapsApp.centerLat + 0.55).toFixed(5) + ","
                + (mapsApp.centerLon + 0.8).toFixed(5) + ","
                + (mapsApp.centerLat - 0.55).toFixed(5)
        const url = "https://nominatim.openstreetmap.org/search?format=jsonv2"
                + "&addressdetails=1&limit=12&viewbox=" + encodeURIComponent(viewbox)
                + "&q=" + encodeURIComponent(query)
        xhr.open("GET", url)
        xhr.setRequestHeader("Accept-Language", App.languageCode)
        xhr.send()
    }

    function handlePlaces(results) {
        mapsApp.searching = false
        const list = results ? results : []
        mapsApp.searchResults = list
        if (list.length === 0) {
            mapsApp.statusText = App.tr("mapsNoResults", App.languageCode)
            return
        }
        mapsApp.statusText = ""
    }

    function handleCities(jsonStr) {
        mapsApp.searching = false
        let data = null
        try {
            data = JSON.parse(jsonStr)
        } catch (error) {
            data = null
        }
        const results = data && data.results ? data.results : []
        mapsApp.searchResults = results
        if (results.length === 0) {
            mapsApp.statusText = App.tr("mapsNoResults", App.languageCode)
            return
        }
        mapsApp.statusText = ""
    }

    function selectSearchResult(result) {
        if (!result)
            return
        const lat = Number(result.lat !== undefined ? result.lat
                                                    : result.latitude)
        const lon = Number(result.lon !== undefined ? result.lon
                                                    : result.longitude)
        if (isNaN(lat) || isNaN(lon))
            return

        let displayName = String(result.displayName !== undefined
                                 ? result.displayName : "")
        if (displayName.length === 0) {
            const parts = []
            if (result.admin1 !== undefined)
                parts.push(String(result.admin1))
            if (result.country !== undefined)
                parts.push(String(result.country))
            displayName = parts.join(", ")
        }
        const category = result.category !== undefined
                ? String(result.category) : "city"
        const label = String(result.name !== undefined ? result.name
                                                       : displayName)

        mapsApp.selectedPlace = {
            "name": label,
            "category": category,
            "displayName": displayName,
            "lat": lat,
            "lon": lon,
            "distanceKm": result.distanceKm !== undefined
                          ? Number(result.distanceKm)
                          : mapsApp.distanceKm(mapsApp.centerLat,
                                               mapsApp.centerLon, lat, lon)
        }
        mapsApp.favoriteSelected =
                mapsApp.favoritePlaces.indexOf(label) >= 0

        // Close the dropdown, drop the on-screen keyboard and glide the map.
        mapsApp.searchResults = []
        searchInput.focus = false
        mapsApp.forceActiveFocus()
        if (typeof Qt.inputMethod !== "undefined")
            Qt.inputMethod.hide()

        mapsApp.statusText = label
        mapsApp.smoothCenter = true
        mapsApp.centerOn(lat, lon, category === "city" ? 12 : 16, label)
        smoothResetTimer.restart()
    }

    function toggleFavoritePlace() {
        if (!mapsApp.selectedPlace)
            return
        const name = mapsApp.selectedPlace.name
        const index = mapsApp.favoritePlaces.indexOf(name)
        if (index >= 0) {
            mapsApp.favoritePlaces.splice(index, 1)
            mapsApp.favoriteSelected = false
        } else {
            mapsApp.favoritePlaces.push(name)
            mapsApp.favoriteSelected = true
        }
        mapsApp.favoritePlaces = mapsApp.favoritePlaces.slice(0)
    }

    function markerScreenX() {
        if (!mapsApp.selectedPlace)
            return -1000
        const size = mapsApp.worldSize()
        let dx = mapsApp.lonToWorldX(Number(mapsApp.selectedPlace.lon))
                - mapsApp.centerWorldX
        dx = ((dx % size) + size) % size
        if (dx > size / 2)
            dx -= size
        return mapSurface.width / 2 + dx
    }

    function markerScreenY() {
        if (!mapsApp.selectedPlace)
            return -1000
        const dy = mapsApp.latToWorldY(Number(mapsApp.selectedPlace.lat))
                - mapsApp.centerWorldY
        return mapSurface.height / 2 + dy
    }

    // ------------------------------------------------------------ location
    function requestIpLocation() {
        mapsApp.statusText = App.tr("mapsSearching", App.languageCode)
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            if (xhr.status !== 200) {
                mapsApp.statusText = App.tr("mapsGeoError", App.languageCode)
                mapsApp.goHome()
                return
            }
            let data = null
            try {
                data = JSON.parse(xhr.responseText)
            } catch (error) {
                data = null
            }
            if (data === null || isNaN(Number(data.latitude))
                    || isNaN(Number(data.longitude))) {
                mapsApp.statusText = App.tr("mapsGeoError", App.languageCode)
                mapsApp.goHome()
                return
            }
            mapsApp.centerOn(Number(data.latitude), Number(data.longitude), 12,
                             String(data.city || data.region || ""))
            mapsApp.statusText = mapsApp.placeLabel
        }
        xhr.open("GET", "https://ipapi.co/json/")
        xhr.send()
    }

    function goToMyLocation() {
        if (App.weatherDataValid
                && (Math.abs(App.weatherLatitude) > 0.0001
                    || Math.abs(App.weatherLongitude) > 0.0001)) {
            mapsApp.centerOn(App.weatherLatitude, App.weatherLongitude, 12,
                             App.weatherCity.length > 0
                             ? App.weatherCity : mapsApp.placeLabel)
            mapsApp.statusText = mapsApp.placeLabel
            return
        }
        mapsApp.requestIpLocation()
    }

    Component.onCompleted: {
        if (App.weatherDataValid
                && (Math.abs(App.weatherLatitude) > 0.0001
                    || Math.abs(App.weatherLongitude) > 0.0001)) {
            mapsApp.centerOn(App.weatherLatitude, App.weatherLongitude, 12,
                             App.weatherCity.length > 0
                             ? App.weatherCity : mapsApp.placeLabel)
        }
    }

    // ============================================================ map surface
    Item {
        id: mapSurface
        anchors.fill: parent
        clip: true

        // ---------------------------------------------------------- fallback
        Item {
            id: tileMap
            anchors.fill: parent
            visible: !mapsApp.webMapReady

            Repeater {
                model: mapsApp.tileCount

                delegate: Image {
                    id: tile
                    required property int index

                    readonly property int column: tile.index % mapsApp.tileColumns
                    readonly property int row: Math.floor(tile.index
                                                         / mapsApp.tileColumns)
                    readonly property int tileX: mapsApp.tileX0 + tile.column
                    readonly property int tileY: mapsApp.tileY0 + tile.row
                    readonly property int tilesPerSide: Math.pow(2, mapsApp.zoomLevel)
                    readonly property int wrappedX: ((tile.tileX
                            % tile.tilesPerSide) + tile.tilesPerSide)
                            % tile.tilesPerSide

                    x: tile.column * 256 - mapsApp.tileOffsetX
                    y: tile.row * 256 - mapsApp.tileOffsetY
                    width: 256
                    height: 256
                    asynchronous: true
                    cache: true
                    smooth: true
                    // ESRI Dark Gray Canvas is a free, keyless raster tile
                    // service.  Its URL scheme is {z}/{y}/{x} (row/column),
                    // unlike the usual {z}/{x}/{y} XYZ order.
                    source: (tile.tileY >= 0 && tile.tileY < tile.tilesPerSide)
                            ? "https://server.arcgisonline.com/ArcGIS/rest/"
                              + "services/Canvas/World_Dark_Gray_Base/MapServer/"
                              + "tile/" + mapsApp.zoomLevel + "/" + tile.tileY
                              + "/" + tile.wrappedX
                            : ""
                }
            }

            MouseArea {
                id: mapDrag
                anchors.fill: parent
                property real lastX: 0
                property real lastY: 0

                // Never swallow taps that belong to the search panel on top.
                function inSearchArea(y) {
                    return y < mapsApp.topPadding + searchBar.height
                            + categoryBar.height + 28
                }

                onPressed: function(mouse) {
                    if (mapDrag.inSearchArea(mouse.y)) {
                        mouse.accepted = false
                        return
                    }
                    mapDrag.lastX = mouse.x
                    mapDrag.lastY = mouse.y
                }
                onPositionChanged: function(mouse) {
                    if (!mapDrag.pressed || mapDrag.inSearchArea(mouse.y))
                        return
                    mapsApp.panBy(mouse.x - mapDrag.lastX,
                                  mouse.y - mapDrag.lastY)
                    mapDrag.lastX = mouse.x
                    mapDrag.lastY = mouse.y
                }
                onWheel: function(wheel) {
                    if (wheel.angleDelta.y > 0)
                        mapsApp.setZoom(mapsApp.zoomLevel + 1)
                    else if (wheel.angleDelta.y < 0)
                        mapsApp.setZoom(mapsApp.zoomLevel - 1)
                    wheel.accepted = true
                }
            }
        }

        // ------------------------------------------------------ WebEngine map
        Loader {
            id: webLoader
            anchors.fill: parent
            source: "MapWebView.qml"
            asynchronous: true
            visible: status === Loader.Ready
        }

        Binding {
            target: webLoader.item
            property: "centerLat"
            value: mapsApp.centerLat
            when: mapsApp.webMapReady
        }
        Binding {
            target: webLoader.item
            property: "centerLon"
            value: mapsApp.centerLon
            when: mapsApp.webMapReady
        }
        Binding {
            target: webLoader.item
            property: "zoomLevel"
            value: mapsApp.zoomLevel
            when: mapsApp.webMapReady
        }
        Binding {
            target: webLoader.item
            property: "placeLabel"
            value: mapsApp.placeLabel
            when: mapsApp.webMapReady
        }

        // ------------------------------------------------------- POI marker
        Item {
            id: mapPin
            visible: mapsApp.selectedPlace !== null
            x: mapsApp.markerScreenX()
            y: mapsApp.markerScreenY()
            z: 5

            Rectangle {
                id: pinHead
                width: 28
                height: 28
                radius: 14
                x: -14
                y: -38
                color: App.accentColor
                border.width: 2
                border.color: "#FFFFFF"

                Rectangle {
                    width: 8
                    height: 8
                    radius: 4
                    anchors.centerIn: parent
                    color: "#FFFFFF"
                }
            }

            Rectangle {
                width: 14
                height: 14
                x: -7
                y: -18
                rotation: 45
                color: App.accentColor
            }

            Rectangle {
                x: 18
                y: -38
                height: 26
                width: pinLabelText.implicitWidth + 20
                color: "#CC000000"
                border.width: 1
                border.color: App.accentColor

                Text {
                    id: pinLabelText
                    anchors.centerIn: parent
                    text: mapsApp.selectedPlace
                          ? mapsApp.selectedPlace.name : ""
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
            }
        }

        // ------------------------------------------------------- attribution
        Text {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: 8
            text: App.tr("mapsAttribution", App.languageCode)
            color: "#99FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 10
        }
    }

    // ============================================================ search bar
    Rectangle {
        id: searchBar
        // Above the map surface and every map gesture handler.
        z: 30
        anchors.top: parent.top
        anchors.topMargin: mapsApp.topPadding + 8
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - 24
        height: 44
        color: "#E6000000"
        border.width: 1
        border.color: "#4DFFFFFF"

        Image {
            id: searchIcon
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            source: "../assets/icons/search.svg"
            fillMode: Image.PreserveAspectFit
            sourceSize.width: 32
            sourceSize.height: 32
        }

        // Tapping anywhere on the search row focuses the input and explicitly
        // asks the input method (the shell's virtual keyboard) to appear, even
        // though the map gesture surface sits underneath the whole app.
        MouseArea {
            anchors.fill: parent
            z: 0
            hoverEnabled: true
            cursorShape: Qt.IBeamCursor
            onClicked: {
                searchInput.forceActiveFocus()
                if (typeof Qt.inputMethod !== "undefined")
                    Qt.inputMethod.show()
            }
        }

        TextInput {
            id: searchInput
            anchors.left: searchIcon.right
            anchors.leftMargin: 10
            anchors.right: searchButton.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            z: 1
            color: "#FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 15
            selectByMouse: true
            activeFocusOnPress: true
            clip: true
            onTextEdited: {
                searchDebounce.stop()
                mapsApp.selectedPlace = null
                mapsApp.activeCategory = "all"
                mapsApp.searchResults = []
                if (text.trim().length >= 2)
                    searchDebounce.restart()
            }
            onAccepted: {
                searchDebounce.stop()
                mapsApp.searchPlace()
            }
            // Focusing the field must also raise the on-screen keyboard even
            // when the platform input method was never activated by a tap.
            onActiveFocusChanged: {
                if (activeFocus && typeof Qt.inputMethod !== "undefined")
                    Qt.inputMethod.show()
            }

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                text: App.tr("mapsSearchPlaceholder", App.languageCode)
                color: "#808080"
                font.family: Theme.fontFamily
                font.pixelSize: 15
                visible: searchInput.text.length === 0
            }
        }

        // Explicit tap target for the field itself: the search bar handler
        // above can be shadowed by the map's gesture surface on some
        // platforms, so this overlay focuses the input and opens the keyboard.
        MouseArea {
            anchors.fill: searchInput
            z: 2
            hoverEnabled: true
            cursorShape: Qt.IBeamCursor
            // Once focused, let the TextInput handle cursor placement/selection.
            visible: !searchInput.activeFocus
            onClicked: {
                searchInput.forceActiveFocus()
                if (typeof Qt.inputMethod !== "undefined")
                    Qt.inputMethod.show()
            }
        }

        Rectangle {
            id: searchButton
            width: 60
            height: parent.height
            z: 2
            anchors.right: parent.right
            color: searchButtonArea.pressed ? "#33FFFFFF" : "transparent"

            Text {
                anchors.centerIn: parent
                text: App.tr("mapsSearch", App.languageCode)
                color: App.accentColor
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.Bold
            }

            MouseArea {
                id: searchButtonArea
                anchors.fill: parent
                onClicked: mapsApp.searchPlace()
            }
        }
    }

    // ---------------------------------------------------- category chips
    Rectangle {
        id: categoryBar
        z: 30
        anchors.top: searchBar.bottom
        anchors.topMargin: 4
        anchors.horizontalCenter: parent.horizontalCenter
        width: searchBar.width
        height: 32
        color: "transparent"
        clip: true

        ListView {
            id: categoryList
            anchors.fill: parent
            orientation: ListView.Horizontal
            spacing: 6
            clip: true
            model: mapsApp.mapCategories
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                id: categoryChip
                required property var modelData

                height: 30
                width: categoryChipText.implicitWidth + 24
                radius: 15
                color: mapsApp.activeCategory === categoryChip.modelData.key
                       ? App.accentColor : "#CC000000"
                border.width: 1
                border.color: mapsApp.activeCategory === categoryChip.modelData.key
                              ? App.accentColor : "#4DFFFFFF"

                Text {
                    id: categoryChipText
                    anchors.centerIn: parent
                    text: categoryChip.modelData.label
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: mapsApp.searchCategory(categoryChip.modelData.key)
                }
            }
        }
    }

    // ------------------------------------------------ search result dropdown
    Rectangle {
        id: searchResultsPanel
        z: 31
        anchors.top: categoryBar.bottom
        anchors.topMargin: 4
        anchors.horizontalCenter: parent.horizontalCenter
        width: searchBar.width
        height: visible ? Math.min(searchResultsList.contentHeight, 260) : 0
        visible: mapsApp.searchResults.length > 0
        color: "#E6000000"
        border.width: 1
        border.color: "#4DFFFFFF"
        clip: true

        ListView {
            id: searchResultsList
            anchors.fill: parent
            model: mapsApp.searchResults
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                id: searchResultRow
                required property var modelData
                required property int index

                width: searchResultsList.width
                height: 66
                color: searchResultArea.pressed ? "#33FFFFFF"
                       : (searchResultRow.index % 2 === 0
                          ? "transparent" : "#14FFFFFF")

                Column {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        width: parent.width
                        text: searchResultRow.modelData.name !== undefined
                              ? searchResultRow.modelData.name : ""
                        color: "#FFFFFF"
                        font.family: Theme.fontFamilyLight
                        font.pixelSize: 16
                        elide: Text.ElideRight
                    }

                    Row {
                        spacing: 8

                        Text {
                            text: mapsApp.categoryLabel(
                                      searchResultRow.modelData.category)
                            color: App.accentColor
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }

                        Text {
                            visible: mapsApp.formatDistance(
                                         searchResultRow.modelData.distanceKm)
                                     .length > 0
                            text: mapsApp.formatDistance(
                                      searchResultRow.modelData.distanceKm)
                            color: "#CCFFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                    }

                    Text {
                        width: parent.width
                        text: searchResultRow.modelData.displayName !== undefined
                              ? searchResultRow.modelData.displayName
                              : ((searchResultRow.modelData.admin1 !== undefined
                                  ? searchResultRow.modelData.admin1 + ", " : "")
                                 + (searchResultRow.modelData.country !== undefined
                                    ? searchResultRow.modelData.country : ""))
                        color: "#99FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    id: searchResultArea
                    anchors.fill: parent
                    onClicked: mapsApp.selectSearchResult(searchResultRow.modelData)
                }
            }
        }
    }

    // --------------------------------------------------- current place label
    Rectangle {
        z: 9
        anchors.top: categoryBar.bottom
        anchors.topMargin: 6
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - 24, labelText.implicitWidth + 24)
        height: 26
        radius: 13
        color: "#B3000000"
        visible: labelText.text.length > 0

        Text {
            id: labelText
            anchors.centerIn: parent
            width: parent.width - 24
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: mapsApp.statusText.length > 0
                  ? mapsApp.statusText : mapsApp.placeLabel
            color: "#FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 11
        }
    }

    // ===================================================== place card
    Rectangle {
        id: placeCard
        z: 34
        visible: mapsApp.selectedPlace !== null
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 16
        height: visible ? placeCardColumn.implicitHeight + 24 : 0
        color: "#E6151515"
        border.width: 1
        border.color: App.accentColor
        radius: 6

        Column {
            id: placeCardColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 12
            spacing: 8

            Item {
                width: parent.width
                height: placeNameText.implicitHeight

                Text {
                    id: placeNameText
                    anchors.left: parent.left
                    anchors.right: placeCloseArea.left
                    anchors.rightMargin: 8
                    text: mapsApp.selectedPlace
                          ? mapsApp.selectedPlace.name : ""
                    color: "#FFFFFF"
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 19
                    elide: Text.ElideRight
                }

                MouseArea {
                    id: placeCloseArea
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: 28
                    height: 28
                    onClicked: mapsApp.selectedPlace = null

                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: "#CCFFFFFF"
                        font.family: Theme.fontFamilyLight
                        font.pixelSize: 22
                    }
                }
            }

            Row {
                spacing: 10

                Text {
                    text: mapsApp.selectedPlace
                          ? mapsApp.categoryLabel(mapsApp.selectedPlace.category)
                          : ""
                    color: App.accentColor
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                }

                Text {
                    visible: mapsApp.selectedPlace
                             && mapsApp.formatDistance(
                                 mapsApp.selectedPlace.distanceKm).length > 0
                    text: mapsApp.selectedPlace
                          ? mapsApp.formatDistance(
                              mapsApp.selectedPlace.distanceKm) : ""
                    color: "#CCFFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                }
            }

            Text {
                width: parent.width
                visible: text.length > 0
                text: mapsApp.selectedPlace
                      ? mapsApp.selectedPlace.displayName : ""
                color: "#B3FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 12
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            Row {
                spacing: 10
                height: 40

                Rectangle {
                    width: (placeCardColumn.width - 10) / 2
                    height: 40
                    color: routeArea.pressed ? Qt.darker(App.accentColor, 1.2)
                                             : App.accentColor

                    Text {
                        anchors.centerIn: parent
                        text: "Маршрут"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.Bold
                    }

                    MouseArea {
                        id: routeArea
                        anchors.fill: parent
                        onClicked: {
                            if (mapsApp.selectedPlace)
                                mapsApp.statusText = "Маршрут: "
                                        + mapsApp.selectedPlace.name
                        }
                    }
                }

                Rectangle {
                    width: (placeCardColumn.width - 10) / 2
                    height: 40
                    color: favoriteArea.pressed ? "#33FFFFFF" : "transparent"
                    border.width: 1
                    border.color: "#80FFFFFF"

                    Text {
                        anchors.centerIn: parent
                        text: mapsApp.favoriteSelected
                              ? "В избранном" : "В избранное"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                    }

                    MouseArea {
                        id: favoriteArea
                        anchors.fill: parent
                        onClicked: mapsApp.toggleFavoritePlace()
                    }
                }
            }
        }
    }

    // ================================================== map controls (WP8)
    Column {
        z: 15
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        spacing: 8

        Repeater {
            model: ["+", "−"]

            delegate: Rectangle {
                id: zoomButton
                required property int index
                required property string modelData

                width: 46
                height: 46
                radius: 23
                color: "#E6000000"
                border.width: 1
                border.color: "#4DFFFFFF"

                Text {
                    anchors.centerIn: parent
                    text: zoomButton.modelData
                    color: "#FFFFFF"
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 26
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (mapsApp.webMapReady)
                            webLoader.item.zoomBy(zoomButton.index === 0 ? 1 : -1)
                        else
                            mapsApp.setZoom(mapsApp.zoomLevel
                                            + (zoomButton.index === 0 ? 1 : -1))
                    }
                }
            }
        }

        Rectangle {
            id: locationButton
            width: 46
            height: 46
            radius: 23
            color: locationArea.pressed ? App.accentColor : "#E6000000"
            border.width: 1
            border.color: locationArea.pressed ? App.accentColor : "#4DFFFFFF"

            Image {
                anchors.centerIn: parent
                width: 20
                height: 20
                source: "../assets/icons/location.svg"
                fillMode: Image.PreserveAspectFit
                sourceSize.width: 40
                sourceSize.height: 40
            }

            MouseArea {
                id: locationArea
                anchors.fill: parent
                onClicked: mapsApp.goToMyLocation()
            }
        }
    }

    // A tap on the black background keeps the keyboard focus on Maps.
    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
            mapsApp.searchResults = []
            searchInput.focus = false
            event.accepted = true
        }
    }
}
