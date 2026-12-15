pragma ComponentBehavior: Bound
import QtQuick

/*!
  Windows Phone 8.1 style Music Hub.

  Playback itself lives in the App singleton (MediaPlayer + AudioOutput), so
  closing this pivot page doesn't stop the music and the Start screen widget
  shares the same queue.
*/
MetroPivotPage {
    id: root

    readonly property int pagePadding: 20
    readonly property color accent: Theme.accentColor

    appTitle: App.tr("musicTitle", App.languageCode)
    tabs: [
        App.tr("musicTabNow", App.languageCode),
        App.tr("musicTabSongs", App.languageCode),
        App.tr("musicTabAlbums", App.languageCode)
    ]
    pages: [ nowPlayingPage, songsPage, albumsPage ]

    function formatTime(milliseconds) {
        var total = Math.max(0, Math.floor((milliseconds || 0) / 1000))
        var minutes = Math.floor(total / 60)
        var seconds = total % 60
        return minutes + ":" + (seconds < 10 ? "0" : "") + seconds
    }

    function albumGroups() {
        const groups = []
        const playlist = App.musicPlaylist || []
        for (let i = 0; i < playlist.length; ++i) {
            const track = playlist[i]
            let album = String(track.album || "")
            if (album.length === 0)
                album = App.tr("musicUnknownAlbum", App.languageCode)
            let group = null
            for (let j = 0; j < groups.length; ++j) {
                if (groups[j].album === album) {
                    group = groups[j]
                    break
                }
            }
            if (group === null) {
                group = {
                    "album": album,
                    "artist": String(track.artist || ""),
                    "tracks": []
                }
                groups.push(group)
            }
            group.tracks.push({ "track": track, "index": i })
        }
        return groups
    }

    // ------------------------------------------------------------- now playing
    Component {
        id: nowPlayingPage

        Item {
            id: nowPage
            property int pulse: 0

            Rectangle {
                anchors.fill: parent
                color: "#000000"
            }

            Timer {
                interval: 120
                repeat: true
                running: App.isPlaying
                onTriggered: nowPage.pulse = (nowPage.pulse + 1) % 24
            }

            Flickable {
                anchors.fill: parent
                contentWidth: width
                contentHeight: nowColumn.height + 36
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height

                Column {
                    id: nowColumn
                    x: 24
                    y: 14
                    width: parent.width - 48
                    spacing: 14

                    // Accent artwork with a lightweight equaliser.
                    Rectangle {
                        id: artwork
                        width: Math.min(nowColumn.width, 250)
                        height: width
                        radius: 4
                        anchors.horizontalCenter: parent.horizontalCenter

                        gradient: Gradient {
                            GradientStop {
                                position: 0.0
                                color: Qt.lighter(root.accent, 1.45)
                            }
                            GradientStop {
                                position: 1.0
                                color: Qt.darker(root.accent, 1.7)
                            }
                        }

                        MetroIcon {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: -14
                            name: "music"
                            color: "#D9FFFFFF"
                            size: artwork.width * 0.42
                        }

                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 16
                            spacing: 6

                            Repeater {
                                model: 9

                                delegate: Rectangle {
                                    required property int index
                                    width: 7
                                    height: 8 + Math.abs(Math.sin(
                                                (nowPage.pulse + index) * 0.75)) * 46
                                    radius: 3
                                    color: "#B3FFFFFF"
                                }
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: App.currentTrackTitle.length > 0
                              ? App.currentTrackTitle
                              : App.tr("musicEmpty", App.languageCode)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamilyLight
                        font.pixelSize: 30
                        font.weight: Font.Light
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: App.currentTrackArtist.length > 0
                              ? App.currentTrackArtist
                              : App.tr("musicUnknownArtist", App.languageCode)
                        color: "#B3FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        elide: Text.ElideRight
                    }

                    // Seek bar.
                    Item {
                        id: seekBar
                        width: parent.width
                        height: 30

                        readonly property real ratio: App.trackDuration > 0
                                ? Math.max(0, Math.min(
                                       1, App.trackPosition / App.trackDuration))
                                : 0

                        function seekAt(px) {
                            if (App.trackDuration <= 0)
                                return
                            var fraction = Math.max(0, Math.min(1, px / width))
                            App.seekTo(fraction * App.trackDuration)
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 4
                            radius: 2
                            color: "#33FFFFFF"
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width * seekBar.ratio
                            height: 4
                            radius: 2
                            color: root.accent
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(parent.width - width,
                                    parent.width * seekBar.ratio - width / 2))
                            width: 14
                            height: 14
                            radius: 7
                            color: "#FFFFFF"
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onPressed: (mouse) => seekBar.seekAt(mouse.x)
                            onPositionChanged: function(mouse) {
                                if (pressed)
                                    seekBar.seekAt(mouse.x)
                            }
                        }
                    }

                    Item {
                        width: parent.width
                        height: 18

                        Text {
                            anchors.left: parent.left
                            text: root.formatTime(App.trackPosition)
                            color: "#99FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                        }

                        Text {
                            anchors.right: parent.right
                            text: root.formatTime(App.trackDuration)
                            color: "#99FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                        }
                    }

                    // Transport controls.
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 34

                        Item {
                            width: 54
                            height: 54

                            MetroIcon {
                                anchors.centerIn: parent
                                name: "prev"
                                color: "#FFFFFF"
                                size: 26
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: App.prevTrack()
                            }
                        }

                        Rectangle {
                            width: 76
                            height: 76
                            radius: 38
                            color: root.accent

                            MetroIcon {
                                anchors.centerIn: parent
                                name: App.isPlaying ? "pause" : "play"
                                color: "#FFFFFF"
                                size: 30
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: App.togglePlayPause()
                            }
                        }

                        Item {
                            width: 54
                            height: 54

                            MetroIcon {
                                anchors.centerIn: parent
                                name: "next"
                                color: "#FFFFFF"
                                size: 26
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: App.nextTrack()
                            }
                        }
                    }

                    // Rescan ~/Music.
                    Item {
                        width: refreshRow.width
                        height: 32
                        anchors.horizontalCenter: parent.horizontalCenter

                        Row {
                            id: refreshRow
                            anchors.centerIn: parent
                            spacing: 8

                            MetroIcon {
                                name: "refresh"
                                color: root.accent
                                size: 20
                            }

                            Text {
                                text: App.tr("musicRefresh", App.languageCode)
                                color: "#B3FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: App.refreshMusicLibrary()
                        }
                    }
                }
            }
        }
    }

    // ----------------------------------------------------------------- songs
    Component {
        id: songsPage

        Item {
            id: songsRoot

            Rectangle {
                anchors.fill: parent
                color: "#000000"
            }

            ListView {
                id: songsList
                anchors.fill: parent
                anchors.topMargin: 8
                clip: true
                model: App.musicPlaylist
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: songRow
                    required property int index
                    required property var modelData

                    width: songsList.width
                    height: 64
                    color: songRow.index === App.currentTrackIndex
                           ? Qt.rgba(root.accent.r, root.accent.g,
                                     root.accent.b, 0.32)
                           : (songMouse.containsMouse ? "#14FFFFFF" : "transparent")

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 3
                        color: root.accent
                        visible: songRow.index === App.currentTrackIndex
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.leftMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        width: 38
                        height: 38
                        radius: 2
                        color: songRow.index === App.currentTrackIndex
                               ? root.accent : "#22FFFFFF"

                        MetroIcon {
                            anchors.centerIn: parent
                            name: "music"
                            color: "#D9FFFFFF"
                            size: 20
                        }
                    }

                    Column {
                        x: 62
                        width: parent.width - 78
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            width: parent.width
                            text: songRow.modelData.title
                            color: songRow.index === App.currentTrackIndex
                                   ? root.accent : "#FFFFFF"
                            font.family: Theme.fontFamilyLight
                            font.pixelSize: 19
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: String(songRow.modelData.artist || "")
                                  + "  ·  " + String(songRow.modelData.album || "")
                            color: "#99FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: songMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: App.playTrack(songRow.index)
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: App.musicPlaylist.length === 0
                text: App.tr("musicEmpty", App.languageCode)
                color: "#99FFFFFF"
                font.family: Theme.fontFamilyLight
                font.pixelSize: 20
            }
        }
    }

    // ---------------------------------------------------------------- albums
    Component {
        id: albumsPage

        Item {
            id: albumsRoot

            Rectangle {
                anchors.fill: parent
                color: "#000000"
            }

            ListView {
                id: albumsList
                anchors.fill: parent
                anchors.topMargin: 8
                clip: true
                model: root.albumGroups()
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: albumCard
                    required property var modelData

                    width: albumsList.width
                    height: albumColumn.implicitHeight + 26

                    Column {
                        id: albumColumn
                        x: 16
                        y: 12
                        width: parent.width - 32
                        spacing: 8

                        Row {
                            spacing: 14

                            Rectangle {
                                width: 62
                                height: 62
                                radius: 2

                                gradient: Gradient {
                                    GradientStop {
                                        position: 0.0
                                        color: Qt.lighter(root.accent, 1.4)
                                    }
                                    GradientStop {
                                        position: 1.0
                                        color: Qt.darker(root.accent, 1.7)
                                    }
                                }

                                MetroIcon {
                                    anchors.centerIn: parent
                                    name: "music"
                                    color: "#D9FFFFFF"
                                    size: 28
                                }
                            }

                            Column {
                                width: albumColumn.width - 76
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 3

                                Text {
                                    width: parent.width
                                    text: albumCard.modelData.album
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamilyLight
                                    font.pixelSize: 22
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: albumCard.modelData.artist
                                          + "  ·  "
                                          + albumCard.modelData.tracks.length
                                    color: "#99FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        Repeater {
                            model: albumCard.modelData.tracks

                            delegate: Rectangle {
                                id: albumTrackRow
                                required property var modelData
                                required property int index

                                width: albumColumn.width
                                height: 46
                                color: albumTrackRow.modelData.index
                                       === App.currentTrackIndex
                                       ? Qt.rgba(root.accent.r, root.accent.g,
                                                 root.accent.b, 0.28)
                                       : (albumTrackMouse.containsMouse
                                          ? "#14FFFFFF" : "transparent")

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 8
                                    anchors.right: parent.right
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: albumTrackRow.modelData.track.title
                                    color: albumTrackRow.modelData.index
                                           === App.currentTrackIndex
                                           ? root.accent : "#E6FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 16
                                    elide: Text.ElideRight
                                }

                                MouseArea {
                                    id: albumTrackMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: App.playTrack(
                                                   albumTrackRow.modelData.index)
                                }
                            }
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: App.musicPlaylist.length === 0
                text: App.tr("musicEmpty", App.languageCode)
                color: "#99FFFFFF"
                font.family: Theme.fontFamilyLight
                font.pixelSize: 20
            }
        }
    }
}
