pragma ComponentBehavior: Bound
import QtQuick
import "components"

/*!
  Step 3 — local user account with the on-screen Metro keyboard.
*/
MetroPage {
    id: page

    property MetroField activeField: usernameField
    property bool usernameError: false
    readonly property bool usernameValid: usernameField.text.trim().length > 0

    // Continue only with a non-blank username. An empty password is allowed
    // after an explicit confirmation dialog.
    function attemptForward() {
        App.username = usernameField.text
        if (!usernameValid) {
            usernameError = true
            return
        }
        usernameError = false
        App.password = passwordField.text
        if (passwordField.text.length === 0) {
            passwordDialog.open = true
            return
        }
        page.pushPage("ThemePage.qml")
    }

    PageHeader {
        text: App.tr("userTitle", App.languageCode)
        width: parent.width - 48
        anchors.horizontalCenter: parent.horizontalCenter
        y: 44
    }

    ProfileIcon {
        size: 140
        anchors.horizontalCenter: parent.horizontalCenter
        y: 108
    }

    MetroField {
        id: usernameField
        width: 300
        anchors.horizontalCenter: parent.horizontalCenter
        y: 292
        label: App.tr("usernameLabel", App.languageCode)
        text: App.username
        active: page.activeField === usernameField
        onActivated: page.activeField = usernameField
        onTextChanged: if (page.usernameValid) page.usernameError = false
    }

    // Validation hint shown under the username field.
    Text {
        id: usernameHint
        width: usernameField.width
        anchors.horizontalCenter: parent.horizontalCenter
        y: usernameField.y + usernameField.height + 1
        visible: page.usernameError && !page.usernameValid
        text: App.tr("usernameRequired", App.languageCode)
        color: "#FF6A6A"
        font.family: Theme.fontFamily
        font.pixelSize: 12
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        wrapMode: Text.NoWrap
    }

    MetroField {
        id: passwordField
        width: 300
        anchors.horizontalCenter: parent.horizontalCenter
        y: 374
        label: App.tr("passwordLabel", App.languageCode)
        text: App.password
        password: true
        active: page.activeField === passwordField
        onActivated: page.activeField = passwordField
    }

    NavBar {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: keyboard.top
        anchors.bottomMargin: 14
        forwardDimmed: !page.usernameValid
        onBack: page.popPage()
        onForward: page.attemptForward()
    }

    MetroKeyboard {
        id: keyboard
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        target: page.activeField
    }

    MetroDialog {
        id: passwordDialog
        anchors.fill: parent
        message: App.tr("skipPasswordMessage", App.languageCode)
        onAccepted: {
            passwordDialog.open = false
            App.password = passwordField.text
            page.pushPage("ThemePage.qml")
        }
        onRejected: {
            passwordDialog.open = false
            page.activeField = passwordField
        }
    }
}
