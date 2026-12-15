pragma ComponentBehavior: Bound
import QtQuick

/*!
  Windows Phone 8.1 / MSN Weather style weather app.

  Real data comes from Open-Meteo (no API key required). The last successful
  reading is mirrored into the App singleton so the pinned Start screen tile
  can show the current temperature and city.
*/
MetroPivotPage {
    id: weatherPage

    appTitle: App.tr("weatherTitle")
    tabs: [App.tr("weatherTabNow"), App.tr("weatherTabForecast")]
    pages: [nowPageComponent, forecastPageComponent]

    // --- current conditions ------------------------------------------------
    property string cityName: App.weatherCity.length > 0
            ? App.weatherCity : App.tr("weatherDefaultCity")
    property string regionName: App.weatherRegion
    property bool hasData: App.weatherDataValid
    property real currentTemperature: App.weatherTemperature
    property real apparentTemperature: 0
    property int humidity: 0
    property real windSpeed: 0
    property real pressure: 0
    property int currentCode: App.weatherCode

    // --- daily forecast ----------------------------------------------------
    property var dailyTime: []
    property var dailyMax: []
    property var dailyMin: []
    property var dailyCode: []

    // --- ui state ----------------------------------------------------------
    property bool loading: false
    property bool searching: false
    property string errorText: ""
    property bool cityPanelOpen: false
    property string cityQuery: ""
    property var cityResults: []

    Component.onCompleted: {
        if (App.weatherDataValid) {
            weatherPage.cityName = App.weatherCity
            weatherPage.regionName = App.weatherRegion
            weatherPage.currentTemperature = App.weatherTemperature
            weatherPage.currentCode = App.weatherCode
            weatherPage.hasData = true
        }
        weatherPage.refresh()
    }

    //! Closing the city search first, then the app itself.
    function handleBack() {
        if (weatherPage.cityPanelOpen) {
            weatherPage.cityPanelOpen = false
            return true
        }
        return false
    }

    // -------------------------------------------------- python weather backend
    // Open-Meteo requests run in main.py (urllib) to avoid QML SSL/CORS
    // problems. The QML XMLHttpRequest path remains only as a fallback for
    // direct `qml6` runs without the Python host.
    Connections {
        target: App.hasSystemLauncher() ? systemLauncher : null

        function onWeatherLoaded(jsonStr) {
            weatherPage.applyWeather(jsonStr)
        }

        function onWeatherError(message) {
            weatherPage.loading = false
            weatherPage.searching = false
            weatherPage.errorText = (message && message.length > 0)
                    ? message : App.tr("weatherError")
        }

        function onCitiesLoaded(jsonStr) {
            weatherPage.handleCities(jsonStr)
        }

        function onWeatherCitiesFound(jsonStr) {
            weatherPage.handleCities(jsonStr)
        }

        function onWeatherLocationFound(jsonStr) {
            var data
            try {
                data = JSON.parse(jsonStr)
            } catch (error) {
                return
            }
            weatherPage.cityName = data.name !== undefined
                    ? String(data.name) : weatherPage.cityName
            weatherPage.regionName = data.region !== undefined
                    ? String(data.region) : ""
            weatherPage.cityPanelOpen = false
            weatherPage.searching = false
            weatherPage.loading = true
            weatherPage.errorText = ""
        }

        function onCitiesError(message) {
            weatherPage.searching = false
            weatherPage.errorText = (message && message.length > 0)
                    ? message : App.tr("weatherError")
        }
    }

    function handleCities(jsonStr) {
        weatherPage.searching = false
        var data
        try {
            data = JSON.parse(jsonStr)
        } catch (error) {
            weatherPage.errorText = App.tr("weatherError")
            return
        }
        var results = data.results || []
        weatherPage.cityResults = results
        if (results.length === 0) {
            weatherPage.errorText = App.tr("weatherNoResults")
            return
        }
        if (weatherPage.pendingAutoSelect)
            weatherPage.applyCity(results[0])
        weatherPage.pendingAutoSelect = false
    }

    property bool pendingAutoSelect: false

    function applyWeather(jsonStr) {
        var data
        try {
            data = JSON.parse(jsonStr)
        } catch (error) {
            weatherPage.loading = false
            weatherPage.errorText = App.tr("weatherError")
            return
        }

        var current = data.current || {}
        var daily = data.daily || {}

        if (data.name !== undefined && String(data.name).length > 0)
            weatherPage.cityName = String(data.name)
        weatherPage.regionName = data.region !== undefined
                ? String(data.region) : ""

        weatherPage.currentTemperature = current.temperature_2m !== undefined
                ? current.temperature_2m : 0
        weatherPage.apparentTemperature = current.apparent_temperature !== undefined
                ? current.apparent_temperature : 0
        weatherPage.humidity = current.relative_humidity_2m !== undefined
                ? current.relative_humidity_2m : 0
        weatherPage.windSpeed = current.wind_speed_10m !== undefined
                ? current.wind_speed_10m : 0
        weatherPage.pressure = current.surface_pressure !== undefined
                ? current.surface_pressure : 0
        weatherPage.currentCode = current.weather_code !== undefined
                ? current.weather_code : -1

        weatherPage.dailyTime = daily.time || []
        weatherPage.dailyMax = daily.temperature_2m_max || []
        weatherPage.dailyMin = daily.temperature_2m_min || []
        weatherPage.dailyCode = daily.weather_code || []

        weatherPage.hasData = true
        weatherPage.loading = false
        weatherPage.searching = false
        weatherPage.cityPanelOpen = false
        weatherPage.errorText = ""

        App.weatherLatitude = data.latitude !== undefined
                ? data.latitude : App.weatherLatitude
        App.weatherLongitude = data.longitude !== undefined
                ? data.longitude : App.weatherLongitude
        App.weatherCity = weatherPage.cityName
        App.weatherRegion = weatherPage.regionName
        App.weatherTemperature = weatherPage.currentTemperature
        App.weatherCondition = weatherPage.conditionForCode(weatherPage.currentCode)
        App.weatherCode = weatherPage.currentCode
        App.weatherUpdatedAt = Date.now()
        App.weatherDataValid = true
    }

    function refresh() {
        if (weatherPage.loading || weatherPage.searching)
            return
        weatherPage.errorText = ""
        if (App.weatherLatitude !== 0 || App.weatherLongitude !== 0) {
            weatherPage.loadForecast(App.weatherLatitude, App.weatherLongitude,
                                     weatherPage.cityName, weatherPage.regionName)
        } else {
            weatherPage.geocode(weatherPage.cityName, true)
        }
    }

    function openCityPanel() {
        weatherPage.cityPanelOpen = true
        weatherPage.cityQuery = ""
        weatherPage.cityResults = []
        weatherPage.errorText = ""
        Qt.callLater(function() { cityInput.forceActiveFocus() })
    }

    function searchCity() {
        var query = weatherPage.cityQuery.trim()
        if (query.length === 0)
            return
        weatherPage.geocode(query, false)
    }

    //! Detect the current city from the public IP address (Python backend).
    function detectLocation() {
        weatherPage.searching = true
        weatherPage.errorText = ""
        weatherPage.cityResults = []
        weatherPage.pendingAutoSelect = false

        if (App.hasSystemLauncher()) {
            systemLauncher.detectWeatherLocation()
            return
        }

        // Fallback for a direct qml6 run without the Python host.
        var xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== 4)
                return
            weatherPage.searching = false
            if (xhr.status !== 200) {
                weatherPage.errorText = App.tr("weatherError")
                return
            }
            var data
            try {
                data = JSON.parse(xhr.text)
            } catch (error) {
                weatherPage.errorText = App.tr("weatherError")
                return
            }
            if (!data || data.status !== "success") {
                weatherPage.errorText = App.tr("weatherError")
                return
            }
            weatherPage.cityPanelOpen = false
            weatherPage.loadForecast(data.lat, data.lon, data.city,
                    data.regionName || data.country || "")
        }
        xhr.open("GET", "http://ip-api.com/json/?fields=status,city,lat,lon,"
                + "regionName,country")
        xhr.send()
    }

    function geocode(query, autoSelect) {
        if (query.length === 0)
            return
        weatherPage.searching = true
        weatherPage.errorText = ""
        weatherPage.cityResults = []
        weatherPage.pendingAutoSelect = autoSelect === true

        // Prefer the Python backend (no QML SSL/CORS restrictions).
        if (App.hasSystemLauncher()) {
            systemLauncher.searchWeatherCity(query)
            return
        }
        weatherPage.pendingAutoSelect = false

        var url = "https://geocoding-api.open-meteo.com/v1/search?name="
                + encodeURIComponent(query) + "&count=5&language=ru"
        var xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== 4)
                return
            weatherPage.searching = false

            if (xhr.status !== 200) {
                weatherPage.errorText = App.tr("weatherError")
                return
            }

            var data
            try {
                data = JSON.parse(xhr.text)
            } catch (error) {
                weatherPage.errorText = App.tr("weatherError")
                return
            }

            var results = data.results || []
            weatherPage.cityResults = results
            if (results.length === 0) {
                weatherPage.errorText = App.tr("weatherNoResults")
                return
            }
            if (autoSelect)
                weatherPage.applyCity(results[0])
        }
        xhr.open("GET", url)
        xhr.send()
    }

    function applyCity(result) {
        if (!result)
            return
        var name = result.name !== undefined ? result.name : weatherPage.cityQuery
        var region = result.admin1 !== undefined ? result.admin1
                : (result.country !== undefined ? result.country : "")
        weatherPage.cityPanelOpen = false
        weatherPage.cityQuery = ""
        weatherPage.cityResults = []
        weatherPage.errorText = ""
        weatherPage.loadForecast(result.latitude, result.longitude, name, region)
    }

    function loadForecast(latitude, longitude, name, region) {
        weatherPage.loading = true
        weatherPage.errorText = ""
        weatherPage.cityName = name
        weatherPage.regionName = region !== undefined ? region : ""

        if (App.hasSystemLauncher()) {
            systemLauncher.requestWeatherByCoords(latitude, longitude, name,
                                                  weatherPage.regionName)
            return
        }

        var url = "https://api.open-meteo.com/v1/forecast?latitude="
                + latitude + "&longitude=" + longitude
                + "&current=temperature_2m,relative_humidity_2m,"
                + "apparent_temperature,weather_code,wind_speed_10m,"
                + "surface_pressure"
                + "&daily=weather_code,temperature_2m_max,temperature_2m_min"
                + "&timezone=auto"

        var xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== 4)
                return

            if (xhr.status !== 200) {
                weatherPage.loading = false
                weatherPage.errorText = App.tr("weatherError")
                return
            }

            var data
            try {
                data = JSON.parse(xhr.text)
            } catch (error) {
                weatherPage.loading = false
                weatherPage.errorText = App.tr("weatherError")
                return
            }

            var current = data.current || {}
            var daily = data.daily || {}

            weatherPage.currentTemperature = current.temperature_2m !== undefined
                    ? current.temperature_2m : 0
            weatherPage.apparentTemperature = current.apparent_temperature !== undefined
                    ? current.apparent_temperature : 0
            weatherPage.humidity = current.relative_humidity_2m !== undefined
                    ? current.relative_humidity_2m : 0
            weatherPage.windSpeed = current.wind_speed_10m !== undefined
                    ? current.wind_speed_10m : 0
            weatherPage.pressure = current.surface_pressure !== undefined
                    ? current.surface_pressure : 0
            weatherPage.currentCode = current.weather_code !== undefined
                    ? current.weather_code : -1

            weatherPage.dailyTime = daily.time || []
            weatherPage.dailyMax = daily.temperature_2m_max || []
            weatherPage.dailyMin = daily.temperature_2m_min || []
            weatherPage.dailyCode = daily.weather_code || []

            weatherPage.hasData = true
            weatherPage.loading = false

            App.weatherLatitude = latitude
            App.weatherLongitude = longitude
            App.weatherCity = name
            App.weatherRegion = weatherPage.regionName
            App.weatherTemperature = weatherPage.currentTemperature
            App.weatherCondition = weatherPage.conditionForCode(weatherPage.currentCode)
            App.weatherCode = weatherPage.currentCode
            App.weatherUpdatedAt = Date.now()
            App.weatherDataValid = true
        }
        xhr.open("GET", url)
        xhr.send()
    }

    function conditionForCode(code) {
        var key = "weatherUnknown"
        if (code === 0)
            key = "weatherClear"
        else if (code === 1 || code === 2)
            key = "weatherPartlyCloudy"
        else if (code === 3)
            key = "weatherOvercast"
        else if (code === 45 || code === 48)
            key = "weatherFog"
        else if (code >= 51 && code <= 57)
            key = "weatherDrizzle"
        else if (code === 66 || code === 67)
            key = "weatherFreezingRain"
        else if ((code >= 61 && code <= 65) || (code >= 80 && code <= 82))
            key = "weatherRain"
        else if (code >= 71 && code <= 77 || code === 85 || code === 86)
            key = "weatherSnow"
        else if (code === 95 || code === 96 || code === 99)
            key = "weatherThunderstorm"
        return App.tr(key)
    }

    function dayLabel(index, isoDate) {
        if (index === 0)
            return App.tr("weatherToday")
        if (!isoDate)
            return ""
        var date = new Date(isoDate + "T12:00:00")
        var label = date.toLocaleDateString(Qt.locale(App.languageCode), "dddd")
        if (label.length === 0)
            return isoDate
        return label.charAt(0).toUpperCase() + label.substring(1)
    }

    function updatedLabel() {
        if (!App.weatherDataValid || App.weatherUpdatedAt <= 0)
            return ""
        return App.tr("weatherUpdated") + " "
                + Qt.formatTime(new Date(App.weatherUpdatedAt), "hh:mm")
    }

    // ------------------------------------------------------------------ now
    Component {
        id: nowPageComponent

        Item {
            id: nowPage

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop {
                        position: 0.0
                        color: Qt.rgba(Theme.accentColor.r, Theme.accentColor.g,
                                       Theme.accentColor.b, 0.55)
                    }
                    GradientStop { position: 0.6; color: "#00000000" }
                }
            }

            Flickable {
                id: nowFlick
                anchors.fill: parent
                contentWidth: width
                contentHeight: nowColumn.height + 32
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: nowColumn
                    x: 16
                    y: 8
                    width: nowFlick.width - 32
                    spacing: 2

                    Text {
                        text: weatherPage.hasData
                                ? Math.round(weatherPage.currentTemperature) + "°"
                                : "--°"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamilyLight
                        font.pixelSize: 72
                        font.weight: Font.Light
                    }

                    Row {
                        spacing: 12

                        Text {
                            text: weatherPage.cityName
                            color: "#FFFFFF"
                            font.family: Theme.fontFamilyLight
                            font.pixelSize: 24
                            font.weight: Font.Light
                            elide: Text.ElideRight
                            width: Math.min(implicitWidth,
                                            nowColumn.width - changeCityButton.width - 12)
                        }

                        Rectangle {
                            id: changeCityButton
                            width: changeCityLabel.implicitWidth + 20
                            height: 28
                            color: "transparent"
                            border.color: "#66FFFFFF"
                            border.width: 1

                            Text {
                                id: changeCityLabel
                                anchors.centerIn: parent
                                text: App.tr("weatherChangeCity")
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: weatherPage.openCityPanel()
                            }
                        }
                    }

                    Text {
                        visible: text.length > 0
                        text: weatherPage.regionName
                        color: "#FFFFFF"
                        opacity: 0.7
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        width: nowColumn.width
                        elide: Text.ElideRight
                    }

                    Text {
                        text: weatherPage.hasData
                                ? weatherPage.conditionForCode(weatherPage.currentCode)
                                : App.tr("weatherLoading")
                        color: "#FFFFFF"
                        opacity: 0.9
                        font.family: Theme.fontFamilyLight
                        font.pixelSize: 20
                        font.weight: Font.Light
                    }

                    Item { width: 1; height: 18 }

                    // Current details, in the compact WP8.1 summary style.
                    Column {
                        spacing: 8
                        width: nowColumn.width

                        Row {
                            spacing: 10
                            Text {
                                width: 132
                                text: App.tr("weatherFeelsLike")
                                color: "#B3FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                            }
                            Text {
                                text: weatherPage.hasData
                                        ? Math.round(weatherPage.apparentTemperature) + "°"
                                        : "--"
                                color: "#FFFFFF"
                                font.family: Theme.fontFamilyLight
                                font.pixelSize: 15
                            }
                        }

                        Row {
                            spacing: 10
                            Text {
                                width: 132
                                text: App.tr("weatherHumidity")
                                color: "#B3FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                            }
                            Text {
                                text: weatherPage.hasData
                                        ? weatherPage.humidity + "%" : "--"
                                color: "#FFFFFF"
                                font.family: Theme.fontFamilyLight
                                font.pixelSize: 15
                            }
                        }

                        Row {
                            spacing: 10
                            Text {
                                width: 132
                                text: App.tr("weatherWind")
                                color: "#B3FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                            }
                            Text {
                                text: weatherPage.hasData
                                        ? (Math.round(weatherPage.windSpeed * 10) / 10)
                                          + " " + App.tr("weatherWindUnit")
                                        : "--"
                                color: "#FFFFFF"
                                font.family: Theme.fontFamilyLight
                                font.pixelSize: 15
                            }
                        }

                        Row {
                            spacing: 10
                            Text {
                                width: 132
                                text: App.tr("weatherPressure")
                                color: "#B3FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                            }
                            Text {
                                text: weatherPage.hasData
                                        ? Math.round(weatherPage.pressure) + " "
                                          + App.tr("weatherPressureUnit")
                                        : "--"
                                color: "#FFFFFF"
                                font.family: Theme.fontFamilyLight
                                font.pixelSize: 15
                            }
                        }
                    }

                    Item { width: 1; height: 18 }

                    Row {
                        spacing: 14

                        Rectangle {
                            id: refreshButton
                            width: refreshLabel.implicitWidth + 28
                            height: 34
                            color: Theme.accentColor

                            Text {
                                id: refreshLabel
                                anchors.centerIn: parent
                                text: App.tr("weatherRefresh")
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Bold
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: weatherPage.refresh()
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: weatherPage.loading
                                    ? App.tr("weatherLoading")
                                    : weatherPage.updatedLabel()
                            color: "#B3FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                        }
                    }

                    Text {
                        visible: weatherPage.errorText.length > 0
                        text: weatherPage.errorText
                        color: "#FFFF7A7A"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        width: nowColumn.width
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }
    }

    // -------------------------------------------------------------- forecast
    Component {
        id: forecastPageComponent

        Item {
            id: forecastPage

            Flickable {
                id: forecastFlick
                anchors.fill: parent
                contentWidth: width
                contentHeight: forecastColumn.height + 32
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: forecastColumn
                    x: 16
                    y: 8
                    width: forecastFlick.width - 32
                    spacing: 8

                    Repeater {
                        model: weatherPage.dailyTime.length

                        delegate: Rectangle {
                            id: forecastRow
                            required property int index

                            width: forecastColumn.width
                            height: 56
                            color: index % 2 === 0 ? "#14FFFFFF" : "transparent"

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 8

                                Text {
                                    width: (parent.width - 16) * 0.32
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: weatherPage.dayLabel(forecastRow.index,
                                            weatherPage.dailyTime[forecastRow.index])
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamilyLight
                                    font.pixelSize: 18
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: (parent.width - 16) * 0.22
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Math.round(weatherPage.dailyMin[forecastRow.index]) + "°  "
                                          + Math.round(weatherPage.dailyMax[forecastRow.index]) + "°"
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamilyLight
                                    font.pixelSize: 18
                                }

                                Text {
                                    width: parent.width - (parent.width - 16) * 0.32
                                           - (parent.width - 16) * 0.22 - 16
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: weatherPage.conditionForCode(
                                            weatherPage.dailyCode[forecastRow.index])
                                    color: "#B3FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }

                    Text {
                        visible: weatherPage.dailyTime.length === 0
                        text: weatherPage.loading
                                ? App.tr("weatherLoading")
                                : App.tr("weatherError")
                        color: "#B3FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------ city search
    Rectangle {
        id: cityOverlay
        anchors.fill: parent
        z: 100
        visible: weatherPage.cityPanelOpen
        color: "#F2000000"

        MouseArea {
            anchors.fill: parent
            onClicked: { /* keep taps from reaching the pivot below */ }
        }

        Item {
            anchors.fill: parent
            anchors.margins: 16

            Column {
                id: cityHeader
                width: parent.width
                spacing: 10

                Text {
                    text: App.tr("weatherSearchCity")
                    color: "#FFFFFF"
                    font.family: Theme.fontFamilyLight
                    font.pixelSize: 30
                    font.weight: Font.Light
                }

                Rectangle {
                    width: parent.width
                    height: 46
                    color: "#1AFFFFFF"
                    border.color: "#66FFFFFF"
                    border.width: 1

                    Text {
                        anchors.fill: parent
                        anchors.margins: 10
                        visible: cityInput.text.length === 0
                        text: App.tr("weatherCityPlaceholder")
                        color: "#80FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        verticalAlignment: Text.AlignVCenter
                    }

                    TextInput {
                        id: cityInput
                        anchors.fill: parent
                        anchors.margins: 10
                        color: "#FFFFFF"
                        selectionColor: Theme.accentColor
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        text: weatherPage.cityQuery
                        onTextEdited: weatherPage.cityQuery = text
                        onAccepted: weatherPage.searchCity()
                    }
                }

                Row {
                    spacing: 10

                    Rectangle {
                        width: searchLabel.implicitWidth + 28
                        height: 34
                        color: Theme.accentColor

                        Text {
                            id: searchLabel
                            anchors.centerIn: parent
                            text: App.tr("weatherSearchCity")
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: weatherPage.searchCity()
                        }
                    }

                    Rectangle {
                        width: locateLabel.implicitWidth + 28
                        height: 34
                        color: "transparent"
                        border.color: "#66FFFFFF"
                        border.width: 1
                        opacity: weatherPage.searching ? 0.5 : 1.0

                        Text {
                            id: locateLabel
                            anchors.centerIn: parent
                            text: App.tr("weatherMyLocation")
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            enabled: !weatherPage.searching
                            onClicked: weatherPage.detectLocation()
                        }
                    }

                    Rectangle {
                        width: cancelLabel.implicitWidth + 28
                        height: 34
                        color: "transparent"
                        border.color: "#66FFFFFF"
                        border.width: 1

                        Text {
                            id: cancelLabel
                            anchors.centerIn: parent
                            text: App.tr("navBack")
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: weatherPage.cityPanelOpen = false
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: weatherPage.searching ? App.tr("weatherLoading") : ""
                        color: "#B3FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                    }
                }

                Text {
                    visible: weatherPage.cityResults.length === 0
                            && weatherPage.errorText.length > 0
                    text: weatherPage.errorText
                    color: "#FFFF7A7A"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    width: parent.width
                    wrapMode: Text.WordWrap
                }
            }

            ListView {
                anchors.top: cityHeader.bottom
                anchors.topMargin: 14
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                clip: true
                spacing: 6
                model: weatherPage.cityResults

                delegate: Rectangle {
                    id: cityRow
                    required property var modelData
                    required property int index

                    width: ListView.view.width
                    height: 54
                    color: "#14FFFFFF"

                    Column {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            text: cityRow.modelData.name
                            color: "#FFFFFF"
                            font.family: Theme.fontFamilyLight
                            font.pixelSize: 18
                            elide: Text.ElideRight
                            width: parent.width
                        }

                        Text {
                            text: (cityRow.modelData.admin1 !== undefined
                                   ? cityRow.modelData.admin1 + ", " : "")
                                  + (cityRow.modelData.country !== undefined
                                     ? cityRow.modelData.country : "")
                            color: "#B3FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            elide: Text.ElideRight
                            width: parent.width
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: weatherPage.applyCity(cityRow.modelData)
                    }
                }
            }
        }
    }
}
