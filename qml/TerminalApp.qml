pragma ComponentBehavior: Bound
import QtQuick

/*!
  Windows Phone 8.1 / Metro style terminal.

  Commands are executed by SystemLauncher.runTerminalCommand(); output is
  streamed back line by line through the terminalOutput signal.  `cd` and
  `clear` are handled by the backend, and the external-terminal button opens
  a native GUI terminal in the current working directory.
*/
Rectangle {
    id: terminal
    objectName: "terminalApp"
    color: "#000000"

    property var commandHistory: []
    property int historyIndex: 0
    property string draft: ""
    property string richLog: ""
    //! Height of the on-screen keyboard overlapping the bottom of this app.
    //! The shell binds it to the keyboard's animated slide offset so the input
    //! bar rises smoothly and stays exactly above the keys.
    property real bottomMargin: 0
    readonly property string prompt: App.hasSystemLauncher()
            ? systemLauncher.getTerminalPrompt()
            : "ventura@owp:~/owp$ "

    function tr(key) {
        return App.tr(key, App.languageCode)
    }

    function escapeHtml(text) {
        return String(text)
                .replace(/&/g, "&amp;")
                .replace(/</g, "&lt;")
                .replace(/>/g, "&gt;")
                .replace(/ /g, "\u00A0")
                .replace(/\n/g, "<br/>")
    }

    function scrollToBottom() {
        flick.contentY = Math.max(0, flick.contentHeight - flick.height)
    }

    function appendOutput(text, isError) {
        if (text === undefined || text === null || String(text).length === 0)
            return
        const color = isError ? "#FF6B6B" : "#E0E0E0"
        terminal.richLog += "<span style=\"color:" + color + "\">"
                + escapeHtml(text) + "</span>"
        Qt.callLater(terminal.scrollToBottom)
    }

    function clearOutput() {
        terminal.richLog = ""
        flick.contentY = 0
    }

    function handleTerminalOutput(text, isError) {
        // Older installs injected `stty -echo ... alias owpfetch=...` into the
        // PTY on startup.  Drop such setup lines if they still leak through so
        // the terminal opens with a clean buffer.
        var cleaned = String(text)
        if (cleaned.indexOf("stty -echo") !== -1
                || cleaned.indexOf("alias owpfetch=") !== -1) {
            cleaned = cleaned.split("\n").filter(function(line) {
                return line.indexOf("stty -echo") === -1
                        && line.indexOf("alias owpfetch=") === -1
            }).join("\n")
            if (cleaned.length === 0)
                return
        }
        if (cleaned === "\f")
            terminal.clearOutput()
        else
            terminal.appendOutput(cleaned, isError)
    }

    function runCommand(cmd) {
        const command = String(cmd)
        const trimmed = command.trim()

        if (trimmed.toLowerCase() === "clear") {
            terminal.clearOutput()
        } else {
            terminal.appendOutput(terminal.prompt + command + "\n", false)
        }

        if (trimmed.length > 0
                && (terminal.commandHistory.length === 0
                    || terminal.commandHistory[terminal.commandHistory.length - 1]
                       !== command)) {
            terminal.commandHistory = terminal.commandHistory.concat([command])
        }
        terminal.historyIndex = terminal.commandHistory.length
        terminal.draft = ""

        if (App.hasSystemLauncher()) {
            systemLauncher.runTerminalCommand(command)
        } else {
            terminal.appendOutput(terminal.tr("terminalUnavailable") + "\n", true)
        }
    }

    function submit() {
        const command = inputField.text
        inputField.text = ""
        if (command.length === 0)
            return
        terminal.runCommand(command)
    }

    function historyPrevious() {
        if (terminal.commandHistory.length === 0)
            return
        if (terminal.historyIndex === terminal.commandHistory.length)
            terminal.draft = inputField.text
        terminal.historyIndex = Math.max(0, terminal.historyIndex - 1)
        inputField.text = terminal.commandHistory[terminal.historyIndex]
        inputField.cursorPosition = inputField.text.length
    }

    function historyNext() {
        if (terminal.commandHistory.length === 0)
            return
        terminal.historyIndex = Math.min(terminal.commandHistory.length,
                                        terminal.historyIndex + 1)
        if (terminal.historyIndex === terminal.commandHistory.length)
            inputField.text = terminal.draft
        else
            inputField.text = terminal.commandHistory[terminal.historyIndex]
        inputField.cursorPosition = inputField.text.length
    }

    function quickAction(label) {
        if (label === "Tab") {
            inputField.text += "    "
            inputField.cursorPosition = inputField.text.length
            inputField.forceActiveFocus()
            return
        }
        terminal.runCommand(label)
        inputField.forceActiveFocus()
    }

    function handleBack() {
        return false
    }

    onVisibleChanged: {
        if (visible)
            Qt.callLater(inputField.forceActiveFocus)
    }

    Component.onCompleted: {
        terminal.appendOutput("OWP Terminal\n" + terminal.tr("terminalHint")
                              + "\n\n", false)
        Qt.callLater(inputField.forceActiveFocus)
    }

    Connections {
        target: App.hasSystemLauncher() ? systemLauncher : null

        function onTerminalOutput(text, isError) {
            terminal.handleTerminalOutput(text, isError)
        }
    }

    // --------------------------------------------------------------- header
    Rectangle {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 46
        color: "#000000"

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Qt.rgba(App.accentColor.r, App.accentColor.g,
                           App.accentColor.b, 0.55)
        }

        Text {
            id: title
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            text: terminal.tr("terminalTitle")
            topPadding: 34
            color: "#FFFFFF"
            font.family: Theme.fontFamilyLight
            font.pixelSize: 22
            font.letterSpacing: 1
        }

        Rectangle {
            id: externalButton
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: externalLabel.implicitWidth + 20
            height: 30
            color: externalArea.containsMouse
                   ? Qt.rgba(App.accentColor.r, App.accentColor.g,
                              App.accentColor.b, 0.45)
                   : "transparent"
            border.width: 1
            border.color: App.accentColor

            Text {
                id: externalLabel
                anchors.centerIn: parent
                text: "\u2197 " + terminal.tr("terminalExternal")
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 12
            }

            MouseArea {
                id: externalArea
                anchors.fill: parent
                hoverEnabled: true
                onClicked: {
                    if (App.hasSystemLauncher())
                        systemLauncher.openExternalTerminal()
                }
            }
        }
    }

    // --------------------------------------------------------------- output
    Flickable {
        id: flick
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: inputBar.top
        contentWidth: width
        contentHeight: outputArea.contentHeight + 20
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        TextEdit {
            id: outputArea
            x: 12
            y: 8
            width: flick.width - 24
            readOnly: true
            selectByMouse: true
            text: terminal.richLog
            textFormat: TextEdit.RichText
            wrapMode: TextEdit.Wrap
            color: "#E0E0E0"
            selectionColor: App.accentColor
            selectedTextColor: "#FFFFFF"
            font.family: "monospace"
            font.pixelSize: 13
        }
    }

    // ---------------------------------------------------------- input + keys
    Rectangle {
        id: inputBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: terminal.bottomMargin
        height: 86
        color: "#0A0A0A"

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 1
            color: Qt.rgba(App.accentColor.r, App.accentColor.g,
                           App.accentColor.b, 0.45)
        }

        Row {
            id: quickRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 6
            spacing: 8

            Repeater {
                model: ["Tab", "ls -la", "git status", "clear"]

                delegate: Rectangle {
                    id: quickChip

                    required property string modelData

                    readonly property bool isClear: modelData === "clear"

                    width: quickLabel.implicitWidth + 20
                    height: 28
                    color: quickArea.containsMouse
                           ? Qt.rgba(App.accentColor.r, App.accentColor.g,
                                      App.accentColor.b, 0.35)
                           : "#141414"
                    border.width: 1
                    border.color: quickChip.isClear ? "#4DFFFFFF"
                                                    : App.accentColor

                    Text {
                        id: quickLabel
                        anchors.centerIn: parent
                        text: quickChip.modelData
                        color: quickChip.isClear ? "#BFBFBF" : "#FFFFFF"
                        font.family: "monospace"
                        font.pixelSize: 12
                    }

                    MouseArea {
                        id: quickArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: terminal.quickAction(quickChip.modelData)
                    }
                }
            }
        }

        Item {
            id: inputRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: quickRow.bottom
            anchors.topMargin: 6
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            height: 38

            Text {
                id: promptLabel
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: terminal.prompt
                color: Theme.accentColor
                font.family: "monospace"
                font.pixelSize: 13
            }

            TextInput {
                id: inputField
                anchors.left: promptLabel.right
                anchors.right: parent.right
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                color: "#E0E0E0"
                selectionColor: App.accentColor
                selectedTextColor: "#FFFFFF"
                font.family: "monospace"
                font.pixelSize: 13
                clip: true
                focus: true

                onAccepted: terminal.submit()

                Keys.onPressed: function(event) {
                    if (event.key === Qt.Key_Up) {
                        terminal.historyPrevious()
                        event.accepted = true
                    } else if (event.key === Qt.Key_Down) {
                        terminal.historyNext()
                        event.accepted = true
                    }
                }
            }
        }
    }
}
